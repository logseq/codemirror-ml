(** Two EditorViews showing and aligning differences between their documents. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view

type orientation = A_b | B_a
type revert_direction = A_to_b | B_to_a

type geometry = { document_top : float; scroller_offset_top : float }
(** The client top of the first document line and the scroller's layout offset.
    The document top includes the editor's top padding. *)

type control = {
  index : int;
  top : float;
  points_left : bool;
  label : string;
  content : Merge_widget.node option;
  activate : unit -> bool;
}
(** [top] is relative to A's document top. [activate] resolves the chunk at
    [index] in the current view and returns whether the event was handled. *)

type host = {
  a : View.View_host.t;
  b : View.View_host.t;
  request_frame : (unit -> unit) -> unit -> unit;
  geometry : Merge_state.side -> geometry option;
  set_orientation : orientation -> unit;
  render_controls : control list option -> unit;
  destroy : unit -> unit;
}
(** [request_frame] schedules asynchronously and returns a cancellation.
    [render_controls None] hides the controls. [Some []] empties or initializes
    the control column. Otherwise control nodes can be retained by index. *)

type editor_config = {
  doc : State.Change_set.insert option;
  selection : State.Editor_selection.t option;
  extensions : State.Extension.t;
}

val editor_config :
  ?doc:State.Change_set.insert ->
  ?selection:State.Editor_selection.t ->
  ?extensions:State.Extension.t ->
  unit ->
  editor_config

type config

val config :
  ?orientation:orientation ->
  ?revert_controls:revert_direction ->
  ?render_revert_control:(unit -> Merge_widget.node) ->
  ?highlight_changes:bool ->
  ?gutter:bool ->
  ?collapse_unchanged:Merge_deco.collapse_config ->
  ?diff_config:Diff.config ->
  unit ->
  config

type t

val create :
  ?config:config ->
  ?host:host ->
  a:editor_config ->
  b:editor_config ->
  unit ->
  t
(** Without a host, create a detached pair with working State and commands. *)

val a : t -> View.Editor_view.t
val b : t -> View.Editor_view.t
val chunks : t -> Chunk.t list

val siblings :
  View.Editor_view.t -> (View.Editor_view.t * View.Editor_view.t) option

val reconfigure :
  ?orientation:orientation ->
  ?revert_controls:revert_direction option ->
  ?render_revert_control:(unit -> Merge_widget.node) option ->
  ?highlight_changes:bool ->
  ?gutter:bool ->
  ?collapse_unchanged:Merge_deco.collapse_config option ->
  ?diff_config:Diff.config option ->
  t ->
  unit
(** Omitted arguments retain their values. [None] clears a supplied option.
    Changing the diff settings only affects subsequent document changes. *)

val revert_chunk : t -> int -> bool
(** Apply the configured revert direction to the current chunk by index. *)

val destroy : t -> unit
