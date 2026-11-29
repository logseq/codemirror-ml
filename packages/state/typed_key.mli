(** Generative keys for extensible, heterogeneous, type-safe values. *)
type 'a t
type (_, _) equality = Refl : ('a, 'a) equality

(** Each invocation creates a new identity, even for the same type. *)
val create : unit -> 'a t
val equal : 'a t -> 'b t -> ('a, 'b) equality option

(** A process-local ordering and lookup key. Do not persist this identifier. *)
val id : 'a t -> int
