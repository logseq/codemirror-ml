module Core = Codemirror_ml_view.View_host
module Tip = Core.Tooltip_surface

type ('custom, 'node) keys = {
  custom : 'custom Tip.key;
  parent : 'node Tip.key;
}

let keys () = { custom = Tip.key (); parent = Tip.key () }
let content keys custom = Tip.Custom (Tip.pack keys.custom custom)
let parent keys node = Tip.pack keys.parent node

let rec contains surface parent node =
  surface.Surface.same parent node
  || Option.exists (contains surface parent) (surface.parent node)

type 'node mounted = {
  node : 'node;
  owned : bool;
  class_name : string;
  mutable arrow : 'node option;
}

let rect (box : Geometry.rect) : Core.rect =
  { left = box.left; top = box.top; right = box.right; bottom = box.bottom }

let make keys (host : (_, _) Host.t) =
  let { Host.surface; geometry; _ } = host in
  let tip_root = surface.root Surface.Tooltip in
  let node_key = Tip.key () and target_key = Tip.key () in
  let wrap node = Tip.pack target_key node in
  let unpack node =
    match Tip.unpack node_key node with
    | Some node -> node
    | None -> invalid_arg "Tooltip node belongs to another host"
  in
  let as_target payload =
    match Tip.unpack node_key payload with
    | Some mounted -> Some mounted.node
    | None -> Tip.unpack target_key payload
  in
  let detach node =
    surface.detach node;
    surface.release node
  in
  let make ?(owned = true) class_name node =
    if class_name <> "" then
      surface.set_attributes node [ ("class", class_name) ];
    Tip.pack node_key { node; owned; class_name; arrow = None }
  in
  let container parent =
    match Option.bind parent (Tip.unpack keys.parent) with
    | None -> make ~owned:false "" tip_root
    | Some target ->
        let node = surface.create Surface.Element in
        surface.insert
          ~parent:(surface.root (External target))
          ~before:None node;
        make "cm-tooltip-portal" node
  in
  let create role contents =
    let class_name =
      match role with
      | Tip.Tooltip -> "cm-tooltip"
      | Hover -> "cm-tooltip cm-tooltip-hover"
      | Section -> "cm-tooltip-section"
      | Arrow -> "cm-tooltip-arrow"
    in
    let contents =
      match contents with
      | Tip.Empty -> Surface.Element
      | Text text -> Surface.Text text
      | Custom packed ->
          Option.fold ~none:Surface.Element
            ~some:(fun x -> Surface.Custom x)
            (Tip.unpack keys.custom packed)
    in
    make class_name (surface.create contents)
  in
  let arrow node enabled =
    let item = unpack node in
    match item.arrow with
    | Some arrow when not enabled ->
        detach arrow;
        item.arrow <- None
    | None when enabled ->
        let arrow = surface.create Surface.Element in
        surface.set_attributes arrow [ ("class", "cm-tooltip-arrow") ];
        surface.insert ~parent:item.node ~before:None arrow;
        item.arrow <- Some arrow
    | _ -> ()
  in
  let remove node =
    arrow node false;
    let node = unpack node in
    if node.owned then detach node.node
  in
  let sync ~parent children =
    let parent = unpack parent in
    List.iter
      (fun node ->
        surface.insert ~parent:parent.node ~before:parent.arrow
          (unpack node).node)
      children
  in
  let geometry ~parent ~position:_ ~first:_ =
    Option.map
      (fun (viewport : Geometry.viewport) ->
        let visible = rect viewport.visible in
        let parent =
          match surface.rect (unpack parent).node with
          | Some box -> rect box
          | None -> visible
        in
        let space =
          List.fold_left
            (fun _ (target : _ Geometry.scroll_target) -> rect target.bounds)
            visible
            (geometry.scroll_targets ())
        in
        ({
           visible;
           space;
           parent;
           scale = { x = viewport.scale.x; y = viewport.scale.y };
           fixed_left = 0.;
           fixed_supported = false;
         }
          : Tip.geometry))
      (geometry.viewport ())
  in
  let place node placement =
    let item = unpack node in
    let box ~left ~top ~width ~height =
      Some
        ({ Geometry.left; top; right = left +. width; bottom = top +. height }
          : Geometry.rect)
    in
    match placement with
    | None ->
        surface.place item.node
          (box ~left:0. ~top:(-10000.) ~width:0. ~height:0.)
    | Some (p : Tip.placement) ->
        let side = if p.above then "cm-tooltip-above" else "cm-tooltip-below" in
        surface.set_attributes item.node
          [ ("class", item.class_name ^ " " ^ side) ];
        surface.place item.node
          (box ~left:p.left ~top:p.top ~width:p.width ~height:p.visible_height);
        Option.iter
          (fun arrow ->
            let top = if p.above then p.visible_height else -7. in
            surface.place arrow
              (box ~left:p.arrow_left ~top ~width:14. ~height:7.))
          item.arrow
  in
  let measured node = Option.map rect (surface.rect node) in
  let pointer_rect node =
    let item = unpack node in
    Option.map
      (fun (box : Core.rect) ->
        match Option.bind item.arrow measured with
        | None -> box
        | Some arrow ->
            {
              box with
              top = min box.top arrow.top;
              bottom = max box.bottom arrow.bottom;
            })
      (measured item.node)
  in
  ( {
      Tip.container;
      release_container = remove;
      create;
      remove;
      sync;
      contains =
        (fun parent child ->
          Option.exists
            (contains surface (unpack parent).node)
            (as_target child));
      position = (fun _ _ -> ());
      arrow;
      rect = (fun node -> measured (unpack node).node);
      pointer_rect;
      geometry;
      place;
      watch = (fun _ ~resize:_ ~leave:_ () -> ());
    },
    wrap )
