(** Typed event payloads shared by view extensions and host adapters. *)

type 'a key
type t

val define : string -> 'a key
val create : ?default_prevented:bool -> 'a key -> 'a -> t
val plain : ?default_prevented:bool -> string -> t

val with_payload : t -> 'a key -> 'a -> t
(** Add a payload keyed by the same event name while preserving platform data.
*)

val name : t -> string
val get : 'a key -> t -> 'a option
val default_prevented : t -> bool
val prevent_default : t -> unit
