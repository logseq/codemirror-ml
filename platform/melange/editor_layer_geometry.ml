(* Adapted from CodeMirror View's layer.ts and cursor.ts, MIT licensed. *)
module View = Codemirror_ml_view
module E = View.Editor_view
module Layer = View.Layer
module Scroll = View.Scroll_layout
module Bidi = View.Bidi
module Block = View.View_state
module State = Codemirror_ml_state

type style

external computed_style : Dom.window -> Dom.element -> style
  = "getComputedStyle"
[@@mel.send]

external property : style -> string -> string = "getPropertyValue" [@@mel.send]
external client_width : Dom.element -> float = "clientWidth" [@@mel.get]

external query : Dom.element -> string -> Dom.element option = "querySelector"
[@@mel.send] [@@mel.return null_to_opt]

let direction : Bidi.direction -> Scroll.direction = function
  | Ltr -> Ltr
  | Rtl -> Rtl

let rect left top right bottom : Scroll.rect = { left; top; right; bottom }

let element_rect element =
  let box = Geometry.element_box element in
  rect (Geometry.left box) (Geometry.top box) (Geometry.right box)
    (Geometry.bottom box)

let origin ~scroller view =
  let scale = E.layout_scale view in
  Layer.origin
    ~direction:(direction (E.text_direction view))
    ~bounds:(element_rect scroller) ~client_width:(client_width scroller)
    ~scroll_left:(Dom.scroll_left scroller)
    ~scroll_top:(Dom.scroll_top scroller) ~scale_x:scale.x ~scale_y:scale.y

let interval from to_ : Layer.interval = { from; to_ }

let text_block (block : Block.block_info) =
  match block.content with Text _ -> true | _ -> false

let block_at view pos side =
  let line = E.line_block_at view pos in
  match line.content with
  | Composite children ->
      let rec find best = function
        | [] -> best
        | (block : Block.block_info) :: rest ->
            let stop = Block.block_end block in
            if block.from > pos then best
            else if stop < pos then find best rest
            else if block.from < pos && pos < stop then Some block
            else
              let best =
                match best with
                | None -> Some block
                | Some current
                  when text_block block
                       && ((not (text_block current))
                          ||
                          match side with
                          | Scroll.Before -> block.from < pos
                          | After -> stop > pos) ->
                    Some block
                | _ -> best
              in
              find best rest
      in
      Option.value (find None children) ~default:line
  | _ -> line

let css style name =
  Option.fold ~none:"" ~some:(fun style -> property style name) style

let px value =
  let length = String.length value in
  if length <= 2 || String.sub value (length - 2) 2 <> "px" then 0.
  else
    match float_of_string_opt (String.sub value 0 (length - 2)) with
    | Some value when Float.is_finite value -> value
    | _ -> 0.

let read ~editor ~scroller ~content view =
  let window =
    Option.bind (Dom.owner_document (Dom.node_of_element content)) Dom.window
  in
  let line_css =
    Option.bind window (fun w ->
        Option.map (computed_style w) (query content ".cm-line"))
  in
  let line_style name = Float.trunc (px (css line_css name)) in
  let content_css = Option.map (fun w -> computed_style w content) window in
  let content_bounds = element_rect content in
  let viewport = E.viewport view in
  let document = State.Editor_state.doc (E.state view) in
  let y_scale = (E.layout_scale view).y in
  let white_space = css content_css "white-space" in
  let latest_line = ref None in
  let line_and_order pos =
    match !latest_line with
    | Some (((line : State.Text.line), _) as found)
      when line.from <= pos && pos <= line.to_ ->
        found
    | _ ->
        let line = State.Text.line_at document pos in
        let found = (line, E.bidi_spans view line) in
        latest_line := Some found;
        found
  in
  let coords_at pos association =
    let assoc =
      match association with
      | Layer.Before -> -1
      | After -> 1
      | Before_block -> -2
      | After_block -> 2
    in
    Option.map
      (fun (box : View.View_host.rect) ->
        let edge =
          if box.left = box.right then box.left
          else
            let line, spans = line_and_order pos in
            let span =
              spans.(Bidi.find_span spans ~index:(pos - line.from) ~level:None
                       ~assoc)
            in
            if Bidi.direction_of_span span = Rtl = (assoc > 0) then box.right
            else box.left
        in
        rect edge box.top edge box.bottom)
      (E.coords_at_pos ~assoc view pos)
  in
  let block_at pos side : Layer.block =
    let block = block_at view pos side in
    {
      interval = interval block.from (Block.block_end block);
      top = block.top;
      bottom = Block.block_bottom block;
      kind =
        (match block.content with Text breaks -> Text breaks | _ -> Widget);
    }
  in
  let rec contains_text_at y (block : Block.block_info) =
    match block.content with
    | Text _ -> true
    | Composite children ->
        List.exists
          (fun (child : Block.block_info) ->
            child.top <= y
            && y < Block.block_bottom child
            && contains_text_at y child)
          children
    | _ -> false
  in
  {
    Layer.origin = origin ~scroller view;
    viewport = interval viewport.from viewport.to_;
    visible_ranges =
      List.map
        (fun (range : View.View_host.range) -> interval range.from range.to_)
        (E.visible_ranges view);
    direction = direction (E.text_direction view);
    editor_bounds = element_rect editor;
    content_bounds;
    line_padding_left = line_style "padding-left";
    line_padding_right = line_style "padding-right";
    text_indent = line_style "text-indent";
    line_wrapping =
      white_space <> "" && white_space <> "pre" && white_space <> "nowrap";
    default_line_height = px (css content_css "line-height") *. y_scale;
    coords_at;
    pos_at_coords = (fun ~x ~y -> E.pos_at_coords view { x; y });
    block_at;
    text_at_height =
      (fun y -> contains_text_at y (E.line_block_at_height view y));
    line_at =
      (fun pos ->
        let line, order = line_and_order pos in
        ( interval line.from line.to_,
          Array.to_list
            (Array.map
               (fun (span : Bidi.span) : Layer.span ->
                 {
                   interval = interval span.from span.to_;
                   direction = direction (Bidi.direction_of_span span);
                 })
               order) ));
  }
