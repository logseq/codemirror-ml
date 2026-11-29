(** Native viewport coordinates in CSS pixels. Rectangle lists are accessed
    lazily, in browser order. *)

type rect
type rects
type scratch

val left : rect -> float
val top : rect -> float
val right : rect -> float
val bottom : rect -> float
val rect : x:float -> y:float -> width:float -> height:float -> rect

val length : rects -> int
val get : rects -> int -> rect option
val element_box : Dom.element -> rect
val element_rects : Dom.element -> rects
val scratch : Dom.document -> scratch
val text_rects : scratch -> Dom.text -> from:int -> to_:int -> rects
(** Reuse a browser range. The offsets are UTF-16 code units. Use a scratch
    range for the document owning the text node. The returned collection is
    a browser snapshot and remains valid when the scratch range is reused. *)

val text_box : scratch -> Dom.text -> from:int -> to_:int -> rect
