open Codemirror_ml_melange
module Scroll = Codemirror_ml_melange__Editor_scroll
module Target = Codemirror_ml_view__Scroll_target
module State = Codemirror_ml_state

let check message condition = if not condition then failwith message

let run () =
  let root = Dom.Document (Option.get (Dom.global_document ())) in
  let element selector = Option.get (Dom.query_selector root selector) in
  let scroller = element "#editor" in
  let ancestor = element "#ancestor" in
  let caret = element "#target" in
  let line_top pos =
    check "snapshot reference position" (pos = 0);
    Some 220.
  in
  let coords_at _side _pos = Some (Geometry.element_box caret) in
  let apply = Scroll.apply ~scroller ~coords_at ~line_top in
  let request =
    Target.make ~x:Start ~y:Center ~x_margin:0. ~y_margin:0.
      (State.Selection_range.cursor 0)
  in
  check "the reveal moved" (apply request = `Scrolled);
  check "RTL scroll position is negative" (Dom.scroll_left scroller < 0.);
  let port = Geometry.element_box scroller in
  let marker = Geometry.element_box caret in
  let right_inset = Geometry.right port -. Geometry.right marker in
  check "aligned to the visual right edge" (abs_float right_inset <= 1.);
  let center rect = (Geometry.top rect +. Geometry.bottom rect) /. 2. in
  check "centered vertically in the scaled scroller"
    (abs_float (center port -. center marker) <= 1.);
  let ancestor_offset = Dom.scroll_top ancestor in
  check "the outer scrollport moved to reveal the target" (ancestor_offset > 0.);
  let snapshot =
    Target.snapshot ~anchor:0 ~line_top:220. ~scroll_top:40. ~scroll_left:(-50.)
  in
  let snapshot =
    Option.get (State.State_effect.get Target.effect_key snapshot)
  in
  check "snapshot moved" (apply snapshot = `Scrolled);
  check "snapshot restores local scroll coordinates"
    (Dom.scroll_left scroller = -50. && Dom.scroll_top scroller = 40.);
  check "snapshot leaves the ancestor scroll position alone"
    (Dom.scroll_top ancestor = ancestor_offset);
  check "second restore does not move" (apply snapshot = `Unchanged)
