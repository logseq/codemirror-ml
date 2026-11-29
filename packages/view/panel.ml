(* Based on CodeMirror View's panel.ts, MIT licensed. *)
open Codemirror_ml_state

type placement = Top | Bottom

type ('context, 'panel) constructor = {
  key : unit Typed_key.t;
  create : 'context -> 'panel;
}

let define create = { key = Typed_key.create (); create }

module Int_map = Map.Make (Int)

type 'panel entry = { panel : 'panel; placement : placement }

type ('context, 'panel) t = {
  entries : (int * 'panel entry) list;
  lookup : 'panel entry Int_map.t;
}

let empty = { entries = []; lookup = Int_map.empty }

let find state constructor =
  Option.map
    (fun entry -> entry.panel)
    (Int_map.find_opt (Typed_key.id constructor.key) state.lookup)

type 'panel membership = {
  top : 'panel list;
  bottom : 'panel list;
  added : 'panel list;
  retained : 'panel list;
  removed_top : 'panel list;
  removed_bottom : 'panel list;
}

let reconcile ~context ~placement ?(update = fun _ -> ()) previous constructors
    =
  let lookup = ref Int_map.empty in
  let added = ref [] and retained = ref [] in
  let entries =
    List.filter_map
      (function
        | None -> None
        | Some constructor ->
            let key = Typed_key.id constructor.key in
            let entry =
              match Int_map.find_opt key previous.lookup with
              | Some before ->
                  update before.panel;
                  retained := before.panel :: !retained;
                  { before with placement = placement before.panel }
              | None ->
                  let panel = constructor.create context in
                  added := panel :: !added;
                  { panel; placement = placement panel }
            in
            if not (Int_map.mem key !lookup) then
              lookup := Int_map.add key entry !lookup;
            Some (key, entry))
      constructors
  in
  let top, bottom =
    List.partition_map
      (fun (_, entry) ->
        match entry.placement with
        | Top -> Left entry.panel
        | Bottom -> Right entry.panel)
      entries
  in
  (* If the same constructor appears more than once, the first previous
     occurrence is retained, as with the upstream constructor lookup. *)
  let removed_top, removed_bottom =
    List.partition_map
      (fun (_, entry) ->
        match entry.placement with
        | Top -> Left entry.panel
        | Bottom -> Right entry.panel)
      (List.filter
         (fun (key, entry) ->
           match
             (Int_map.find_opt key previous.lookup, Int_map.find_opt key !lookup)
           with
           | Some first, Some after
             when first == entry && entry.placement = after.placement ->
               false
           | _ -> true)
         previous.entries)
  in
  ( { entries; lookup = !lookup },
    {
      top;
      bottom;
      added = List.rev !added;
      retained = List.rev !retained;
      removed_top;
      removed_bottom;
    } )

type 'container config = {
  top_container : 'container option;
  bottom_container : 'container option;
}

let combine_config configs =
  let first before after =
    match before with Some _ -> before | None -> after
  in
  List.fold_left
    (fun acc config ->
      {
        top_container = first acc.top_container config.top_container;
        bottom_container = first acc.bottom_container config.bottom_container;
      })
    { top_container = None; bottom_container = None }
    configs

type 'owner surface = Editor of 'owner * Scroll_layout.rect | External

let covered_margins ~top ~bottom =
  let top, owner =
    match top with
    | Some (Editor (owner, rect)) -> (Some rect.bottom, Some owner)
    | _ -> (None, None)
  in
  let bottom, owner =
    match bottom with
    | Some (Editor (owner, rect)) -> (Some rect.top, Some owner)
    | _ -> (None, owner)
  in
  Option.map
    (fun owner ->
      { Scroll_layout.owner; left = None; right = None; top; bottom })
    owner

module type Backend = sig
  type node
  type host

  val same : host -> node -> node -> bool

  val sync :
    host ->
    placement ->
    container:node option ->
    previous:node list ->
    node list ->
    unit
end

module Make (Backend : Backend) = struct
  type panel = {
    dom : Backend.node;
    top : bool;
    mount : unit -> unit;
    update : Editor_view.update -> unit;
    destroy : unit -> unit;
  }

  type nonrec constructor = (Editor_view.t, panel) constructor

  let define = define
  let show_panel = Facet.define_list ()
  let panels = Facet.define ~combine:combine_config ()

  type instance = {
    host : Backend.host;
    mutable input : constructor option list;
    mutable state : (Editor_view.t, panel) t;
    mutable config : Backend.node config;
  }

  let nodes state placement =
    List.filter_map
      (fun (_, entry) ->
        if entry.placement = placement then Some entry.panel.dom else None)
      state.entries

  let same_container host before after =
    match (before, after) with
    | None, None -> true
    | Some before, Some after -> Backend.same host before after
    | _ -> false

  let sync instance config next =
    let before = instance.state and previous_config = instance.config in
    let group placement from into =
      if before != next || not (same_container instance.host from into) then
        Backend.sync instance.host placement ~container:into
          ~previous:(nodes before placement) (nodes next placement)
    in
    group Top previous_config.top_container config.top_container;
    group Bottom previous_config.bottom_container config.bottom_container;
    instance.state <- next;
    instance.config <- config

  let destroy_panels panels =
    List.fold_left
      (fun raised panel ->
        try
          panel.destroy ();
          raised
        with exn -> ( match raised with Some _ -> raised | None -> Some exn))
      None panels

  let destroy instance =
    let raised =
      List.map (fun (_, entry) -> entry.panel) instance.state.entries
      |> destroy_panels
    in
    sync instance instance.config empty;
    Option.iter raise raised

  let refresh instance view update =
    let state = Editor_view.state view in
    let input = Editor_state.facet state show_panel in
    let config = Editor_state.facet state panels in
    let update_panel panel = Option.iter panel.update update in
    if input == instance.input then (
      List.iter
        (fun (_, entry) -> update_panel entry.panel)
        instance.state.entries;
      sync instance config instance.state)
    else
      let next, membership =
        reconcile ~context:view
          ~placement:(fun panel -> if panel.top then Top else Bottom)
          ~update:update_panel instance.state input
      in
      let raised =
        destroy_panels (membership.removed_top @ membership.removed_bottom)
      in
      sync instance config next;
      instance.input <- input;
      List.iter (fun panel -> panel.mount ()) membership.added;
      Option.iter raise raised

  let plugin =
    let spec =
      {
        View_plugin.default_spec with
        update =
          (fun instance update ->
            refresh instance (View_update.view update) (Some update));
        destroy;
      }
    in
    Editor_view.Plugin.define ~spec (fun view host ->
        let instance =
          { host; input = []; state = empty; config = combine_config [] }
        in
        match refresh instance view None with
        | () -> instance
        | exception exn ->
            (try destroy instance with _ -> ());
            raise exn)

  let extension host = Editor_view.Plugin.of_ plugin host

  let get_panel view constructor =
    Option.bind (Editor_view.plugin view plugin) (fun instance ->
        find instance.state constructor)
end
