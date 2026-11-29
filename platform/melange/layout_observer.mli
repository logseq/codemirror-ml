(** Observe browser attachment, visibility, and changes to editor geometry. *)

val observe :
  window:Dom.window ->
  scroller:Dom.element ->
  content:Dom.element ->
  (unit -> unit) ->
  unit ->
  unit
(** Schedule work when either observed box changes or the editor intersects the
    viewport. The return value disconnects all subscriptions. *)
