(** Merge partial configurations using typed keys from CodeMirror State's [config.ts]. *)

type 'a field
type t
type conflict = Conflict of string

val field : ?combine:('a -> 'a -> 'a) -> equal:('a -> 'a -> bool) -> string -> 'a field
(** Creates a fresh field identity. Reuse the same field value in each configuration.
    The name identifies the field in conflicts. Supply equality for the payload's
    semantics, such as [Int.equal] for integers or physical equality for functions. *)

val empty : t
val get : t -> 'a field -> 'a option
val set : t -> 'a field -> 'a -> t

val combine_config : ?defaults:t -> t list -> (t, conflict) result
(** Processes configurations from left to right. Equal values keep the first
    binding. Unequal values call the field's combiner, or return a conflict.
    Defaults fill only absent fields. *)
