(** A half-open range of UTF-16 code-unit positions. *)
type t = { from : int; to_ : int }

val make : from:int -> to_:int -> t
