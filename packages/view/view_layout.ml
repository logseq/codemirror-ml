(* Translate host samples into the content-local geometry used by View_state. *)

module State = Codemirror_ml_state

type t = {
  mutable state : View_state.t;
  mutable sample : View_host.layout option;
}

let create ~wrapping ~decorations state =
  let metrics = { View_state.default_metrics with line_wrapping = wrapping } in
  { state = View_state.create ~metrics state ~decorations; sample = None }

let range (range : View_state.viewport) : View_host.range =
  { from = range.from; to_ = range.to_ }

let viewport t = range (View_state.viewport t.state)
let visible_ranges t = List.map range (View_state.visible_ranges t.state)
let render_ranges t = List.map range (View_state.render_windows t.state)
let in_view t = View_state.in_view t.state

let flags (flags : View_state.flags) =
  {
    View_update.no_flags with
    height = flags.height_changed;
    geometry = flags.geometry_changed;
    viewport = flags.viewport_changed;
    viewport_moved = flags.viewport_moved;
  }

let scroll_target (target : Scroll_target.t) : View_state.scroll_target =
  let y =
    match target.y with
    | Nearest -> View_state.Nearest
    | Start -> Start
    | End -> End
    | Center -> Center
  in
  { range = target.range; y }

let update t ~changes ~target ~decorations state =
  let scroll_target = Option.map scroll_target target in
  let layout =
    if Option.is_none target then View_state.clear_scroll_target t.state
    else t.state
  in
  let state, changes =
    View_state.update layout ~state ~changes ~decorations ?scroll_target ()
  in
  t.state <- state;
  flags changes

let positive value fallback =
  if Float.is_finite value && value > 0. then value else fallback

let measure t ~sample ~line_heights =
  t.sample <- sample;
  let geometry, metrics =
    match sample with
    | None ->
        ({ View_state.initial_geometry with editor_in_window = false }, None)
    | Some (sample : View_host.layout) ->
        let vp = sample.viewport and origin = sample.document_origin in
        let sx = positive sample.scale.x 1.
        and sy = positive sample.scale.y 1. in
        let height = positive sample.line_height 14.
        and char_width = positive sample.char_width 7. in
        let direction =
          match sample.direction with
          | Left_to_right -> View_state.Ltr
          | Right_to_left -> Rtl
        in
        let geometry : View_state.geometry =
          {
            pixel_viewport =
              {
                left = vp.left -. origin.x;
                right = vp.right -. origin.x;
                top = vp.top -. origin.y;
                bottom = vp.bottom -. origin.y;
              };
            content_width = sample.content_width *. sx;
            content_height = sample.content_height *. sy;
            editor_width = sample.editor_size.x;
            editor_height = sample.editor_size.y;
            padding_top = sample.padding_top *. sy;
            padding_bottom = sample.padding_bottom *. sy;
            scale_x = sx;
            scale_y = sy;
            scroll_offset = sample.scroll_offset;
            scrolled_to_bottom = sample.scrolled_to_bottom;
            editor_in_window = true;
            direction;
          }
        in
        let metrics : View_state.metrics =
          {
            line_height = height *. sy;
            char_width = char_width *. sx;
            text_height = positive sample.text_height height *. sy;
            line_length = max 5. (sample.content_width /. char_width);
            line_wrapping = sample.wrapping;
          }
        in
        (geometry, Some metrics)
  in
  let line_heights =
    Option.map (fun _ viewport -> line_heights (range viewport)) sample
  in
  let state, changes =
    View_state.measure t.state ~geometry ?metrics ?line_heights ()
  in
  t.state <- state;
  flags changes

let line_block_at t pos = View_state.line_block_at t.state pos
let document_height t = View_state.document_height t.state
let metrics t = View_state.metrics t.state
let sample t = t.sample

let line_block_at_height t height =
  View_state.line_block_at_height t.state height

let element_at_height t height = View_state.element_at_height t.state height

let document_top t =
  match t.sample with Some sample -> sample.document_origin.y | None -> 0.

let viewport_line_blocks t = View_state.viewport_line_blocks t.state
let content_height t = View_state.content_height t.state
let document_padding_top t = (View_state.geometry t.state).padding_top
let scale_y t = (View_state.geometry t.state).scale_y
let line_gap_decorations t = View_state.line_gap_decorations t.state
let clear_scroll_target t = t.state <- View_state.clear_scroll_target t.state
let clear_scroll_anchor t = t.state <- View_state.clear_scroll_anchor t.state

let scroll_adjustment t =
  Option.map
    (function
      | View_state.Scroll_by y -> `By y | Scroll_to_bottom -> `To_bottom)
    (View_state.scroll_adjustment t.state)

let direction t =
  match (View_state.geometry t.state).direction with
  | Ltr -> Bidi.Ltr
  | Rtl -> Rtl

let scale t : View_host.point =
  let geometry = View_state.geometry t.state in
  { x = geometry.scale_x; y = geometry.scale_y }

let gap_rect t doc ~from ~to_ : View_host.rect =
  let edge pos =
    (* A separate render window may contain only the final empty line. In
       that case its position is also the end of the preceding gap. *)
    if pos = State.Text.length doc
       && not
            (List.exists
               (fun (window : View_state.viewport) -> window.from = pos)
               (View_state.render_windows t.state))
    then View_state.document_height t.state
    else
      let block = line_block_at t pos in
      if pos = block.from then block.top else View_state.block_bottom block
  in
  let geometry = View_state.geometry t.state in
  let scale = geometry.scale_y in
  let top = (edge from +. geometry.padding_top) /. scale in
  {
    left = 0.;
    right = geometry.content_width /. geometry.scale_x;
    top;
    bottom = max top ((edge to_ +. geometry.padding_top) /. scale);
  }

let estimate_hit t (point : View_host.point) =
  Option.map
    (fun (sample : View_host.layout) ->
      let origin = sample.document_origin in
      let block = line_block_at_height t (point.y -. origin.y) in
      let local_x = point.x -. origin.x in
      let width = positive sample.scale.x 1. *. positive sample.char_width 7. in
      let offset =
        match sample.direction with
        | Left_to_right -> local_x /. width
        | Right_to_left ->
            ((sample.content_width *. sample.scale.x) -. local_x) /. width
      in
      let offset = max 0. (min (float_of_int block.length) offset) in
      let column = int_of_float (Float.round offset) in
      {
        View_host.pos = block.from + column;
        assoc = (if float_of_int column > offset then -1 else 1);
      })
    t.sample
