(** Bind the shared scrolling policy to the editor's document and DOM scrollers.
*)

type result = [ `Unavailable | `Unchanged | `Scrolled ]

val apply :
  ?covered:(unit -> Dom.node Codemirror_ml_view.Scroll_layout.covered list) ->
  ?direction:(unit -> Codemirror_ml_view.Scroll_layout.direction) ->
  ?line_at:(int -> Dom.element option) ->
  scroller:Dom.element ->
  coords_at:
    (Codemirror_ml_view.Scroll_layout.side -> int -> Geometry.rect option) ->
  line_top:(int -> float option) ->
  Codemirror_ml_view.Scroll_target.t ->
  result
(** Positions are UTF-16 offsets. [coords_at] returns client-space edges.
    [line_top] is in the editor scroller's document coordinates and has the same
    scale as its scroll offset. When omitted, the direction is read from the
    scroller's computed style. [line_at] supplies the live rendered line for the
    mobile visual viewport fallback. *)
