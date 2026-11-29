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
val name : t -> string
val get : 'a key -> t -> 'a option
val add : 'a key -> 'a -> t -> unit
(** Attach a shared payload alongside the host's original payload. The key
    must have the same event name as the existing event. *)
val default_prevented : t -> bool
val prevent_default : t -> unit
val propagation_stopped : t -> bool
val stop_propagation : t -> unit

type pointer = { x : float; y : float; button : int }
val keyboard : Keymap.event key
val pointer_down : pointer key
val pointer_move : pointer key
val pointer_leave : pointer key
val before_input : Codemirror_ml_state.Utf16.t key
(** Plain text insertion requested by the host before committed input. *)

val paste : Clipboard.paste_payload key
(** Raw clipboard content on the cancelable ["paste"] event, before the
    editor applies clipboard filters or default paste behavior. *)
