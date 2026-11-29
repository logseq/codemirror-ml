val extension :
  apply_option:(Codemirror_ml_view.Editor_view.t -> index:int -> bool) ->
  Codemirror_ml_state.Extension.t
(** Retained completion list and selected-option information. *)

val page_step : Codemirror_ml_view.Editor_view.t -> State.dialog -> int
