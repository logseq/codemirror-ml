(* Based on the rectangle and scratch range utilities in dom.ts in
   @codemirror/view. Copyright (C) Marijn Haverbeke and contributors. MIT. *)

type rect
type rects
type scratch

external left : rect -> float = "left" [@@mel.get]
external top : rect -> float = "top" [@@mel.get]
external right : rect -> float = "right" [@@mel.get]
external bottom : rect -> float = "bottom" [@@mel.get]
external rect : x:float -> y:float -> width:float -> height:float -> rect = "DOMRect"
[@@mel.new]

external length : rects -> int = "length" [@@mel.get]
external get : rects -> int -> rect option = "item"
[@@mel.send] [@@mel.return null_to_opt]
external element_box : Dom.element -> rect = "getBoundingClientRect" [@@mel.send]
external element_rects : Dom.element -> rects = "getClientRects" [@@mel.send]
external scratch : Dom.document -> scratch = "createRange" [@@mel.send]
external set_start : scratch -> Dom.text -> int -> unit = "setStart" [@@mel.send]
external set_end : scratch -> Dom.text -> int -> unit = "setEnd" [@@mel.send]
external range_rects : scratch -> rects = "getClientRects" [@@mel.send]
external range_box : scratch -> rect = "getBoundingClientRect" [@@mel.send]

let set_range scratch text ~from ~to_ =
  set_end scratch text to_;
  set_start scratch text from

let text_rects scratch text ~from ~to_ =
  set_range scratch text ~from ~to_;
  range_rects scratch

let text_box scratch text ~from ~to_ =
  set_range scratch text ~from ~to_;
  range_box scratch
