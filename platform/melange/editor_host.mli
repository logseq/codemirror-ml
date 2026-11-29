(** Bind typed browser DOM primitives to the shared editor lifecycle. *)

module View = Codemirror_ml_view

val tooltip_content : Dom.element -> View.Tooltip.Surface.content
val tooltip_parent : Dom.element -> View.Tooltip.Surface.payload

type event =
  | Plain of [ `Plain ] Input.event
  | Keyboard of [ `Keyboard ] Input.event
  | Mouse of [ `Mouse ] Input.event
  | Touch of [ `Touch ] Input.event
  | Text_input of [ `Text_input ] Input.event
  | Composition of [ `Composition ] Input.event
  | Clipboard of [ `Clipboard ] Input.event
  | Drag of [ `Drag ] Input.event

val event_key : string -> event View.View_event.key

val bind :
  root:Dom.root ->
  editor:Dom.element ->
  scroller:Dom.element ->
  content:Dom.element ->
  ?nonce:Js.String.t ->
  ?measure_blocks:(View.View_host.range -> View.Heightmap.measurement list) ->
  ?position:(assoc:int -> int -> Dom.point option) ->
  ?pos_from_dom:(Dom.point -> int option) ->
  ?hit_test:(precise:bool -> View.View_host.point -> View.View_host.hit option) ->
  ?caret_rect:(assoc:int -> int -> View.View_host.rect option) ->
  ?grapheme_rect:(int -> View.View_host.rect option) ->
  ?line_direction:(int -> View.View_host.direction option) ->
  ?line_at:(int -> Dom.element option) ->
  ?hover_widget_at:(Dom.node -> int option) ->
  ?covered:(unit -> Dom.node View.Scroll_layout.covered list) ->
  ?vertical_scroller:Dom.element ->
  ?scroll_into_view:
    (View.Scroll_target.t -> [ `Unavailable | `Unchanged | `Scrolled ]) ->
  ?destroy:(unit -> unit) ->
  render:(View.View_host.render -> bool) ->
  unit ->
  View.View_host.t * (View.Editor_view.t -> unit)
(** Pass the first result to [Editor_view.create], then call the second with the
    created view to enable browser event delivery. *)

type retained = {
  host : View.View_host.t;
  attach : View.Editor_view.t -> unit;
  dom_at_pos : pos:int -> side:int -> Dom.point option;
  pos_from_dom : Dom.point -> int option;
}

val bind_retained :
  root:Dom.root ->
  editor:Dom.element ->
  scroller:Dom.element ->
  content:Dom.element ->
  ?widgets:Editor_render.widget_host ->
  ?covered:(unit -> Dom.node View.Scroll_layout.covered list) ->
  ?vertical_scroller:Dom.element ->
  ?nonce:Js.String.t ->
  ?edit_context:Editor_edit_context.enable ->
  unit ->
  retained
(** Attach the retained renderer, base styles, layers, gutter extensions,
    geometry, and input observation to an existing editor tree. Pass [host] to
    [Editor_view.create] and then call [attach] with the view. *)
