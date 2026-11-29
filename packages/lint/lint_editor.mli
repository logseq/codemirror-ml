module State = Codemirror_ml_state
(** Editor integration for CodeMirror lint 6.9.8. All positions use UTF-16. *)

module View = Codemirror_ml_view

type diagnostic = (View.Editor_view.t, View.Overlay.node) Lint_core.diagnostic
type resolved = (View.Editor_view.t, View.Overlay.node) Lint_core.resolved
type filter = diagnostic list -> State.Editor_state.t -> diagnostic list

type source =
  View.Editor_view.t -> ((diagnostic list, exn) result -> unit) -> unit -> unit
(** A source may settle synchronously or asynchronously, once. Its return value
    cancels pending work. Results are delivered on the host editor domain.
    Superseded runs and destroyed views cancel sources and discard late results.
*)

val synchronous : (View.Editor_view.t -> diagnostic list) -> source

type config

val config :
  ?delay:float ->
  ?marker_filter:filter ->
  ?tooltip_filter:filter ->
  ?needs_refresh:(View.Editor_view.update -> bool) ->
  ?hide_on:(State.Transaction.t -> int -> int -> bool option) ->
  ?auto_panel:bool ->
  unit ->
  config
(** Multiple configurations combine delay by maximum, filters in registration
    order, and refresh/auto-panel predicates by disjunction. Default delay
    750ms. *)

type lint_state

val lint_state : lint_state State.State_field.t

val diagnostics :
  lint_state -> (View.Editor_view.t, View.Overlay.node) Lint_core.t

val selected : lint_state -> resolved option
val panel_open : lint_state -> bool
val decorations : lint_state -> View.Decoration.set
val extension : State.Extension.t
val set_diagnostics_effect : diagnostic list State.State_effect.key
val toggle_panel : bool State.State_effect.key
val move_panel_selection : resolved option State.State_effect.key

val set_diagnostics :
  State.Editor_state.t -> diagnostic list -> State.Transaction.spec

val diagnostic_count : State.Editor_state.t -> int

val for_each_diagnostic :
  State.Editor_state.t -> (diagnostic -> int -> int -> unit) -> unit

val apply_action : View.Editor_view.t -> Lint_core.id -> index:int -> bool
val linter : ?config:config -> source option -> State.Extension.t
val force_linting : View.Editor_view.t -> unit
val open_lint_panel : View.Editor_view.t -> bool
val close_lint_panel : View.Editor_view.t -> bool
val next_diagnostic : View.Editor_view.t -> bool
val previous_diagnostic : View.Editor_view.t -> bool
val panel_keydown : View.Editor_view.t -> View.Keymap.event -> bool
val move_panel_item : View.Editor_view.t -> int -> bool

type key_binding = {
  key : string;
  run : View.Editor_view.t -> bool;
  prevent_default : bool;
}

val lint_keymap : key_binding list
val lint_editor_keymap : View.Editor_view.key_binding list
val keymap : key_binding list -> State.Extension.t
(** Install lint view commands in the editor's keyboard event path. *)

type tooltip = { span : Lint_core.range; diagnostics : diagnostic list }

val tooltip_at : View.Editor_view.t -> pos:int -> side:int -> tooltip option
val show_hover : View.Editor_view.t -> pos:int -> side:int -> bool
val hide_hover : View.Editor_view.t -> unit

type gutter_config

val gutter_config :
  ?hover_time:float ->
  ?marker_filter:filter ->
  ?tooltip_filter:filter ->
  unit ->
  gutter_config

val lint_gutter : ?config:gutter_config -> unit -> State.Extension.t

type gutter_marker = {
  pos : int;
  severity : Lint_core.severity;
  diagnostics : diagnostic list;
}

val gutter_markers : State.Editor_state.t -> gutter_marker list

module Diagnostic_widget : sig
  val content : View.Decoration.Widget.t -> Lint_core.severity option
end
