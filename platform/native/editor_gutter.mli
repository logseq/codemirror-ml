(** Realize portable gutter columns as native retained gutter surfaces. *)
type column = {
  overlay : Codemirror_ml_view.Overlay.t;
  offset : float;
  width : float;
}

val columns : Codemirror_ml_view.Editor_view.t -> column list
val width_units : Codemirror_ml_state.Editor_state.t -> int
