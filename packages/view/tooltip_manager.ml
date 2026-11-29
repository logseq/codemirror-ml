(* Adapted from @codemirror/view 6.44.2, src/tooltip.ts, at
   139478818ccfd18b2625d3b6a7e5449087065225. MIT license. *)

module Surface = Tooltip.Surface

type 'view entry = Tip of 'view Tooltip.t | Hover of 'view Tooltip.t list

type ('view, 'measure) hooks = {
  request : ('view, 'measure) Measure.request -> unit;
  in_view : unit -> bool;
  coords : int -> View_host.rect option;
  direction : unit -> View_host.direction;
  line_height : unit -> float;
  leave : bool -> unit;
  report : string -> exn -> unit;
}

type 'view section = {
  mutable tip : 'view Tooltip.t;
  contents : 'view Tooltip.contents;
  node : Surface.node;
}

type 'view kind = Direct of 'view section | Group of 'view section list

type 'view mounted = {
  node : Surface.node;
  mutable kind : 'view kind;
  mutable above : bool;
  mutable arrow : bool;
  mutable natural_height : float option;
  mutable stop : unit -> unit;
}

type 'view measured =
  Surface.geometry
  * Surface.position
  * View_host.direction
  * float
  * ('view mounted
    * Tooltip.placement_options
    * View_host.rect option
    * View_host.rect option)
    list

type 'view t = {
  view : 'view;
  surface : Surface.t;
  hooks : ('view, 'view measured option) hooks;
  measure : ('view, 'view measured option) Measure.request;
  mutable config : 'view Tooltip.config;
  mutable parent : Surface.node;
  mutable position : Surface.position;
  mutable fell_back : bool;
  mutable mounted : 'view mounted list;
}

let call t name fn = try fn () with exn -> t.hooks.report name exn

let on t name callback value =
  Option.iter (fun callback -> call t name (fun () -> callback value)) callback

let contents = function
  | Direct s -> [ s.contents ]
  | Group sections -> List.map (fun (s : _ section) -> s.contents) sections

let agreed same get values =
  match List.filter_map get values with
  | first :: rest when List.for_all (same first) rest -> Some first
  | _ -> None

let props = function
  | Tip tip -> tip
  | Hover (first :: rest) ->
      List.fold_left
        (fun (combined : _ Tooltip.t) (tip : _ Tooltip.t) ->
          {
            combined with
            pos = min combined.pos tip.pos;
            arrow = combined.arrow || tip.arrow;
          })
        { first with strict_side = false; clip = true }
        rest
  | Hover [] -> invalid_arg "Empty hover tooltip group"

let entry (mounted : _ mounted) =
  match mounted.kind with
  | Direct s -> Tip s.tip
  | Group sections -> Hover (List.map (fun (s : _ section) -> s.tip) sections)

let choose equal value available =
  let rec loop before = function
    | [] -> (None, available)
    | item :: rest when equal item value ->
        (Some item, List.rev_append before rest)
    | item :: rest -> loop (item :: before) rest
  in
  loop [] available

let same_tip (a : _ Tooltip.t) (b : _ Tooltip.t) = a.create == b.create

let options t (mounted : _ mounted) =
  let tip = props (entry mounted) in
  let contents = contents mounted.kind in
  let get same field default =
    Option.value (agreed same field contents) ~default
  in
  let coords =
    Option.value
      (agreed ( == ) (fun c -> c.Tooltip.coords) contents)
      ~default:t.hooks.coords
  in
  let options : Tooltip.placement_options =
    {
      above = mounted.above;
      strict_side = tip.strict_side;
      arrow = mounted.arrow;
      clip = tip.clip;
      overlap = get Bool.equal (fun c -> c.Tooltip.overlap) false;
      resize = get Bool.equal (fun c -> c.Tooltip.resize) true;
      offset = get ( == ) (fun c -> c.Tooltip.offset) { x = 0.; y = 0. };
    }
  in
  (options, coords tip.pos)

let read t =
  match t.mounted with
  | [] -> None
  | first :: _ ->
      Option.map
        (fun (geometry : Surface.geometry) ->
          let position =
            if t.position = Fixed && not geometry.fixed_supported then
              Surface.Absolute
            else t.position
          in
          let geometry =
            match t.config.space with
            | None -> geometry
            | Some space -> { geometry with space = space t.view }
          in
          let items =
            List.map
              (fun (item : _ mounted) ->
                let options, anchor = options t item in
                (item, options, anchor, t.surface.rect item.node))
              t.mounted
          in
          ( geometry,
            position,
            t.hooks.direction (),
            t.hooks.line_height (),
            items ))
        (t.surface.geometry ~parent:t.parent ~position:t.position
           ~first:first.node)

let write t = function
  | None -> ()
  | Some ((geometry : Surface.geometry), position, direction, line_height, items)
    ->
      if t.position <> position then (
        t.position <- position;
        t.fell_back <- true;
        List.iter
          (fun (item : _ mounted) -> t.surface.position item.node position)
          t.mounted);
      let occupied = ref [] in
      List.iter
        (fun ( (item : _ mounted),
               options,
               anchor,
               (size : View_host.rect option) ) ->
          let placed =
            Option.bind size (fun size ->
                let width = size.right -. size.left in
                let height =
                  Option.value item.natural_height
                    ~default:(size.bottom -. size.top)
                in
                let above, placed =
                  Tooltip.place ~geometry ~position ~direction ~line_height
                    ~occupied:(List.rev !occupied) ~anchor ~width ~height
                    options
                in
                item.above <- above;
                Option.map
                  (fun ((placement : Surface.placement), collision) ->
                    Option.iter
                      (fun box -> occupied := box :: !occupied)
                      collision;
                    if Option.is_some placement.height then
                      item.natural_height <- Some height;
                    placement)
                  placed)
          in
          t.surface.place item.node placed;
          if Option.is_some placed then
            List.iter
              (fun c ->
                on t "tooltip positioned" c.Tooltip.positioned geometry.space)
              (contents item.kind))
        items

let refresh t =
  if t.mounted <> [] then
    if t.hooks.in_view () then t.hooks.request t.measure
    else
      List.iter
        (fun (item : _ mounted) -> t.surface.place item.node None)
        t.mounted

let create ~surface ~view ~hooks config =
  let parent = surface.Surface.container config.Tooltip.parent in
  let position = Option.value config.position ~default:Surface.Fixed in
  let self = ref None in
  let measure =
    Measure.request ~key:(Measure.key ())
      (fun _ -> Option.bind !self read)
      ~write:(fun value _ -> Option.iter (fun t -> write t value) !self)
  in
  let t =
    {
      view;
      surface;
      hooks;
      measure;
      config;
      parent;
      position;
      fell_back = false;
      mounted = [];
    }
  in
  self := Some t;
  t

let make_section t role (tip : _ Tooltip.t) =
  let contents =
    try tip.create t.view
    with exn ->
      t.hooks.report "tooltip create" exn;
      Tooltip.contents Surface.Empty
  in
  let node = t.surface.create role contents.content in
  { tip; contents; node }

let destroy_section t (section : _ section) =
  t.surface.remove section.node;
  Option.iter (call t "tooltip destroy") section.contents.destroy

let update_section t update (section : _ section) tip =
  section.tip <- tip;
  Option.iter (on t "tooltip update" section.contents.update) update;
  section

let update t update =
  List.iter
    (fun (item : _ mounted) ->
      List.iter
        (fun contents -> on t "tooltip update" contents.Tooltip.update update)
        (contents item.kind))
    t.mounted

let mount_section t (section : _ section) =
  on t "tooltip mount" section.contents.mount t.view

let sync_sections t update parent old tips =
  let remaining = ref old and added = ref [] in
  let sections =
    List.map
      (fun tip ->
        let reused, rest =
          choose (fun (s : _ section) -> same_tip s.tip) tip !remaining
        in
        remaining := rest;
        match reused with
        | Some section -> update_section t update section tip
        | None ->
            let section = make_section t Surface.Section tip in
            added := section :: !added;
            section)
      tips
  in
  List.iter (destroy_section t) !remaining;
  if not (List.equal ( == ) old sections) then
    t.surface.sync ~parent (List.map (fun (s : _ section) -> s.node) sections);
  (sections, List.rev !added)

let destroy_mounted t (item : _ mounted) =
  item.stop ();
  match item.kind with
  | Direct section -> destroy_section t section
  | Group sections ->
      List.iter (destroy_section t) sections;
      t.surface.remove item.node

let make_mounted t entry =
  let node, kind, added =
    match entry with
    | Tip tip ->
        let section = make_section t Surface.Tooltip tip in
        (section.node, Direct section, [ section ])
    | Hover tips ->
        let node = t.surface.create Surface.Hover Surface.Empty in
        let sections, added = sync_sections t None node [] tips in
        (node, Group sections, added)
  in
  let ({ Tooltip.above; arrow; _ } : _ Tooltip.t) = props entry in
  t.surface.position node t.position;
  t.surface.arrow node arrow;
  t.surface.place node None;
  ( { node; kind; above; arrow; natural_height = None; stop = (fun () -> ()) },
    added )

let reconcile t ?update config entries =
  let position = Option.value config.Tooltip.position ~default:Surface.Fixed in
  if position <> t.position && not t.fell_back then (
    t.position <- position;
    List.iter
      (fun (item : _ mounted) -> t.surface.position item.node position)
      t.mounted);
  let parent_changed =
    not (Option.equal ( == ) config.parent t.config.parent)
  in
  let previous_parent = t.parent in
  if parent_changed then t.parent <- t.surface.container config.parent;
  t.config <- config;
  let remaining = ref t.mounted and added = ref [] in
  let same item entry =
    match (item.kind, entry) with
    | Direct section, Tip tip -> same_tip section.tip tip
    | Group _, Hover _ -> true
    | _ -> false
  in
  let mounted =
    List.map
      (fun entry ->
        let reused, rest = choose same entry !remaining in
        remaining := rest;
        match reused with
        | None ->
            let item, sections = make_mounted t entry in
            added := (item, sections, true) :: !added;
            item
        | Some item ->
            (match (item.kind, entry) with
            | Direct section, Tip tip ->
                ignore (update_section t update section tip)
            | Group sections, Hover tips ->
                let sections, children =
                  sync_sections t update item.node sections tips
                in
                item.kind <- Group sections;
                added := (item, children, false) :: !added
            | _ -> assert false);
            let arrow = (props entry).arrow in
            if arrow <> item.arrow then (
              item.arrow <- arrow;
              t.surface.arrow item.node arrow);
            item)
      entries
  in
  List.iter (destroy_mounted t) !remaining;
  if parent_changed || not (List.equal ( == ) t.mounted mounted) then
    t.surface.sync ~parent:t.parent
      (List.map (fun (m : _ mounted) -> m.node) mounted);
  if parent_changed then t.surface.release_container previous_parent;
  t.mounted <- mounted;
  List.iter
    (fun ((item : _ mounted), sections, is_new) ->
      List.iter (mount_section t) sections;
      if is_new then
        let leave toward_editor =
          match item.kind with
          | Group _ -> t.hooks.leave toward_editor
          | Direct _ -> ()
        in
        item.stop <-
          t.surface.watch item.node ~resize:(fun () -> refresh t) ~leave)
    (List.rev !added);
  refresh t

let get t tip =
  List.find_map
    (fun (item : _ mounted) ->
      match item.kind with
      | Direct section when section.tip == tip -> Some section.contents
      | _ -> None)
    t.mounted

let hover_node t =
  List.find_map
    (fun (item : _ mounted) ->
      match item.kind with Group _ -> Some item.node | Direct _ -> None)
    t.mounted

let destroy t =
  List.iter (destroy_mounted t) t.mounted;
  t.mounted <- [];
  t.surface.release_container t.parent
