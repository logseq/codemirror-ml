(** Client-space snapshot for browser layer marker measurement. *)

val origin :
  scroller:Dom.element ->
  Codemirror_ml_view.Editor_view.t ->
  Codemirror_ml_view.Layer.origin

val read :
  editor:Dom.element ->
  scroller:Dom.element ->
  content:Dom.element ->
  Codemirror_ml_view.Editor_view.t ->
  Codemirror_ml_view.Layer.geometry
(** Call during an EditorView measurement read. Browser rectangles and scroll
    offsets use the scroller's owner window and content layout direction. *)
