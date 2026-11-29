module View = Codemirror_ml_view
module State = Codemirror_ml_state

type line_order =
  State.Text.line_bounds * View.Bidi.direction * View.Bidi.span array

type scan

val caret : line_order -> pos:int -> side:int -> int * int * bool
(** The document position, side and RTL flag to pass to a caret geometry read.
*)

val scan :
  View.View_host.point -> line_order:(int -> line_order) -> pos:int -> scan

val nearest : scan -> int array -> (int -> Geometry.rects option) -> int * bool
(** Pick a piece and whether the hit is closer to its document end. The array
    contains one position for each piece, plus its final end. It must contain at
    least one piece. Nested scans share the vertically adjusted point. *)
