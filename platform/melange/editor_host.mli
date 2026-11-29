(** Bind typed browser DOM primitives to the shared editor lifecycle. *)

module View = Codemirror_ml_view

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
  ?measure_blocks:(View.View_host.range -> View.Heightmap.measurement list) ->
  ?position:(assoc:int -> int -> Dom.point option) ->
  ?hit_test:(precise:bool -> View.View_host.point -> View.View_host.hit option) ->
  ?scroll_into_view:(View.Scroll_target.t -> [ `Unavailable | `Unchanged | `Scrolled ]) ->
  ?destroy:(unit -> unit) ->
  render:(View.View_host.render -> bool) ->
  unit ->
  View.View_host.t * (View.Editor_view.t -> unit)
(** Pass the first result to [Editor_view.create], then call the second
    with the created view to enable browser event delivery. *)
