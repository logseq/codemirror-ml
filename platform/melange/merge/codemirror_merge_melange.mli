(** Retained browser mounts for the portable Merge package. *)

module Dom = Codemirror_ml_melange.Dom
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Merge = Codemirror_merge

type editor

val mount_editor :
  ?parent:Dom.node ->
  ?root:Dom.root ->
  ?nonce:Js.String.t ->
  ?state:State.Editor_state.t ->
  ?doc:State.Change_set.insert ->
  ?selection:State.Editor_selection.t ->
  ?extensions:State.Extension.t ->
  unit ->
  editor
(** Create an EditorView with retained merge widgets and gutter support. Enable
    the unified presentation with [Merge.Unified.unified_merge_view]. Passing
    [state] takes precedence over [doc], [selection] and [extensions], as in
    [Editor_view.create]. [parent] may be an element or a document fragment. *)

val editor_view : editor -> View.Editor_view.t
val editor_dom : editor -> Dom.element
val destroy_editor : editor -> (unit, View.Editor_view.update_error) result

type split

val mount_split :
  ?parent:Dom.node ->
  ?root:Dom.root ->
  ?nonce:Js.String.t ->
  ?config:Merge.Merge_view.config ->
  a:Merge.Merge_view.editor_config ->
  b:Merge.Merge_view.editor_config ->
  unit ->
  split
(** Mount two retained editor panes into a shared scroll container. Custom
    revert-control node actions receive the logical A view and the current chunk
    start. They can cancel mouse-down to handle activation themselves. *)

val merge_view : split -> Merge.Merge_view.t
val split_dom : split -> Dom.element
val destroy_split : split -> unit
