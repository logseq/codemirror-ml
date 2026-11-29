type 'a t = { from : int; to_ : int; value : 'a Range_value.t }
(** A value associated with two document positions in UTF-16 code units. *)

val create : ?to_:int -> from:int -> 'a Range_value.t -> 'a t
(** The end defaults to the start. *)
