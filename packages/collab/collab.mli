(** Client state and authority-side rebasing for collaborative editing. *)

type ('changes, 'state_effect) update = {
  changes : 'changes;
  effects : 'state_effect list option;
  client_id : string;
}

type 'desc accepted_update = { desc : 'desc; client_id : string }

module type Operations = sig
  type change_set
  type change_desc
  type state_effect
  type error

  val describe : change_set -> change_desc

  val compose_desc : change_desc -> change_desc -> (change_desc, error) result
  (** Compose consecutive change descriptions in application order. *)

  val map_desc :
    before:bool ->
    change_desc ->
    over:change_desc ->
    (change_desc, error) result
  (** Map a description over another description of a change to the same input.
      With [before = true], ties are resolved in favor of the mapped change. *)

  val map_changes : change_set -> over:change_desc -> (change_set, error) result
  (** Map a change set over a description of a change to the same input,
      preserving inserted text. Ties are resolved in favor of [over]. *)

  val map_effect : state_effect -> over:change_desc -> state_effect option
  (** Map one effect from the change set's output coordinates. An effect may be
      dropped by returning [None]. *)
end

module Make (Ops : Operations) : sig
  val rebase_updates :
    (Ops.change_set, Ops.state_effect) update list ->
    over:Ops.change_desc accepted_update list ->
    ((Ops.change_set, Ops.state_effect) update list, Ops.error) result
  (** [rebase_updates submitted ~over] rebases the submitted updates over the
      exact authority suffix accepted since the submission's base version. Both
      lists are in application order. Client IDs must identify stable, distinct
      clients, and each client's updates must arrive in creation order.

      Matching the next submitted client ID consumes that submission as an
      acknowledgement. Surviving updates preserve order and IDs. Effects are
      mapped in the resulting coordinates, preserving their order and absent vs.
      present status. Errors from the change algebra are propagated. *)
end

type wire_update =
  (Codemirror_ml_state.Change_set.t, Codemirror_ml_state.State_effect.t) update

type authority_update = Codemirror_ml_state.Change_desc.t accepted_update

val rebase_updates :
  wire_update list ->
  over:authority_update list ->
  (wire_update list, string) result
(** The authority helper using the production State change and effect algebra.
    Change algebra failures are returned as error messages. *)

type local_update = private {
  origin : Codemirror_ml_state.Transaction.t;
  update : wire_update;
}
(** A pending update may be remapped while [origin] continues to identify the
    exact transaction that first produced it. *)

val collab :
  ?start_version:int ->
  ?client_id:string ->
  ?shared_effects:
    (Codemirror_ml_state.Transaction.t ->
    Codemirror_ml_state.State_effect.t list) ->
  unit ->
  Codemirror_ml_state.Extension.t
(** Install collaboration with starting version zero by default. A missing
    client ID is generated once per extension instance. [shared_effects] selects
    effects to send and defaults to the empty list. *)

val receive_updates :
  Codemirror_ml_state.Editor_state.t ->
  wire_update list ->
  Codemirror_ml_state.Transaction.t
(** Translate the authority suffix after the confirmed version into a single
    transaction. The transaction acknowledges the local prefix, remaps pending
    updates, and applies foreign edits and effects. *)

val sendable_updates : Codemirror_ml_state.Editor_state.t -> local_update list
(** Return the local pending updates in creation order. *)

val get_synced_version : Codemirror_ml_state.Editor_state.t -> int
val get_client_id : Codemirror_ml_state.Editor_state.t -> string
