(* Based on CodeMirror View's dom.ts and docview.ts, MIT licensed. *)
open Codemirror_ml_state

type rect = { left : float; right : float; top : float; bottom : float }
type direction = Ltr | Rtl
type side = Before | After
type delta = { dx : float; dy : float }

type 'owner covered = {
  owner : 'owner;
  left : float option;
  right : float option;
  top : float option;
  bottom : float option;
}

type 'owner element = {
  bounds : rect;
  scale_x : float;
  scale_y : float;
  scroll_x : bool;
  scroll_y : bool;
  stop : bool;
  contains : 'owner -> bool;
  scroll_by : delta -> delta;
}

type 'owner ancestor =
  | Element of 'owner element
  | Viewport of rect * (delta -> unit)

let scale size offset =
  let scale = size /. offset in
  if
    (0.995 < scale && scale < 1.005)
    || (not (Float.is_finite scale))
    || abs_float (size -. offset) < 1.
  then 1.
  else scale

let element ~(bounds : rect) ~offset_width ~offset_height ~client_width
    ~client_height ~scroll_x ~scroll_y ~stop ~contains ~scroll_by =
  let scale_x = scale (bounds.right -. bounds.left) offset_width in
  let scale_y = scale (bounds.bottom -. bounds.top) offset_height in
  let bounds =
    {
      bounds with
      right = bounds.left +. (client_width *. scale_x);
      bottom = bounds.top +. (client_height *. scale_y);
    }
  in
  Element
    { bounds; scale_x; scale_y; scroll_x; scroll_y; stop; contains; scroll_by }

let viewport ~bounds ~scroll_by = Viewport (bounds, scroll_by)

let edge combine previous = function
  | None -> previous
  | Some edge -> combine previous edge

let clip_margins bounds covered =
  List.fold_left
    (fun (clip : rect) margin ->
      {
        left = edge max clip.left margin.left;
        right = edge min clip.right margin.right;
        top = edge max clip.top margin.top;
        bottom = edge min clip.bottom margin.bottom;
      })
    bounds covered

let nearest ~side ~margin ~low ~high ~start ~stop =
  let align_start = start -. (low +. margin) in
  let align_end = stop -. high +. margin in
  if start < low +. margin then
    if side = After && stop > high +. align_start then align_end
    else align_start
  else if stop > high -. margin then
    if side = Before && start < low +. align_end then align_start else align_end
  else 0.

let vertical ~(clip : rect) ~(rect : rect) ~side ~margin = function
  | Scroll_target.Nearest ->
      nearest ~side ~margin ~low:clip.top ~high:clip.bottom ~start:rect.top
        ~stop:rect.bottom
  | strategy ->
      let height = rect.bottom -. rect.top in
      let available = clip.bottom -. clip.top in
      let top =
        match strategy with
        | Center when height <= available ->
            rect.top +. (height /. 2.) -. (available /. 2.)
        | Start -> rect.top -. margin
        | Center when side = Before -> rect.top -. margin
        | End | Center | Nearest -> rect.bottom -. available +. margin
      in
      top -. clip.top

let horizontal ~(clip : rect) ~(rect : rect) ~side ~direction ~margin = function
  | Scroll_target.Nearest ->
      nearest ~side ~margin ~low:clip.left ~high:clip.right ~start:rect.left
        ~stop:rect.right
  | strategy ->
      let available = clip.right -. clip.left in
      let left =
        match strategy with
        | Center ->
            rect.left +. ((rect.right -. rect.left) /. 2.) -. (available /. 2.)
        | Start when direction = Ltr -> rect.left -. margin
        | End when direction = Rtl -> rect.left -. margin
        | Start | End | Nearest -> rect.right -. available +. margin
      in
      left -. clip.left

let intersect (bounds : rect) (rect : rect) : rect =
  {
    left = max rect.left bounds.left;
    right = min rect.right bounds.right;
    top = max rect.top bounds.top;
    bottom = min rect.bottom bounds.bottom;
  }

let translate (rect : rect) { dx; dy } : rect =
  {
    left = rect.left -. dx;
    right = rect.right -. dx;
    top = rect.top -. dy;
    bottom = rect.bottom -. dy;
  }

let scroll_rect_into_view ancestors ~covered ~side ~direction ~x ~y ~x_margin
    ~y_margin rect =
  let movement ~scroll_x ~scroll_y bounds covered rect x y =
    let clip = clip_margins bounds covered in
    {
      dx =
        (if scroll_x then
           horizontal ~clip ~rect ~side ~direction ~margin:x_margin x
         else 0.);
      dy =
        (if scroll_y then vertical ~clip ~rect ~side ~margin:y_margin y else 0.);
    }
  in
  let next_strategy requested moved strategy =
    if moved <> 0. && abs_float (moved -. requested) < 1. then
      Scroll_target.Nearest
    else strategy
  in
  let rec loop covered rect x y = function
    | [] -> ()
    | Viewport (bounds, scroll_by) :: _ ->
        let move =
          movement ~scroll_x:true ~scroll_y:true bounds covered rect x y
        in
        if move.dx <> 0. || move.dy <> 0. then scroll_by move
    | Element element :: rest ->
        if element.scroll_x || element.scroll_y then (
          let move =
            movement ~scroll_x:element.scroll_x ~scroll_y:element.scroll_y
              element.bounds covered rect x y
          in
          let rect, x, y =
            if move.dx = 0. && move.dy = 0. then (rect, x, y)
            else
              let actual =
                element.scroll_by
                  {
                    dx = move.dx /. element.scale_x;
                    dy = move.dy /. element.scale_y;
                  }
              in
              let moved =
                {
                  dx = actual.dx *. element.scale_x;
                  dy = actual.dy *. element.scale_y;
                }
              in
              ( translate rect moved,
                next_strategy move.dx moved.dx x,
                next_strategy move.dy moved.dy y )
          in
          if not element.stop then
            loop
              (List.filter
                 (fun margin -> not (element.contains margin.owner))
                 covered)
              (intersect element.bounds rect)
              x y rest)
        else if not element.stop then loop covered rect x y rest
  in
  loop covered rect x y ancestors

let range_rect ~coords_at range =
  let head = Selection_range.head range
  and anchor = Selection_range.anchor range in
  let assoc = Selection_range.assoc range in
  let head_side =
    if assoc < 0 || (assoc = 0 && head > anchor) then Before else After
  in
  match coords_at head head_side with
  | None -> None
  | Some (head_rect : rect) ->
      let side = if head < anchor then Before else After in
      let rect =
        if Selection_range.is_empty range then head_rect
        else
          match coords_at anchor side with
          | None -> head_rect
          | Some (other : rect) ->
              {
                left = min head_rect.left other.left;
                right = max head_rect.right other.right;
                top = min head_rect.top other.top;
                bottom = max head_rect.bottom other.bottom;
              }
      in
      Some (rect, side)

let reveal (target : Scroll_target.t) ?(handlers = [])
    ?(on_handler_error = fun _ -> ()) ~coords_at ~line_top ~set_scroll
    ~direction ~offset_width ~offset_height ~covered ancestors =
  if target.is_snapshot then
    set_scroll ~left:target.x_margin
      ~top:(line_top (Selection_range.head target.range) -. target.y_margin)
  else if
    not
      (List.exists
         (fun handler ->
           try handler target
           with exn ->
             on_handler_error exn;
             false)
         handlers)
  then
    match range_rect ~coords_at target.range with
    | None -> ()
    | Some (rect, side) ->
        let clamp size margin = max (min margin size) (-.size) in
        scroll_rect_into_view ancestors ~covered ~side ~direction ~x:target.x
          ~y:target.y
          ~x_margin:(clamp offset_width target.x_margin)
          ~y_margin:(clamp offset_height target.y_margin)
          rect
