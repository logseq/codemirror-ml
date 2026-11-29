(** Typed view plugin identities, registrations, and per-editor instances. *)

type ('view, 'value) spec = {
  update : 'value -> 'view View_update.t -> unit;
  doc_view_update : 'value -> 'view -> unit;
  destroy : 'value -> unit;
  event_handlers : (string * ('value -> 'view -> View_event.t -> bool)) list;
  event_observers : (string * ('value -> 'view -> View_event.t -> unit)) list;
}

val default_spec : ('view, 'value) spec

type ('view, 'arg, 'value) t

val define :
  ('view -> 'arg -> 'value) -> ('view, 'value) spec -> ('view, 'arg, 'value) t

type 'view source

val source : ('view, 'arg, 'value) t -> 'arg -> 'view source
val unique : 'view source list -> 'view source list
val same_sources : 'view source list -> 'view source list -> bool

type 'view registry

val create : unit -> 'view registry

val synchronize :
  'view registry ->
  'view source list ->
  update:'view View_update.t option ->
  report:(string -> exn -> unit) ->
  'view ->
  unit
(** Reconcile the registrations and deliver the update to surviving instances. A
    lookup can bring forward work scheduled for an instance. *)

val lookup :
  'view registry ->
  ('view, 'arg, 'value) t ->
  report:(string -> exn -> unit) ->
  'view ->
  'value option

val doc_view_update :
  'view registry -> report:(string -> exn -> unit) -> 'view -> unit

val handle_event :
  'view registry ->
  report:(string -> exn -> unit) ->
  observe:(unit -> unit) ->
  'view ->
  View_event.t ->
  unit

val event_names : 'view registry -> string list
val destroy : 'view registry -> report:(string -> exn -> unit) -> unit
