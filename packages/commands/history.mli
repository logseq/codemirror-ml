(** Backend-neutral transaction history. All positions provided by the algebra
    are zero-based UTF-16 code-unit offsets. *)

type isolation = Before | After | Full
type direction = Undo | Redo
type mode = Changes_only | Selection_first
type association = Associate_before | Associate_after

type changed_range = {
  from_before : int;
  to_before : int;
  from_after : int;
  to_after : int;
}

module type Algebra = sig
  type document
  type changes
  type mapping
  type selection
  type state_effect
  type transaction

  val changes : transaction -> changes
  val before_document : transaction -> document
  val before_selection : transaction -> selection
  val sets_selection : transaction -> bool
  val time_ms : transaction -> float
  val user_event : transaction -> string option
  val add_to_history : transaction -> bool
  val isolation : transaction -> isolation option
  val changes_empty : changes -> bool
  val describe : changes -> mapping
  val iter_changed_ranges : (changed_range -> unit) -> changes -> unit
  val invert_changes : changes -> document -> changes
  val invert_mapping : mapping -> mapping

  val compose_changes : changes -> changes -> changes
  (** Composition in application order. The second operand starts in the
      document produced by the first. *)

  val compose_mappings : mapping -> mapping -> mapping

  val map_changes : changes -> mapping -> changes
  (** The operands start in the same document. [map_changes changes over] orders
      [changes] after concurrent [over], and [map_before mapping over] orders
      [mapping] before concurrent [over]. *)

  val map_before : mapping -> mapping -> mapping
  val selection_equal : selection -> selection -> bool

  val selection_shape : selection -> bool list
  (** One Boolean per range, true for an empty range. *)

  val map_selection : association -> selection -> mapping -> selection

  val invert_effects : transaction -> state_effect list
  (** Inverters are evaluated against the full transaction, in extension order.
      Returned effects use the document before the transaction. *)

  val map_effect : state_effect -> mapping -> state_effect option
  (** Translate an effect from the mapping's input to its output coordinates.
      Returning [None] drops the effect. *)
end

(** Production history installed in [Codemirror_ml_state.Editor_state]. The
    generic engine remains available to existing algebra clients. *)
type t
type config

val configure :
  ?min_depth:int ->
  ?new_group_delay_ms:float ->
  ?join_to_event:(Codemirror_ml_state.Transaction.t -> bool -> bool) ->
  unit -> config
val combine_config : config list -> config
val default_config : config

val isolate_history : isolation Codemirror_ml_state.Annotation.key
val inverted_effects :
  (Codemirror_ml_state.Transaction.t -> Codemirror_ml_state.State_effect.t list,
   (Codemirror_ml_state.Transaction.t -> Codemirror_ml_state.State_effect.t list) list)
    Codemirror_ml_state.Facet.t
(** Inverters read the actual resolved transaction and its starting state.
    Effects are stored in starting-document coordinates and mapped on rebase. *)

val history_field : t Codemirror_ml_state.State_field.t
(** Pass this field to [Editor_state.to_json] and [Editor_state.from_json] to
    preserve both branches. Effects and grouping metadata are transient. *)
val history : ?config:config -> unit -> Codemirror_ml_state.Extension.t
(** Installs history storage and configuration. Hosts route native history
    input events to the state commands below. *)

val undo : Codemirror_ml_state.Editor_state.command
val redo : Codemirror_ml_state.Editor_state.command
val undo_selection : Codemirror_ml_state.Editor_state.command
val redo_selection : Codemirror_ml_state.Editor_state.command
val undo_depth : Codemirror_ml_state.Editor_state.t -> int
val redo_depth : Codemirror_ml_state.Editor_state.t -> int
val can_undo_selection : Codemirror_ml_state.Editor_state.t -> bool
val can_redo_selection : Codemirror_ml_state.Editor_state.t -> bool
val history_keymap : Command_descriptor.binding list

module Make (A : Algebra) : sig
  type t
  type config

  val configure :
    ?min_depth:int ->
    ?new_group_delay_ms:float ->
    ?join_to_event:(A.transaction -> bool -> bool) ->
    unit ->
    config

  val combine_config : config list -> config
  (** Explicit depths combine by maximum, delays by minimum and joining
      predicates by logical OR. Unspecified fields default to depth 100, delay
      500 ms and adjacency-based joining. *)

  val default_config : config
  val empty : t
  val record : config -> t -> A.transaction -> t

  val depth : direction -> t option -> int
  (** A missing history field has zero depth and no selection snapshots.
      Effect-only events count toward change depth. *)

  val has_selection : direction -> t option -> bool

  type edit = {
    changes : A.changes;
    selection : A.selection;
    effects : A.state_effect list;
  }

  type action = Selection of A.selection | Edit of edit
  type replay

  type request = private {
    action : action;
    user_event : string;
    filter : bool;
    scroll_into_view : bool;
    replay : replay;
  }

  val plan :
    direction ->
    mode ->
    read_only:bool ->
    selection:A.selection ->
    t option ->
    request option
  (** Plan a command against the current immutable editor state. Both modes can
      return an edit. Read-only suppresses [Changes_only] commands. *)

  val record_replay : config -> replay -> A.transaction -> t
  (** Consume the replay annotation in the state field update for the actual
      dispatched transaction, including the output of any selection filters. Use
      the replay only with the editor state that produced it. *)

  type saved_edit = {
    inverse_changes : A.changes;
    deferred_mapping : A.mapping option;
    start_selection : A.selection;
  }
  (** Values for a persistence codec. Both branches and their selection
      snapshots are in chronological order. Effects and grouping metadata are
      transient. A restored effect-only event retains its empty change set so
      its depth and replay behavior match upstream. *)

  type saved_event = {
    edit : saved_edit option;
    selections_after : A.selection list;
  }

  type snapshot = {
    done_events : saved_event list;
    undone_events : saved_event list;
  }

  type restore_error = Misplaced_selection_sentinel of direction

  val snapshot : t -> snapshot
  val restore : snapshot -> (t, restore_error) result
end
