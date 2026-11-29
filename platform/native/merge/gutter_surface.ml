(* Native realization of the Merge 6.13.0 change gutter (MIT). *)
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Surface = Codemirror_ml_native.Surface
module Geometry = Codemirror_ml_native.Geometry
module Merge = Codemirror_merge

type 'node row = {
  node : 'node;
  attrs : Surface.attributes;
  bounds : Geometry.rect;
}

type 'node lane = { node : 'node; mutable rows : 'node row list }

type ('custom, 'node) t = {
  surface : ('custom, 'node) Surface.t;
  mutable lane : 'node lane option;
}

let create surface = { surface; lane = None }

let release surface node =
  surface.Surface.detach node;
  surface.release node

let destroy t =
  Option.iter
    (fun (lane : _ lane) ->
      List.iter (fun (row : _ row) -> release t.surface row.node) lane.rows;
      release t.surface lane.node)
    t.lane;
  t.lane <- None

let make_lane surface =
  let node = surface.Surface.create Surface.Element in
  surface.set_attributes node
    [ ("class", "cm-gutter cm-changeGutter"); ("aria-hidden", "true") ];
  surface.insert
    ~parent:(surface.root (Surface.Gutter `Before))
    ~before:None node;
  { node; rows = [] }

let row_specs view ~(layout : View.View_host.layout option) markers =
  let viewport = View.Editor_view.viewport view in
  let cursor = State.Range_set.iter ~from:viewport.from markers in
  let rec line_classes pos classes =
    match State.Range_set.Cursor.current cursor with
    | Some range when range.from <= pos ->
        State.Range_set.Cursor.next cursor;
        let classes =
          if range.from = pos then
            let marker = State.Range_value.payload range.value in
            marker.View.Gutter.element_class :: classes
          else classes
        in
        line_classes pos classes
    | _ -> List.rev classes
  in
  let padding, scale =
    match layout with
    | None -> (0., 1.)
    | Some layout ->
        let scale = layout.scale.y in
        ( layout.padding_top,
          if Float.is_finite scale && scale > 0. then scale else 1. )
  in
  let add (block : View.View_state.block_info) classes rows =
    match List.filter (fun name -> name <> "") classes with
    | [] -> rows
    | classes ->
        let attrs =
          [ ("class", String.concat " " ("cm-gutterElement" :: classes)) ]
        in
        let top = padding +. (block.top /. scale) in
        let bottom = top +. (block.height /. scale) in
        let bounds : Geometry.rect = { left = 1.; right = 4.; top; bottom } in
        (attrs, bounds) :: rows
  in
  let widget block widget rows =
    match Option.bind widget Merge.Merge_widget.gutter_class with
    | Some class_name -> add block [ class_name ] rows
    | None -> rows
  in
  let rec visit rows (block : View.View_state.block_info) =
    match block.content with
    | Text _ -> add block (line_classes block.from []) rows
    | Widget_before w | Widget_after w | Widget_range w -> widget block w rows
    | Composite blocks -> composite false rows blocks
  and composite seen_text rows = function
    | [] -> rows
    | (block : View.View_state.block_info) :: rest -> (
        match block.content with
        | Text _ when seen_text -> composite true rows rest
        | Text _ -> composite true (visit rows block) rest
        | _ -> composite seen_text (visit rows block) rest)
  in
  View.Editor_view.viewport_line_blocks view
  |> List.fold_left visit [] |> List.rev

let reconcile surface (lane : _ lane) specs =
  let changed = ref false in
  let rec loop kept previous next =
    match (previous, next) with
    | [], [] -> List.rev kept
    | _, [] ->
        changed := true;
        List.iter (fun (row : _ row) -> release surface row.node) previous;
        List.rev kept
    | [], (attrs, bounds) :: next ->
        changed := true;
        let node = surface.Surface.create Surface.Element in
        surface.set_attributes node attrs;
        surface.place node (Some bounds);
        surface.insert ~parent:lane.node ~before:None node;
        loop ({ node; attrs; bounds } :: kept) [] next
    | old :: previous, (attrs, bounds) :: next ->
        if old.attrs <> attrs then (
          changed := true;
          surface.set_attributes old.node attrs);
        if old.bounds <> bounds then (
          changed := true;
          surface.place old.node (Some bounds));
        loop ({ node = old.node; attrs; bounds } :: kept) previous next
  in
  lane.rows <- loop [] lane.rows specs;
  !changed

let update t ~layout view =
  match Merge.Merge_deco.gutter view with
  | None ->
      let changed = Option.is_some t.lane in
      destroy t;
      changed
  | Some markers ->
      let new_lane = Option.is_none t.lane in
      let lane =
        match t.lane with
        | Some lane -> lane
        | None ->
            let lane = make_lane t.surface in
            t.lane <- Some lane;
            lane
      in
      let rows_changed =
        reconcile t.surface lane (row_specs view ~layout markers)
      in
      new_lane || rows_changed
