(** Heterogeneous requests collected during a frame. *)

type key

val key : unit -> key

type ('view, 'value) request

val request :
  ?key:key ->
  ?write:('value -> 'view -> unit) ->
  ('view -> 'value) ->
  ('view, 'value) request

type 'view queue

val create : unit -> 'view queue
val add : 'view queue -> ('view, 'value) request -> unit
val is_empty : 'view queue -> bool
val clear : 'view queue -> unit

val read : 'view queue -> report:(exn -> unit) -> 'view -> unit -> unit
(** Drain the pending requests and run the reads. The returned function runs the
    corresponding writes and can be invoked once. *)
