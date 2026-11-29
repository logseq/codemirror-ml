(** Browser realization of the split and unified merge extensions. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Merge = Codemirror_merge
module Dom = Codemirror_ml_melange.Dom
module Input = Codemirror_ml_melange.Input
module Editor_render = Codemirror_ml_melange.Editor_render
module Editor_host = Codemirror_ml_melange.Editor_host

type render_action =
  Merge.Unified.action -> ([ `Mouse ] Input.event -> unit) -> Dom.element

val bind_unified :
  root:Dom.root ->
  editor:Dom.element ->
  scroller:Dom.element ->
  content:Dom.element ->
  ?widgets:Editor_render.widget_host ->
  ?render_action:render_action ->
  ?nonce:Js.String.t ->
  unit ->
  Editor_host.retained
(** Bind a browser host to an EditorView with [Merge.Unified] installed. Call
    the returned [attach] function after creating the editor. [render_action]
    may provide custom controls and should wire the supplied mousedown action.
    It takes precedence over the extension's portable custom controls.
    Existing caller-defined widget families can use [widgets]. *)

type split

val create_split :
  root:Dom.root ->
  ?parent:Dom.node ->
  ?orientation:Merge.Mergeview.orientation ->
  ?revert:Merge.Mergeview.revert_direction ->
  ?highlight_changes:bool ->
  ?gutter:bool ->
  ?collapse:Merge.Deco.collapse_config ->
  ?diff_config:Merge.Diff.config ->
  ?render_revert_control:(unit -> Dom.element) ->
  ?widgets_a:Editor_render.widget_host ->
  ?widgets_b:Editor_render.widget_host ->
  ?nonce:Js.String.t ->
  a:Merge.Mergeview.editor_config ->
  b:Merge.Mergeview.editor_config ->
  unit ->
  split
(** Mount two editors in a shared vertical scroller. The returned element can
    be styled to constrain its height. *)

val controller : split -> Merge.Mergeview.t
val element : split -> Dom.element
val set_revert_renderer : split -> (unit -> Dom.element) option -> unit
val destroy : split -> unit
