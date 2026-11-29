(** ID-indexed node types used by a grammar and its tree buffers. *)

type t

val create : Node_type.t array -> t
(** Copy the given types. Raises [Invalid_argument] if a type's ID is different
    from its index in the array. *)

val get : t -> int -> Node_type.t

val types : t -> Node_type.t array
(** Return a copy of the type array, preserving the identities of its entries.
*)

val extend : t -> Node_type.prop_source list -> t
(** Return a new set with the sources applied to every type. Unmodified node
    types retain their identity. *)
