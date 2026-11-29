(** Observe browser attachment, visibility, and changes to editor geometry. *)

val observe :
  window:Dom.window ->
  scroller:Dom.element ->
  content:Dom.element ->
  (unit -> unit) ->
  unit ->
  unit
(** Schedule work on attachment, resizing, intersection changes, and scrolls
    outside the editor scroller. The return value disconnects all subscriptions.
*)
