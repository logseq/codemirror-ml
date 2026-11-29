(** Merge viewport decorations, split spacing, and unchanged-range folding. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view

type collapse_config = { margin : int; min_size : int }

val decorate_chunks : State.Extension.t
(** Install the view plugin that provides visible change decorations. *)

val gutter_markers : View.Editor_view.t -> Merge.markers
val changed_text : View.Decoration.t
val spacers : State.Extension.t
val adjust_spacers : View.Decoration.set State.State_effect.key

val update_spacers :
  View.Editor_view.t -> View.Editor_view.t -> Chunk.t list -> unit
(** Align the measured views in A/B order. Call after measuring both views. *)

val collapse_unchanged : collapse_config -> State.Extension.t

val uncollapse_unchanged : int State.State_effect.key
(** Expand the range starting at the effect position in this editor. *)

val expand_unchanged : View.Editor_view.t -> int -> unit
(** Expand from a widget position in this editor and its split sibling. *)

val collapsed_lines : View.Decoration.Widget.t -> int option
val spacer_height : View.Decoration.Widget.t -> float option

val merge_view_siblings :
  View.Editor_view.t -> (View.Editor_view.t * View.Editor_view.t) option
(** Return the two split editors in A/B order. *)
