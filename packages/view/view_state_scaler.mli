type t

val identity : t
val max_height : float

val create : height:float -> (int * int * float * float) list -> t
(** Windows in document order, each with its start, end, top and bottom. *)

val equal : t -> t -> bool
val to_pixels : t -> float -> float
val of_pixels : t -> float -> float
