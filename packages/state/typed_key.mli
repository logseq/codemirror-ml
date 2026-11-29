type 'a t
(** Generative keys for extensible, heterogeneous, type-safe values. *)

type (_, _) equality = Refl : ('a, 'a) equality

val create : unit -> 'a t
(** Each invocation creates a new identity, even for the same type. *)

val equal : 'a t -> 'b t -> ('a, 'b) equality option

val id : 'a t -> int
(** An ordering and lookup identifier scoped to one loaded library instance. Do
    not persist it. *)
