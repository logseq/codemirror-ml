(** Headless transaction entry points for [History]. Both modules use the
    same State field, configuration, effect facet and isolation annotation. *)

open Codemirror_ml_state

type config = History.config

val configure :
  ?min_depth:int ->
  ?new_group_delay_ms:float ->
  ?join_to_event:(Transaction.t -> bool -> bool) ->
  unit ->
  config

val history : ?config:config -> unit -> Extension.t
(** Installs the history field. If installed multiple times, explicit depths
    combine by maximum, delays by minimum, and joining predicates by logical OR.
    Grouping uses the state's millisecond clock or explicit timestamps. *)

val isolate_history : History.isolation Annotation.key
(** Prevents grouping on the selected side of a transaction. *)

val inverted_effects :
  ( Transaction.t -> State_effect.t list,
    (Transaction.t -> State_effect.t list) list )
  Facet.t
(** Providers run in facet order and return inverse effects in the transaction's
    starting document coordinates. *)

val undo : Editor_state.t -> Transaction.t option
(** Plans the undo transaction to dispatch against the given state. Returns
    [None] for read-only states, disabled history, or empty undo history. *)

val redo : Editor_state.t -> Transaction.t option
(** Plans the redo transaction under the same conditions as [undo]. *)
