(** GUI-independent retained EditorView host with a deterministic layout and
    a clipped, pixel-addressable reference scene. All external calls are made
    on the same domain as the editor. *)

type insets = {
  panel_top : float;
  panel_bottom : float;
  gutter_before : float;
  gutter_after : float;
}
(** In unscaled logical pixels. Before and after follow paragraph direction. *)

type 'a t

val create :
  bounds:Geometry.rect ->
  ?scale:Geometry.point ->
  ?insets:insets ->
  ?direction:Geometry.direction ->
  ?wrapping:bool ->
  ?shaper:Layout_shaper.t ->
  ?widget_size:('a -> Geometry.point) ->
  ?clock:Clock.t ->
  ?request_focus:(prevent_scroll:bool -> unit) ->
  ?keyboard_platform:Codemirror_ml_view.Keymap.platform ->
  ?clipboard:Input.clipboard ->
  ?widgets:('a, 'a Fake_host.node) Editor_render.widgets ->
  ?state:Codemirror_ml_state.Editor_state.t ->
  ?doc:Codemirror_ml_state.Text.t ->
  ?selection:Codemirror_ml_state.Editor_selection.t ->
  ?extensions:Codemirror_ml_state.Extension.t ->
  ?scroll_to:Codemirror_ml_state.State_effect.t ->
  unit ->
  'a t
(** Bounds are client pixels. Widgets report unscaled width and height.
    Without a [wrapping] override, the host follows the View's line-wrapping
    extension.
    The editor owns its content root; embedding code owns auxiliary nodes.
    Place auxiliary nodes in coordinates relative to their parent or slot.
    With [clock], the toolkit drives timers and frames. With [request_focus],
    the toolkit grants content focus and acknowledges it through [emit]. *)

val editor : 'a t -> Codemirror_ml_view.Editor_view.t
val host : 'a t -> ('a, 'a Fake_host.node) Host.t
val children : 'a t -> 'a Fake_host.node -> 'a Fake_host.node list
val node_id : 'a t -> 'a Fake_host.node -> int

val resize : 'a t -> bounds:Geometry.rect -> unit
val scroll_by : 'a t -> Geometry.point -> Geometry.point
(** Request and return applied movement in unscaled local pixels. *)

val selection_rects : 'a t -> Geometry.range -> Geometry.rect list
(** Client-space boxes for the mounted part of a selection in visual order. *)

val surrounding_text : 'a t -> Input.surrounding_text option

val emit :
  'a t ->
  ?route:Input.route ->
  ?target:'a Fake_host.node ->
  ?related_target:'a Fake_host.node ->
  ?default_prevented:bool ->
  Input.event ->
  Input.disposition

val run_frame : 'a t -> unit
val advance_to : 'a t -> float -> unit

type paint =
  | Glyph of Geometry.range
  | Selection
  | Caret
  | Surface of int

type draw = { rect : Geometry.rect; paint : paint }

val snapshot : 'a t -> draw list
(** Paint order from back to front. Glyph commands use deterministic cell
    boxes. Surface commands carry stable node IDs for placed auxiliary nodes
    and widgets. The document surface is clipped to its scrollport. *)

val pixel_at : draw list -> Geometry.point -> paint option
(** The last drawing command covering this point, with half-open edges. *)
