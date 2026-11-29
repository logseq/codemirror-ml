(** Decorations, change gutter markers, and unchanged-region folding. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view

val decorate_chunks : State.Extension.t

val gutter :
  View.Editor_view.t -> unit View.Gutter.marker State.Range_set.t option
(** Markers for visible changed lines. [None] means the change gutter is off. *)

type collapse_config = { margin : int; min_size : int }

val collapse_config : ?margin:int -> ?min_size:int -> unit -> collapse_config
val collapse_unchanged : collapse_config -> State.Extension.t

val uncollapse_unchanged : int State.State_effect.key
(** Expand the unchanged region whose start is the supplied document position.
*)
