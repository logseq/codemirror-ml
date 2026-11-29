(** Typed event payloads shared by view extensions and host adapters. *)

type 'a key
type t

val define : string -> 'a key
val create :
  ?default_prevented:bool -> ?on_prevent_default:(unit -> unit) ->
  'a key -> 'a -> t
(** The callback cancels the host event synchronously when a handler first
    prevents its default. *)
val plain : ?default_prevented:bool -> string -> t
val with_payload : 'a key -> 'a -> t -> t
(** Add another typed representation of the same named event. *)
val name : t -> string
val get : 'a key -> t -> 'a option
val default_prevented : t -> bool
val prevent_default : t -> unit
