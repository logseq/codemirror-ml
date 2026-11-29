(** Browser layers attached to a retained EditorView. *)

module View = Codemirror_ml_view

type 'marker marker_ops = {
  equal : 'marker -> 'marker -> bool;
  draw : Dom.document -> 'marker -> Dom.element;
  update : old:'marker -> next:'marker -> Dom.element -> bool;
}
(** [draw] returns a new, detached element. [update] mutates and retains the
    supplied element when it returns [true]. Both callbacks run in the write
    phase. *)

val rectangle : View.Layer.rectangle marker_ops
(** A marker drawn as a positioned [div], retained while its class matches. *)

val extension :
  placement:View.Layer.placement ->
  ?class_name:string ->
  ?update_on_document_render:bool ->
  ?mount:(Dom.element -> View.Editor_view.t -> unit) ->
  ?update:(View.Editor_view.update -> Dom.element -> bool) ->
  ?destroy:(Dom.element -> View.Editor_view.t -> unit) ->
  marker_ops:'marker marker_ops ->
  markers:(View.Editor_view.t -> 'marker list) ->
  unit ->
  Codemirror_ml_state.Extension.t
(** [markers] runs in the layout read phase. Use client pixels relative to the
    scroller's unscrolled origin. The [update] callback requests measurement by
    returning [true]. Geometry changes and, by default, document renders also
    request measurement. *)

val styles : unit -> Style_mod.t
(** Base layer, cursor, and custom selection rules for the retained host. *)

val attach :
  editor:Dom.element ->
  scroller:Dom.element ->
  content:Dom.element ->
  View.Editor_view.t ->
  unit
(** Attach both generic layers and [View.Draw_selection] to the view lifecycle.
    [Editor_host.bind_retained] installs this automatically. *)
