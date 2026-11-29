(** Bind a native surface, geometry, clock and input to the shared lifecycle. *)

module View = Codemirror_ml_view

val event_key : string -> Input.event View.View_event.key
(** The key for the named native event. The payload retains the original
    transport variant. *)

val bind :
  ?editor_node:'node ->
  ?keyboard_platform:View.Keymap.platform ->
  ?compare_text:(int array -> int array -> int) ->
  ?measure_blocks:(View.View_host.range -> View.Heightmap.measurement list) ->
  ?scroll_into_view:
    (View.Scroll_target.t -> [ `Unavailable | `Unchanged | `Scrolled ]) ->
  ?destroy:(unit -> unit) ->
  ('custom, 'node) Host.t ->
  render:(View.View_host.render -> bool) ->
  View.View_host.t * (View.Editor_view.t -> unit)
(** Pass the first result to [Editor_view.create], then call the second result
    once with the created view to register its native input listener. *)

val bind_retained :
  ?editor_node:'node ->
  ?widgets:('custom, 'node) Editor_render.widgets ->
  ?native_text_input:bool ->
  ?after_render:
    (View.View_host.render -> 'node Editor_render.Mounted.t list -> unit) ->
  ?keyboard_platform:View.Keymap.platform ->
  ?compare_text:(int array -> int array -> int) ->
  ('custom, 'node) Host.t ->
  View.View_host.t * (View.Editor_view.t -> unit)
(** Bind the host's content root to the retained document renderer.
    [native_text_input] enables revisioned surrounding text and default
    processing of native selection and text proposals after event handlers.
    [after_render] runs after retained nodes and gap placements are committed. *)
