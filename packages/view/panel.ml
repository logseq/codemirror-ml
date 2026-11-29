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
