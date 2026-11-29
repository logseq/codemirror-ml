(** Persistent indexed storage for tree children. Point updates copy a bounded
    array at each level and share all unaffected chunks. *)

type 'a t

val of_array : 'a array -> 'a t
val to_array : 'a t -> 'a array
val length : 'a t -> int
val get : 'a t -> int -> 'a
val set : 'a t -> int -> 'a -> 'a t
val fold_left : ('a -> 'b -> 'a) -> 'a -> 'b t -> 'a
val exists : ('a -> bool) -> 'a t -> bool
