module Tip = Codemirror_ml_view.View_host.Tooltip_surface
(** Browser realization of the shared tooltip surface. *)

val content : Dom.element -> Tip.content
val parent : Dom.element -> Tip.payload

val make :
  root:Dom.root ->
  editor:Dom.element ->
  scroller:Dom.element ->
  covered:(unit -> Dom.node Codemirror_ml_view.Scroll_layout.covered list) ->
  Tip.t * (Dom.node -> Tip.node)
