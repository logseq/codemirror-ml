(** A host-independent, side-by-side diff of two editable documents. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view

type t
type orientation = A_b | B_a
type revert_direction = A_to_b | B_to_a
type revert_button = { chunk : int; top : float }

type layout = {
  orientation : orientation;
  revert : revert_direction option;
  buttons : revert_button list;
}

type editor_config = {
  doc : State.Change_set.insert option;
  selection : State.Editor_selection.t option;
  extensions : State.Extension.t;
}

val create :
  ?orientation:orientation ->
  ?revert:revert_direction ->
  ?highlight_changes:bool ->
  ?gutter:bool ->
  ?collapse:Deco.collapse_config ->
  ?diff_config:Diff.config ->
  ?host_a:View.View_host.t ->
  ?host_b:View.View_host.t ->
  ?scroll_offset_top:(Merge.side -> float) ->
  ?request_frame:((unit -> unit) -> unit -> unit) ->
  ?on_layout:(layout -> unit) ->
  a:editor_config ->
  b:editor_config ->
  unit ->
  t
(** Orientation defaults to [A_b]. Character highlighting and the change gutter
    are enabled by default. The default diff config limits detailed scans.
    [on_layout] receives the initial layout and subsequent changes, with button
    tops relative to A's document. [request_frame] schedules an asynchronous
    callback and returns its cancellation function. It defaults to the first
    supplied editor host's scheduler, preferring A. The scroll offset is the top
    of each editor's scroll container relative to its offset parent. *)

val a : t -> View.Editor_view.t
val b : t -> View.Editor_view.t
val chunks : t -> Chunk.t list
val layout : t -> layout

val measure : t -> unit
(** Align the panes using their current view geometry and update visible revert
    buttons. Call explicitly for a detached view. *)

val reconfigure :
  t ->
  ?orientation:orientation ->
  ?revert:revert_direction option ->
  ?highlight_changes:bool ->
  ?gutter:bool ->
  ?collapse:Deco.collapse_config option ->
  ?diff_config:Diff.config option ->
  unit ->
  (unit, View.Editor_view.update_error) result
(** Omitted arguments preserve their current values. [None] disables [revert] or
    [collapse] and restores the raw diff defaults for [diff_config]. Diff
    configuration changes take effect on later edits. *)

val revert_chunk : t -> int -> bool
(** Apply the chunk at the given zero-based index in the configured direction.
    Returns [false] when the action does not dispatch. *)

val destroy : t -> unit
(** Destroy both editor views and cancel the controller's pending measurement.
*)
