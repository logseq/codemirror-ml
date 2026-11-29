(** An in-progress parse that can advance in steps. *)

type step = More | Done of Tree.t
type t

val create :
  advance:(unit -> step) ->
  parsed_pos:(unit -> int) ->
  stop_at:(int -> unit) ->
  t
(** The callbacks implement parser-specific progress and completion. On a stop
    request, [stop_at] receives the new ceiling and [advance] must finish once
    the parse reaches it. The resulting tree may include nodes beyond the
    ceiling. *)

val advance : t -> step
val parsed_pos : t -> int

val stop_at : t -> int -> unit
(** Requests completion at the given UTF-16 position. Raises [Invalid_argument]
    if the requested position is greater than a previous stop position. *)

val stopped_at : t -> int option
(** The most recent successful stop request, if any. *)
