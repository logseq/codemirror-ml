type t = { from : int; to_ : int }
(** A half-open range of UTF-16 code-unit positions. *)

val make : from:int -> to_:int -> t
