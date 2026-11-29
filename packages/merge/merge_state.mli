(** State and navigation shared by the unified and side-by-side merge views. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view

type side = A | B

type config = {
  side : side;
  sibling : (unit -> View.Editor_view.t) option;
  highlight_changes : bool;
  mark_gutter : bool;
  override_chunk :
    (State.Editor_state.t ->
    Chunk.t ->
    (View.Decoration.range list * unit View.Gutter.marker State.Range.t list)
    option)
    option;
}

val config : (config, config option) State.Facet.t
val set_chunks : Chunk.t list State.State_effect.key

val compute_chunks :
  ( Chunk.t list -> State.Transaction.t -> Chunk.t list,
    (Chunk.t list -> State.Transaction.t -> Chunk.t list) list )
  State.Facet.t

val chunks : Chunk.t list option State.State_field.t
val default_diff_config : Diff.config
val bounds : side -> Chunk.t -> int * int

val get_chunks : State.Editor_state.t -> (Chunk.t list * side option) option
(** The current comparison and its logical side, when initialized. *)

val merge_view_siblings :
  View.Editor_view.t -> (View.Editor_view.t * View.Editor_view.t) option
(** The split editors in logical A, B order. *)

val go_to_next_chunk :
  State.Editor_state.t -> dispatch:(State.Transaction.t -> unit) -> bool

val go_to_previous_chunk :
  State.Editor_state.t -> dispatch:(State.Transaction.t -> unit) -> bool
