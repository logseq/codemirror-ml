open Codemirror_ml_state
open Codemirror_ml_view
open Upstream_cases

let mapping_only_does_not_move_viewport () =
  let state = state (repeat 500 "x\n") in
  let view, _ = scroll (V.create state ~decorations:[]) 1_000. 160. in
  let view, _ = scroll view 1_100. 160. in
  let before = V.viewport view in
  let spec = Transaction.spec ~changes:(edit ~insert:"xx" 0) () in
  let _, view, flags = update view state [ spec ] in
  let after = V.viewport view in
  expect "positions map through a length-only edit above the viewport"
    (after.from = before.from + 2 && after.to_ = before.to_ + 2);
  expect "change mapping is not genuine motion"
    (flags.viewport_changed && not flags.viewport_moved)

let diff_and_point_visibility () =
  let state = state (repeat 12 "0123456789\n") in
  let replace from to_ = Decoration.range (Decoration.replace ()) ~from ~to_ in
  let deco ranges = [ Decoration.set ranges ] in
  let old = deco [ replace 3 20; replace 46 70; replace 88 110 ] in
  let view = V.create state ~decorations:old in
  let before = V.visible_ranges view in
  expect "only significant replacements break visibility"
    (List.map (fun ({ from; to_ } : V.viewport) -> (from, to_)) before
    = [ (0, 46); (70, 88); (110, 132) ]);
  let new_decorations = deco [ replace 5 30; replace 77 99 ] in
  let tr =
    Transaction.spec
      ~changes:(Change_set.Specs [ edit ~insert:"a\n" 20; edit ~to_:68 67 ])
      ()
  in
  let state, next, flags =
    update view state ~decorations:new_decorations [ tr ]
  in
  let rebuilt = V.create state ~decorations:new_decorations in
  expect "decoration changes and document edits preserve the fresh geometry"
    (equal_float (V.document_height rebuilt) (V.document_height next)
    && V.visible_ranges rebuilt = V.visible_ranges next);
  expect "the replaced sections move visible ranges"
    (flags.viewport_moved && flags.viewport_changed)

let tall_document_coordinate_conversion () =
  let selection = Editor_selection.single ~head:900 0 in
  let state = state ~selection (String.make 1_000 '\n') in
  let metrics = { V.default_metrics with line_height = 100_000. } in
  let view = V.create state ~metrics ~decorations:[] in
  expect "document height is within the physical limit"
    (equal_float 7_000_000. (V.document_height view));
  let endpoint = V.line_block_at view 900 in
  expect "render windows retain full-height blocks"
    (equal_float 100_000. endpoint.height);
  expect "height queries round-trip within rendered windows"
    ((V.line_block_at_height view (endpoint.top +. 1.)).from = 900
    && (V.element_at_height view (endpoint.top +. 1.)).from = 900)

let moved_widget_preserves_total_height () =
  let state = state "a\nb\nc\nd" in
  let view = V.create state ~decorations:(widget 1 30.) in
  let _, next, flags = update view state ~decorations:(widget 5 30.) [] in
  expect "moving a widget preserves total height"
    (equal_float (V.document_height view) (V.document_height next));
  expect "the second line moves up by the widget height"
    (equal_float
       ((V.line_block_at view 2).top -. 30.)
       (V.line_block_at next 2).top);
  expect "moving a widget sets the height flag" flags.height_changed

let preserves_utf16_offsets_around_selection () =
  let units = Array.make 20_000 0x61 in
  units.(10_000) <- 0xd800;
  let state =
    Editor_state.create
      ~doc:(Change_set.String (Utf16.of_code_units units))
      ~selection:(Editor_selection.single 10_000)
      ()
  in
  let view = V.create state ~decorations:[] in
  let ranges = V.visible_ranges view in
  let ({ from; to_ } : V.viewport) =
    List.find
      (fun ({ from; to_ } : V.viewport) -> from <= 10_000 && to_ > 10_000)
      ranges
  in
  let slice = Editor_state.slice_doc state ~from ~to_ () in
  expect "a selection gap does not drop a lone surrogate"
    (Utf16.length slice = to_ - from && Utf16.get slice (10_000 - from) = 0xd800)

let tests =
  [
    ( "mapping visible ranges does not move the viewport",
      mapping_only_does_not_move_viewport );
    ( "height decoration diff merges with edits and omits only significant \
       points",
      diff_and_point_visibility );
    ( "tall document height conversion preserves rendered blocks",
      tall_document_coordinate_conversion );
    ("moving a widget sets the height flag", moved_widget_preserves_total_height);
    ( "long-line selection windows retain lone surrogates",
      preserves_utf16_offsets_around_selection );
  ]
