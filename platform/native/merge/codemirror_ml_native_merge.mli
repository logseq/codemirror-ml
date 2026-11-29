(** Retained native surfaces for unified and split merge editors. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Native = Codemirror_ml_native
module Merge = Codemirror_merge

type node =
  | Text of State.Utf16.t
  | Element of {
      tag : string;
      attributes : (string * string) list;
      children : node list;
      on_mouse_down : (unit -> bool) option;
      on_click : (unit -> bool) option;
    }
  | Reveal of { placeholder : node; content : unit -> node list }
      (** The toolkit renders this tree as native custom surface content. Event
          handlers return true when handled. Honor that result when routing
          events to the editor. Activate a reveal by replacing its placeholder
          with the result of calling [content]. *)

type ('custom, 'handle) pane

val pane :
  ?editor_node:'handle ->
  ?widgets:('custom, 'handle) Native.Editor_render.widgets ->
  render_widget:(block:bool -> node -> 'custom) ->
  ('custom, 'handle) Native.Host.t ->
  ('custom, 'handle) pane
(** Render the portable widget when the containing retained tile mounts. Deliver
    its callbacks after mounting. [widgets] handles any non-Merge widgets in the
    same editor. Native node resources belong to the supplied surface and are
    released using the ordinary surface lifecycle. *)

val mount_unified :
  ('custom, 'handle) pane -> state:State.Editor_state.t -> View.Editor_view.t
(** Mount the supplied state, normally configured with a unified Merge
    extension. Destroy the returned editor to release the native binding. *)

type split_host = {
  request_frame : (unit -> unit) -> unit -> unit;
  geometry : Merge.Merge_state.side -> Merge.Merge_view.geometry option;
  set_orientation : Merge.Merge_view.orientation -> unit;
  render_controls : Merge.Merge_view.control list option -> unit;
  destroy : unit -> unit;
}
(** Own the split layout and shared scrolling. [geometry] supplies the client
    top of the first document line, including top padding, and the scroller's
    layout offset. [request_frame] schedules asynchronously and returns a
    cancellation. [render_controls] places each control relative to A's document
    top and uses its [activate] callback to revert a chunk. [None] removes the
    controls lane. *)

val mount_split :
  ?config:Merge.Merge_view.config ->
  host:split_host ->
  a:('custom_a, 'handle_a) pane * Merge.Merge_view.editor_config ->
  b:('custom_b, 'handle_b) pane * Merge.Merge_view.editor_config ->
  unit ->
  Merge.Merge_view.t
(** Mount both logical editors using their own hosts. Destroy the returned merge
    view to release the editor bindings and then the outer layout. *)
