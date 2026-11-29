(** Root-scoped browser selection, corresponding to [dom.ts] and [docview.ts]. *)

type t
type direction = Forward | Backward
type snapshot = { anchor : Dom.point; focus : Dom.point }

val get : Dom.root -> t option
val read : t -> snapshot option
(** Preserve endpoint direction and clip each reported offset to the size of
    its node. An empty browser selection has no snapshot. *)

val is_inside : Dom.element -> snapshot -> bool
(** Test anchor ownership, including text-node anchors. *)

val set : t -> direction:direction -> anchor:Dom.point -> focus:Dom.point -> unit
(** Collapse to the anchor and extend when the browser supports a directed
    selection. If it only supports ranges, [direction] supplies the document
    order for the fallback. *)

val collapse : t -> Dom.point -> unit
val clear : t -> unit
