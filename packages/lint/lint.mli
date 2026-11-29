(** Portable lint core and production EditorState/EditorView integration. *)
include module type of struct
  include Lint_core
end

module Editor = Lint_editor

val set_diagnostics :
  Codemirror_ml_state.Editor_state.t ->
  Editor.diagnostic list ->
  Codemirror_ml_state.Transaction.spec

val set_diagnostics_effect :
  Editor.diagnostic list Codemirror_ml_state.State_effect.key

val state_diagnostic_count : Codemirror_ml_state.Editor_state.t -> int

val for_each_diagnostic :
  Codemirror_ml_state.Editor_state.t ->
  (Editor.diagnostic -> int -> int -> unit) ->
  unit

val linter :
  ?config:Editor.config ->
  Editor.source option ->
  Codemirror_ml_state.Extension.t

val force_linting : Codemirror_ml_view.Editor_view.t -> unit
val open_lint_panel : Codemirror_ml_view.Editor_view.t -> bool
val close_lint_panel : Codemirror_ml_view.Editor_view.t -> bool
val next_diagnostic : Codemirror_ml_view.Editor_view.t -> bool
val previous_diagnostic : Codemirror_ml_view.Editor_view.t -> bool

val lint_gutter :
  ?config:Editor.gutter_config -> unit -> Codemirror_ml_state.Extension.t

val lint_keymap : Editor.key_binding list
val keymap : Editor.key_binding list -> Codemirror_ml_state.Extension.t
