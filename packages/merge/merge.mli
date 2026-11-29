(** Shared state and commands for the split and unified Merge extensions. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view

type side = A | B
type markers = unit View.Gutter.marker State.Range_set.t

type chunk_decoration = {
  decorations : View.Decoration.range list;
  gutter : unit View.Gutter.marker State.Range.t list;
}

type config = {
  side : side;
  sibling : (unit -> View.Editor_view.t option) option;
  highlight_changes : bool;
  mark_gutter : bool;
  override_chunk :
    (State.Editor_state.t -> Chunk.t -> chunk_decoration option) option;
}

val config : (config, config option) State.Facet.t
val chunks_field : Chunk.t list State.State_field.t
val set_chunks : Chunk.t list State.State_effect.key

val compute_chunks :
  ( Chunk.t list -> State.Transaction.t -> Chunk.t list,
    (Chunk.t list -> State.Transaction.t -> Chunk.t list) list )
  State.Facet.t

val get_chunks : State.Editor_state.t -> (Chunk.t list * side option) option
(** The ordered snapshot and its side, when this state belongs to a merge. A
    unified editor is the B side. *)

val go_to_next_chunk : State.Editor_state.command
val go_to_previous_chunk : State.Editor_state.command
val default_diff_config : Diff.config

val bounds : side -> Chunk.t -> int * int
(** Raw line bounds. The end may be one code unit beyond the document. *)

val end_pos : side -> Chunk.t -> int
val changed_chunk_at : side -> Chunk.t list -> int -> Chunk.t option

val copy_change :
  source:State.Editor_state.t ->
  source_side:side ->
  destination:State.Text.t ->
  Chunk.t ->
  State.Change_set.spec
(** A split revert copies the selected side including a line separator when the
    source is nonempty and the destination has a following line. *)
