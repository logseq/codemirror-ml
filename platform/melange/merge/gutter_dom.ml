(* Gutter row policy follows @codemirror/view src/gutter.ts, MIT licensed. *)
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Dom = Codemirror_ml_melange.Dom
module Merge = Codemirror_merge
module Cursor = State.Range_set.Cursor

type row = { cls : string; above : float; height : float }
type mounted = { element : Dom.element; row : row }

let rows view (sample : View.View_host.layout) markers =
  let viewport = View.Editor_view.viewport view in
  let cursor = State.Range_set.iter ~from:viewport.from markers in
  let rec line_classes pos classes =
    match Cursor.current cursor with
    | Some range when range.State.Range.from <= pos ->
        Cursor.next cursor;
        let marker = State.Range_value.payload range.value in
        let classes =
          if range.from = pos then marker.View.Gutter.element_class :: classes
          else classes
        in
        line_classes pos classes
    | _ -> String.concat " " (List.rev classes)
  in
  let bottom = ref (-.sample.padding_top *. sample.scale.y) and rows = ref [] in
  let add (block : View.View_state.block_info) cls =
    if cls <> "" then (
      rows :=
        {
          cls = "cm-gutterElement " ^ cls;
          above = (block.top -. !bottom) /. sample.scale.y;
          height = block.height /. sample.scale.y;
        }
        :: !rows;
      bottom := View.View_state.block_bottom block)
  in
  let rec collect (block : View.View_state.block_info) =
    match block.content with
    | Text _ -> add block (line_classes block.from [])
    | Composite blocks -> List.iter collect blocks
    | Widget_before widget | Widget_after widget | Widget_range widget ->
        Option.iter (add block)
          (Option.bind widget Merge.Merge_widget.gutter_class)
  in
  List.iter collect (View.Editor_view.viewport_line_blocks view);
  List.rev !rows

let create ~document ~scroller =
  let outer =
    Browser_dom.div document "cm-gutters cm-gutters-before cm-merge-gutters"
  in
  let gutter = Browser_dom.div document "cm-gutter cm-changeGutter" in
  Dom.set_attribute outer "aria-hidden" "true";
  Browser_dom.append outer gutter;
  let mounted = ref [] in
  let paint element previous row =
    if Option.map (fun old -> old.cls) previous <> Some row.cls then
      Dom.set_attribute element "class" row.cls;
    if
      Option.map (fun old -> (old.above, old.height)) previous
      <> Some (row.above, row.height)
    then Browser_dom.row_dimensions element ~above:row.above ~height:row.height;
    { element; row }
  in
  let rec patch previous next current =
    match (previous, next) with
    | known :: rest, row :: tail ->
        patch rest tail (paint known.element (Some known.row) row :: current)
    | [], row :: tail ->
        let element = Dom.create_element document "div" in
        Browser_dom.append gutter element;
        patch [] tail (paint element None row :: current)
    | rest, [] ->
        List.iter
          (fun known ->
            Dom.remove_child (Browser_dom.node gutter)
              (Browser_dom.node known.element))
          rest;
        List.rev current
  in
  fun view sample ->
    let parent = Browser_dom.node scroller and node = Browser_dom.node outer in
    match Merge.Merge_deco.gutter view with
    | None ->
        if Option.is_some (Dom.parent node) then (
          Browser_dom.remove node;
          mounted := patch !mounted [] [];
          View.Editor_view.request_measure view)
    | Some markers ->
        if Option.is_none (Dom.parent node) then (
          Dom.insert_before parent node ~before:(Dom.first_child parent);
          View.Editor_view.request_measure view);
        let rows =
          Option.fold ~none:[]
            ~some:(fun sample -> rows view sample markers)
            sample
        in
        mounted := patch !mounted rows []
