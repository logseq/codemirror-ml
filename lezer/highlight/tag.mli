type t

val define :
  ?name:string -> ?parent:t -> unit -> (t, [ `Modified_parent ]) result
(** Define a fresh root tag or a subtype of an unmodified tag. Anonymous tags
    display as ["?"]. Names have no effect on identity. *)

val define_modifier : ?name:string -> unit -> t -> t
(** Each call creates a fresh modifier. Applying modifiers to a tag is
    idempotent and order-independent and returns an interned tag. *)

val equal : t -> t -> bool
val compare : t -> t -> int
val to_string : t -> string

val specificity : t -> t list
(** Starts with the tag itself. For each base from the most specific to its
    ancestors, lists modifier subsets in descending cardinality and breaks ties
    by the modifiers' definition order. *)

val define_base : ?name:string -> ?parent:t -> unit -> t
(** Internal constructor for the predefined unmodified tags. *)

val compile_first_match :
  ?usable:('a -> bool) -> (t list * 'a) list -> t -> 'a option
(** Compile all bindings once and look for the best usable match per tag. *)
