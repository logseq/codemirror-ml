(* Shared assertions adapted from CodeMirror view 6.44.2, test/webtest-draw.ts,
   test/webtest-draw-decoration.ts, and test/webtest-extension.ts (MIT).
   DOM node identity, rendering, and scroll writes are exercised by their
   respective host or document-view suites. *)

open Codemirror_ml_state
open Codemirror_ml_view
module V = Codemirror_ml_view__View_state

let expect message condition = if not condition then failwith message
let equal_float expected actual = abs_float (expected -. actual) < 0.00001
let utf16 = Utf16.of_utf8
let repeat count text = String.concat "" (List.init count (fun _ -> text))

let state ?selection text =
  Editor_state.create ~doc:(Change_set.String (utf16 text)) ?selection ()

let edit ?to_ ?insert from =
  Change_set.Edit
    {
      from;
      to_;
      insert = Option.map (fun s -> Change_set.String (utf16 s)) insert;
    }

let update ?(decorations = []) ?scroll_target view state specs =
  let tr = Editor_state.update state specs in
  let state = Transaction.state tr in
  let view, flags =
    V.update view ~state ~changes:(Transaction.changes tr) ~decorations
      ?scroll_target ()
  in
  (state, view, flags)

let geometry ?(left = 0.) ?(width = 700.) ?(scrolled_to_bottom = false) top
    height =
  {
    V.initial_geometry with
    pixel_viewport =
      { left; right = left +. width; top; bottom = top +. height };
    editor_width = width;
    editor_height = height;
    content_width = width;
    scroll_offset = top;
    scrolled_to_bottom;
  }

let scroll ?left ?width ?scrolled_to_bottom view top height =
  V.measure view
    ~geometry:(geometry ?left ?width ?scrolled_to_bottom top height)
    ()

let rendered_text state ranges =
  let doc = Editor_state.doc state in
  List.map
    (fun ({ from; to_ } : V.viewport) ->
      Text.slice_string doc ~from ~to_ () |> Utf16.to_utf8)
    ranges
  |> String.concat ""

let contains c text = String.contains text c

let contains_text needle text =
  let length = String.length needle in
  let rec scan at =
    at + length <= String.length text
    && (String.sub text at length = needle || scan (at + 1))
  in
  scan 0

let in_range pos ({ from; to_ } : V.viewport) = from <= pos && pos <= to_

let selection anchor head =
  Transaction.spec ~selection:(Editor_selection.single ~head anchor) ()

let only_draws_visible_content () =
  let state = state (repeat 500 "a\n" ^ repeat 500 "b\n") in
  let view = V.create state ~decorations:[] in
  let view, _ = scroll view 3_000. 300. in
  expect "fewer than 500 line blocks"
    (List.length (V.viewport_line_blocks view) < 500);
  expect "content height includes offscreen lines"
    (V.content_height view > 10_000.);
  expect "scroll before the second half"
    (not (contains 'b' (rendered_text state (V.visible_ranges view))));
  let tr = Transaction.spec ~changes:(edit ~insert:"\n\n" 2_000) () in
  let state, view, _ = update view state [ tr ] in
  let view, _ = scroll view (V.content_height view /. 2.) 300. in
  expect "second half appears after scrolling"
    (contains 'b' (rendered_text state (V.visible_ranges view)))

let scroll_target view state range =
  let _, view, _ =
    update view state ~scroll_target:{ V.range; y = Nearest } []
  in
  view

let scrolls_selection_into_view () =
  let state = state (String.make 500 '\n') in
  let view, _ = scroll (V.create state ~decorations:[]) 0. 150. in
  let state, view, _ =
    update view state
      [ selection 250 250 ]
      ~scroll_target:{ V.range = Selection_range.cursor 250; y = Nearest }
  in
  expect "selection target materialized in main viewport"
    (in_range 250 (V.viewport view));
  expect "selection retained at the requested position"
    (Selection_range.head (Editor_selection.main (Editor_state.selection state))
    = 250)

let can_scroll_ranges_into_view () =
  let state = state (String.make 500 '\n') in
  let view, _ = scroll (V.create state ~decorations:[]) 0. 150. in
  let check view anchor head =
    let view = scroll_target view state (Selection_range.range ~anchor head) in
    expect "directional head is in the main viewport"
      (in_range head (V.viewport view));
    if abs (head - anchor) <= 3 then
      expect "short range anchor also materialized"
        (in_range anchor (V.viewport view));
    V.clear_scroll_target view
  in
  let view = check view 250 250 in
  let view = check view 403 400 in
  let view = check view 300 400 in
  ignore (check view 150 100)

let keeps_selection_ends () =
  let state = state ("\nsecond\n" ^ repeat 500 "x\n" ^ "last") in
  let view, _ = scroll (V.create state ~decorations:[]) 0. 300. in
  let finish = Text.length (Editor_state.doc state) in
  let state, view, _ = update view state [ selection 1 finish ] in
  let text = rendered_text state (V.render_windows view) in
  expect "offscreen selection does not materialize the whole selection"
    (String.length text < 500);
  expect "anchor line is materialized" (contains_text "second" text);
  expect "head line is materialized" (contains_text "last" text)

let horizontal_virtualization () =
  let state = state ("one\ntwo\n?" ^ repeat 3_333 "three " ^ "!\nfour") in
  let view, _ = scroll (V.create state ~decorations:[]) 0. 300. in
  let extent view =
    let glyphs =
      V.line_gaps view
      |> List.fold_left
           (fun total (gap : V.line_gap) -> total - (gap.to_ - gap.from))
           20_000
    in
    (float_of_int glyphs *. V.default_metrics.char_width)
    +. List.fold_left
         (fun total (gap : V.line_gap) -> total +. gap.display_size)
         0. (V.line_gaps view)
  in
  let first = rendered_text state (V.visible_ranges view) in
  expect "visible text is bounded" (String.length first < 20_000);
  expect "rightmost marker starts hidden" (not (contains '!' first));
  expect "horizontal spacers keep the content wide"
    (extent view > V.default_metrics.char_width *. 16_000.);
  let view, _ =
    scroll
      ~left:((20_000. *. V.default_metrics.char_width) -. 700.)
      view 0. 300.
  in
  let last = rendered_text state (V.visible_ranges view) in
  expect "right edge stays bounded" (String.length last < 20_000);
  expect "rightmost marker appears" (contains '!' last);
  expect "virtual width stays large"
    (extent view > V.default_metrics.char_width *. 16_000.)

let sample height : Heightmap.measurement = { height; space_before = 0. }

let sample_lines view height_at measure_geometry =
  let open V in
  let window = viewport view in
  let line_heights (candidate : viewport) =
    if candidate <> window then []
    else
      List.map
        (fun (block : block_info) -> sample (height_at block))
        (viewport_line_blocks view)
  in
  measure view ~geometry:measure_geometry ~line_heights ()

let anchor_delta view =
  match V.scroll_anchor view with
  | Some (At_position { pos; top }) -> (V.line_block_at view pos).top -. top
  | Some (At_end height) -> V.document_height view -. height
  | None -> failwith "missing scroll anchor"

let big_lines view ~offset ~bottom =
  let measure_geometry = geometry ~scrolled_to_bottom:bottom offset 100. in
  sample_lines view
    (fun line -> if line.from >= 100 && line.from < 110 then 42. else 14.)
    measure_geometry

let stabilizes_middle () =
  let state = state (String.make 400 '\n') in
  let initial, _ = scroll (V.create state ~decorations:[]) 1_400. 100. in
  let offset = (V.line_block_at initial 300).top in
  let view, _ = big_lines initial ~offset ~bottom:false in
  let anchored_offset =
    match V.scroll_adjustment view with
    | Some (Scroll_by delta) when equal_float 280. delta -> offset +. delta
    | _ -> failwith "expected a scroll correction for ten taller lines"
  in
  expect "middle keeps the anchored line at its previous pixel"
    (equal_float (V.line_block_at view 300).top anchored_offset)

let stabilizes_end () =
  let state = state (String.make 400 '\n') in
  let initial, _ = scroll (V.create state ~decorations:[]) 1_400. 100. in
  let offset = V.content_height initial -. 100. in
  let view, _ = big_lines initial ~offset ~bottom:true in
  let anchored_offset = offset +. anchor_delta view in
  expect "the newly measured lines grew the document"
    (equal_float 280. (anchor_delta view));
  expect "host is instructed to preserve its bottom pin"
    (V.scroll_adjustment view = Some Scroll_to_bottom);
  expect "bottom stays pinned"
    (equal_float (V.content_height view -. 100.) anchored_offset)

let vertical_virtualization () =
  let state = state ("<" ^ repeat 10_000 "long line " ^ ">") in
  let length = Text.length (Editor_state.doc state) in
  let metrics = { V.default_metrics with line_wrapping = true } in
  let view, _ = scroll (V.create state ~metrics ~decorations:[]) 0. 100. in
  let text = rendered_text state (V.visible_ranges view) in
  let rendered_length view =
    List.fold_left
      (fun len ({ from; to_ } : V.viewport) -> len + to_ - from)
      0 (V.visible_ranges view)
  in
  expect "top omits most text" (String.length text < length);
  expect "left marker retained" (contains '<' text);
  expect "visible ranges omit virtualized text"
    (rendered_length view < (V.viewport view).to_ - (V.viewport view).from);
  let state, view, _ =
    update view state [ selection (length / 2) (length / 2) ]
  in
  let view, _ = scroll view ((V.content_height view /. 2.) +. 100.) 100. in
  let text = rendered_text state (V.visible_ranges view) in
  expect "middle omits both markers"
    (String.length text < length && not (contains '<' text || contains '>' text));
  let view, _ = scroll view (V.content_height view -. 100.) 100. in
  let text = rendered_text state (V.visible_ranges view) in
  expect "bottom is virtualized and includes the right marker"
    (String.length text < length && contains '>' text)

let widget at estimated_height =
  let widget = Decoration.Widget.create ~estimated_height () in
  let deco = Decoration.widget ~block:true ~side:1 widget in
  [ Decoration.set [ Decoration.range deco ~from:at ~to_:at ] ]

let updates_widget_height () =
  let state = state "a\nb\nc\nd" in
  let view = V.create state ~decorations:(widget 1 10.) in
  let geometry = geometry 0. 100. in
  let measure_widget view height =
    V.measure view ~geometry
      ~line_heights:(fun _ -> List.map sample [ 14.; height; 14.; 14.; 14. ])
      ()
  in
  let view, _ = measure_widget view 10. in
  let view, flags = measure_widget view 30. in
  let second_line = List.nth (V.viewport_line_blocks view) 1 in
  expect "widget resize sets the height flag" flags.height_changed;
  expect "second line top includes the new widget height"
    (equal_float 44. second_line.top)

let does_not_overcompensate () =
  let state = state (String.make 400 '\n') in
  let decorations = widget 200 1. in
  let view = V.create state ~decorations in
  let target = { V.range = Selection_range.cursor 205; y = Start } in
  let _, view, _ = update view state ~decorations ~scroll_target:target [] in
  let geometry = geometry (V.line_block_at view 205).top 100. in
  let measure view geometry =
    let line_heights (window : V.viewport) =
      if window <> V.viewport view then []
      else
        let line (b : V.block_info) =
          let height = match b.content with V.Text _ -> 14. | _ -> 100. in
          sample height
        in
        List.concat_map
          (fun (b : V.block_info) ->
            match b.content with
            | V.Composite blocks -> List.map line blocks
            | _ -> [ line b ])
          (V.viewport_line_blocks view)
    in
    fst (V.measure view ~geometry ~line_heights ())
  in
  let view = measure view geometry |> V.clear_scroll_target in
  let offset = (V.line_block_at view 205).top in
  let geometry =
    {
      geometry with
      scroll_offset = offset;
      pixel_viewport =
        { geometry.pixel_viewport with top = offset; bottom = offset +. 100. };
    }
  in
  let view = fst (V.measure view ~geometry ()) in
  let _, view, _ =
    update view state ~decorations:(widget 200 1.) [ selection 205 205 ]
  in
  expect "recreated widget temporarily uses its poor estimate"
    ((V.line_block_at view 205).top < offset);
  let view = measure view geometry in
  expect "remeasurement restores the widget's effective height"
    (equal_float offset (V.line_block_at view 205).top);
  expect "remeasurement does not move the scroll anchor"
    (V.scroll_adjustment view = None)

let viewport_gap_edit () =
  let state = state (repeat 500 "a\n") in
  let marker = Decoration.mark ~class_name:"x" () in
  let decoration from =
    [ Decoration.set [ Decoration.range marker ~from ~to_:(from + 1) ] ]
  in
  let view, _ = scroll (V.create state ~decorations:(decoration 600)) 0. 100. in
  let tr =
    Transaction.spec ~changes:(edit ~insert:"  " 500)
      ~selection:(Editor_selection.single ~head:1_002 0)
      ()
  in
  let _, view, _ = update view state ~decorations:(decoration 602) [ tr ] in
  expect "the main viewport remains inside the edited gap"
    ((V.viewport view).to_ < 500);
  expect "selection endpoint at the new document end is rendered"
    (List.exists (in_range 1_002) (V.render_windows view))

let viewport_update_flag () =
  let state = state (repeat 500 "x\n") in
  let view = V.create state ~decorations:[] in
  expect "initial viewport starts at the document start"
    ((V.viewport view).from = 0);
  let view, flags = scroll view 2_000. 300. in
  expect "first scroll changes and moves the viewport"
    (flags.viewport_moved && flags.viewport_changed
   && (V.viewport view).from > 0);
  let _, flags = scroll view 4_000. 300. in
  expect "second scroll changes the viewport" flags.viewport_changed

let tests =
  [
    ("only draws visible content", only_draws_visible_content);
    ("scrolls the selection into view when asked", scrolls_selection_into_view);
    ("can scroll ranges into view", can_scroll_ranges_into_view);
    ("keeps a drawn area around selection ends", keeps_selection_ends);
    ( "hides parts of long lines that are horizontally out of view",
      horizontal_virtualization );
    ("stabilizes the scroll position in the middle", stabilizes_middle);
    ("stabilizes the scroll position at the end", stabilizes_end);
    ( "doesn't overcompensate scroll position for poorly estimated height",
      does_not_overcompensate );
    ( "hides parts of long lines that are vertically out of view",
      vertical_virtualization );
    ("updates height info when a widget changes size", updates_widget_height);
    ( "properly updates the viewport gap when changes fall inside it",
      viewport_gap_edit );
    ("calls update when the viewport changes", viewport_update_flag);
  ]
