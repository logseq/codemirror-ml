(** Scroll effects over UTF-16 selection ranges. *)

type strategy = Nearest | Start | End | Center

type t = {
  range : Codemirror_ml_state.Selection_range.t;
  y : strategy;
  x : strategy;
  y_margin : float;
  x_margin : float;
  is_snapshot : bool;
}

val make :
  ?y:strategy ->
  ?x:strategy ->
  ?y_margin:float ->
  ?x_margin:float ->
  Codemirror_ml_state.Selection_range.t ->
  t

val map : t -> Codemirror_ml_state.Change_desc.t -> t
val clip : t -> Codemirror_ml_state.Editor_state.t -> t

val of_selection :
  ?y_margin:float ->
  ?x_margin:float ->
  Codemirror_ml_state.Selection_range.t ->
  t
(** The flag on a transaction reveals just the head of a nonempty range. *)

val effect_key : t Codemirror_ml_state.State_effect.key

val scroll_into_view :
  ?y:strategy ->
  ?x:strategy ->
  ?y_margin:float ->
  ?x_margin:float ->
  Codemirror_ml_state.Selection_range.t ->
  Codemirror_ml_state.State_effect.t

val snapshot :
  anchor:int ->
  line_top:float ->
  scroll_top:float ->
  scroll_left:float ->
  Codemirror_ml_state.State_effect.t
(** Store the editor's exact offsets relative to a reference line. When this
    effect is applied, [y_margin] is subtracted from the current reference line
    top and [x_margin] is used as the horizontal offset. *)
