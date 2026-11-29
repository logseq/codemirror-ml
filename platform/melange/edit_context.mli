(** Optional browser EditContext transport. Positions address the context's
    UTF-16 buffer. The editor owns mapping them to document positions. *)

type t

val supported : Dom.element -> bool
val create : Dom.element -> text:Utf16.t -> anchor:int -> head:int -> t option
val attach : Dom.element -> t -> unit
val detach : Dom.element -> t -> unit
(** Clear the element's context only when it is still the supplied context. *)

val text : t -> Utf16.t
val selection : t -> int * int
val update_text : t -> from:int -> to_:int -> Utf16.t -> unit
val update_selection : t -> anchor:int -> head:int -> unit
val update_control_bounds : t -> Geometry.rect -> unit
val update_selection_bounds : t -> Geometry.rect -> unit
val update_character_bounds : t -> from:int -> Geometry.rect array -> unit

type text_update = { from : int; to_ : int; text : Utf16.t; anchor : int; head : int }
type format

val format_range : format -> int * int
val underline_style : format -> string
val underline_thickness : format -> string

type handlers = {
  text_update : text_update -> unit;
  format_update : format array -> unit;
  character_bounds_update : from:int -> to_:int -> unit;
  composition_start : unit -> unit;
  composition_end : unit -> unit;
}

type subscription
val listen : t -> handlers -> subscription
val remove : subscription -> unit
