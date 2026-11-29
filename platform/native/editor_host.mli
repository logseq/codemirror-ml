(** Bind a native surface, geometry, clock and input to the shared lifecycle. *)

module View = Codemirror_ml_view

type ('custom, 'node) tooltip_keys

val tooltip_keys : unit -> ('custom, 'node) tooltip_keys

val tooltip_content :
  ('custom, 'node) tooltip_keys -> 'custom -> View.Tooltip.Surface.content

val tooltip_parent :
  ('custom, 'node) tooltip_keys -> 'node -> View.Tooltip.Surface.payload
(** Pass the same keys when binding the corresponding host. *)

val event_key : string -> Input.event View.View_event.key
(** The key for the named native event. The payload retains the original
    transport variant. *)

val bind :
  ?editor_node:'node ->
  ?tooltip_keys:('custom, 'node) tooltip_keys ->
  ?measure_blocks:(View.View_host.range -> View.Heightmap.measurement list) ->
  ?covered:(unit -> 'node View.Scroll_layout.covered list) ->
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
  ?tooltip_keys:('custom, 'node) tooltip_keys ->
  ?widgets:('custom, 'node) Editor_render.widgets ->
  ?covered:(unit -> 'node View.Scroll_layout.covered list) ->
  ('custom, 'node) Host.t ->
  View.View_host.t * (View.Editor_view.t -> unit)
(** Bind the host's content root to the retained document renderer. *)
