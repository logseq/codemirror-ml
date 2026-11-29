(** A directed or undirectional range of UTF-16 editor positions. *)

type t

val from : t -> int
val to_ : t -> int
val anchor : t -> int
val head : t -> int
val is_empty : t -> bool

val assoc : t -> int
(** Cursor attachment to the previous character [-1], the next character [1], or neither [0]. *)

val is_undirectional : t -> bool
val bidi_level : t -> int option
val goal_column : t -> int option
(** Legacy integer goal. Pixel goals within the integer range are truncated
    toward zero. *)

val goal_column_px : t -> float option
(** Horizontal client pixels from the content edge, including fractional positions. *)

val copy_goal_column : from:t -> t -> t
(** Copy the vertical movement goal while preserving its stored precision. *)

val cursor :
  ?assoc:int -> ?bidi_level:int -> ?goal_column:int -> ?goal_column_px:float -> int -> t

val range :
  ?goal_column:int ->
  ?goal_column_px:float ->
  ?bidi_level:int ->
  ?assoc:int ->
  anchor:int ->
  int ->
  t
(** If both goal arguments are given, the pixel value takes precedence. *)

val undirectional : from:int -> int -> t

val map : t -> ?assoc:int -> Change_desc.t -> t
(** Nonempty ranges map their endpoints independently, so a mapped range can have [from > to_]. *)

val extend : t -> ?assoc:int -> ?to_:int -> int -> t
val equal : t -> t -> ?include_assoc:bool -> unit -> bool

val to_json : t -> Json.t
(** Encodes anchor and head. Cursor metadata is transient. *)

val of_json : Json.t -> t
(** Raises [Invalid_argument] when the JSON lacks integral anchor and head positions. *)
