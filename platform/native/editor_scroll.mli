(** Bind shared scrolling policy to the native host's scroll targets. *)

type result = [ `Unavailable | `Unchanged | `Scrolled ]

val apply :
  ?covered:(unit -> 'node Codemirror_ml_view__Scroll_layout.covered list) ->
  ('custom, 'node) Host.t ->
  coords_at:(Geometry.affinity -> int -> Geometry.rect option) ->
  line_top:(int -> float option) ->
  Codemirror_ml_view__Scroll_target.t ->
  result
(** Positions are UTF-16 offsets. [coords_at] returns client-space edges.
    [line_top] is in the editor scroller's document coordinates and has the same
    scale as its scroll offset. A snapshot affects only the editor's own
    scroller, which must be the first target and have an element. *)
