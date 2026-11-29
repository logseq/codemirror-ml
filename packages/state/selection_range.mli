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

val cursor : ?assoc:int -> ?bidi_level:int -> ?goal_column:int -> int -> t
val range : ?goal_column:int -> ?bidi_level:int -> ?assoc:int -> anchor:int -> int -> t
val undirectional : from:int -> int -> t

val map : t -> ?assoc:int -> Change_desc.t -> t
(** Nonempty ranges map their endpoints independently, so a mapped range can have [from > to_]. *)

val extend : t -> ?assoc:int -> ?to_:int -> int -> t
val equal : t -> t -> ?include_assoc:bool -> unit -> bool

val to_json : t -> Json.t
(** Encodes anchor and head. Cursor metadata is transient. *)

val of_json : Json.t -> t
(** Raises [Invalid_argument] when the JSON lacks integral anchor and head positions. *)
