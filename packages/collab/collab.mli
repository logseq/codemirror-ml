(** Authority-side rebasing for an ordered collaborative editing log. *)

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
