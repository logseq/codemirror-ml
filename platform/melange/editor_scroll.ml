(* Based on CodeMirror View's dom.ts and docview.ts, MIT licensed. *)
module Layout = Codemirror_ml_view.Scroll_layout
module Target = Codemirror_ml_view.Scroll_target

type result = [ `Unavailable | `Unchanged | `Scrolled ]
type style
type visual_viewport
type scroll_options

external connected : Dom.node -> bool = "isConnected" [@@mel.get]

external assigned_slot : Dom.node -> Dom.node option = "assignedSlot"
[@@mel.get] [@@mel.return nullable]

external node_type : Dom.node -> int = "nodeType" [@@mel.get]

external shadow_host : Dom.node -> Dom.node option = "host"
[@@mel.get] [@@mel.return undefined_to_opt]

external style : Dom.window -> Dom.element -> style = "getComputedStyle"
[@@mel.send]

external position : style -> string = "position" [@@mel.get]
external overflow_x : style -> string = "overflowX" [@@mel.get]
external overflow_y : style -> string = "overflowY" [@@mel.get]
external text_direction : style -> string = "direction" [@@mel.get]
external offset_width : Dom.element -> float = "offsetWidth" [@@mel.get]
external offset_height : Dom.element -> float = "offsetHeight" [@@mel.get]
external client_width : Dom.element -> float = "clientWidth" [@@mel.get]
external client_height : Dom.element -> float = "clientHeight" [@@mel.get]
external scroll_width : Dom.element -> float = "scrollWidth" [@@mel.get]
external scroll_height : Dom.element -> float = "scrollHeight" [@@mel.get]

external visual_viewport : Dom.window -> visual_viewport option
  = "visualViewport"
[@@mel.get] [@@mel.return nullable]

external visual_width : visual_viewport -> float = "width" [@@mel.get]
external visual_height : visual_viewport -> float = "height" [@@mel.get]
external visual_left : visual_viewport -> float = "offsetLeft" [@@mel.get]
external visual_top : visual_viewport -> float = "offsetTop" [@@mel.get]
external inner_width : Dom.window -> float = "innerWidth" [@@mel.get]
external inner_height : Dom.window -> float = "innerHeight" [@@mel.get]
external window_x : Dom.window -> float = "scrollX" [@@mel.get]
external window_y : Dom.window -> float = "scrollY" [@@mel.get]

external window_scroll_by : Dom.window -> float -> float -> unit = "scrollBy"
[@@mel.send]

external scroll_options : block:string -> scroll_options = "" [@@mel.obj]

external scroll_into_view : Dom.element -> scroll_options -> unit
  = "scrollIntoView"
[@@mel.send]

let rect bounds : Layout.rect =
  {
    left = Geometry.left bounds;
    right = Geometry.right bounds;
    top = Geometry.top bounds;
    bottom = Geometry.bottom bounds;
  }

let result moved = if moved then `Scrolled else `Unchanged

let scroll_element element (delta : Layout.delta) : Layout.delta =
  let dy =
    if delta.dy = 0. then 0.
    else
      let start = Dom.scroll_top element in
      Dom.set_scroll_top element (start +. delta.dy);
      Dom.scroll_top element -. start
  in
  let dx =
    if delta.dx = 0. then 0.
    else
      let start = Dom.scroll_left element in
      Dom.set_scroll_left element (start +. delta.dx);
      Dom.scroll_left element -. start
  in
  { dx; dy }

let scroll_window window changed (delta : Layout.delta) =
  let x = window_x window and y = window_y window in
  window_scroll_by window delta.dx delta.dy;
  if window_x window <> x || window_y window <> y then changed := true

let viewport window changed =
  let width, height =
    match visual_viewport window with
    | Some viewport -> (visual_width viewport, visual_height viewport)
    | None -> (inner_width window, inner_height window)
  in
  Layout.viewport
    ~bounds:{ left = 0.; right = width; top = 0.; bottom = height }
    ~scroll_by:(scroll_window window changed)

let user_scrollable = function "auto" | "scroll" -> true | _ -> false

let boundary style =
  match position style with "fixed" | "sticky" -> true | _ -> false

let composed_parent node =
  match assigned_slot node with
  | Some _ as slot -> slot
  | None -> Dom.parent node

let ancestors window document changed from =
  let body = Option.map Dom.node_of_element (Dom.body document) in
  let rec collect result = function
    | None -> List.rev result
    | Some node when Option.exists (Dom.same_node node) body ->
        List.rev (viewport window changed :: result)
    | Some node -> (
        match Dom.as_element node with
        | Some element ->
            let style = style window element in
            let stop = boundary style in
            let client_width = client_width element
            and client_height = client_height element in
            let scroll_x =
              scroll_width element > client_width
              && user_scrollable (overflow_x style)
            in
            let scroll_y =
              scroll_height element > client_height
              && user_scrollable (overflow_y style)
            in
            let result =
              if scroll_x || scroll_y then
                let bounds = rect (Geometry.element_box element) in
                let scroll_by delta =
                  let moved = scroll_element element delta in
                  if moved.dx <> 0. || moved.dy <> 0. then changed := true;
                  moved
                in
                let item =
                  Layout.element ~bounds ~offset_width:(offset_width element)
                    ~offset_height:(offset_height element) ~client_width
                    ~client_height ~scroll_x ~scroll_y ~stop
                    ~contains:(Dom.contains node) ~scroll_by
                in
                item :: result
              else result
            in
            if stop then List.rev result
            else collect result (composed_parent node)
        | None when node_type node = 11 -> collect result (shadow_host node)
        | None -> List.rev result)
  in
  collect [] (Some from)

let restore scroller line_top (target : Target.t) =
  let head = Codemirror_ml_state.Selection_range.head target.range in
  match line_top head with
  | None -> `Unavailable
  | Some line_top ->
      let left = Dom.scroll_left scroller and top = Dom.scroll_top scroller in
      Dom.set_scroll_top scroller (line_top -. target.y_margin);
      Dom.set_scroll_left scroller target.x_margin;
      result (Dom.scroll_top scroller <> top || Dom.scroll_left scroller <> left)

let scroll_stack element =
  let rec collect stack = function
    | None -> List.rev stack
    | Some node ->
        let stack =
          match Dom.as_element node with
          | Some element ->
              (element, Dom.scroll_left element, Dom.scroll_top element)
              :: stack
          | None -> stack
        in
        let parent =
          if node_type node = 11 then shadow_host node else Dom.parent node
        in
        collect stack parent
  in
  collect [] (Some (Dom.node_of_element element))

let mobile_reveal window (bounds : Layout.rect) line_at range =
  match visual_viewport window with
  | Some viewport -> (
      let height = visual_height viewport and top = visual_top viewport in
      if
        inner_height window -. height <= 1.
        || (bounds.top <= top +. height && bounds.bottom >= top)
      then false
      else
        match line_at (Codemirror_ml_state.Selection_range.head range) with
        | None -> false
        | Some line ->
            let stack = scroll_stack line in
            let left = visual_left viewport and y = window_y window in
            scroll_into_view line (scroll_options ~block:"nearest");
            (* Keep the browser's vertical reveal and undo horizontal changes
               to the layout scroll stack. *)
            let vertical_moved =
              List.fold_left
                (fun moved (element, left, top) ->
                  if Dom.scroll_left element <> left then
                    Dom.set_scroll_left element left;
                  moved || Dom.scroll_top element <> top)
                false stack
            in
            vertical_moved
            || window_y window <> y
            || visual_top viewport <> top
            || visual_left viewport <> left)
  | None -> false

let apply ?(covered = fun () -> []) ?direction ?(line_at = fun _ -> None)
    ~scroller ~coords_at ~line_top (target : Target.t) =
  let node = Dom.node_of_element scroller in
  if not (connected node) then `Unavailable
  else if target.is_snapshot then restore scroller line_top target
  else
    let coords_at pos side = Option.map rect (coords_at side pos) in
    match
      (Dom.owner_document node, Layout.range_rect ~coords_at target.range)
    with
    | Some document, Some (bounds, side) -> (
        match Dom.window document with
        | None -> `Unavailable
        | Some window ->
            let changed = ref false in
            let direction =
              match direction with
              | Some direction -> direction ()
              | None ->
                  if text_direction (style window scroller) = "rtl" then
                    Layout.Rtl
                  else Layout.Ltr
            in
            let clamp size margin = max (min margin size) (-.size) in
            let x_margin = clamp (offset_width scroller) target.x_margin in
            let y_margin = clamp (offset_height scroller) target.y_margin in
            let ancestors = ancestors window document changed node in
            Layout.scroll_rect_into_view ancestors ~covered:(covered ()) ~side
              ~direction ~x:target.x ~y:target.y ~x_margin ~y_margin bounds;
            let revealed = mobile_reveal window bounds line_at target.range in
            result (!changed || revealed))
    | _ -> `Unavailable
