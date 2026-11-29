(** Retained document rendering on the native content surface. *)

type ('custom, 'node) widgets = {
  mount :
    block:bool -> Codemirror_ml_view.Decoration.Widget.t -> 'custom option;
  update :
    'node ->
    previous:Codemirror_ml_view.Decoration.Widget.t ->
    Codemirror_ml_view.Decoration.Widget.t ->
    'custom option;
  destroy : 'node -> Codemirror_ml_view.Decoration.Widget.t -> unit;
}
(** [mount] can return [None] for an empty placeholder. [update] returns the new
    contents to keep the existing node, or [None] to remount it. [destroy]
    receives the most recent widget value and is called before native release.
    The adapter owns the native handles. *)

type ('custom, 'node) t

val create :
  ?widgets:('custom, 'node) widgets ->
  ('custom, 'node) Host.t ->
  ('custom, 'node) t
(** Uses the host's [Surface.Content] root. *)

val update :
  ('custom, 'node) t ->
  ?changes:Codemirror_ml_state.Change_desc.t ->
  ?block_wrappers:Codemirror_ml_view.Tile.Block_wrapper.set list ->
  ?allow_block:(int -> bool) ->
  doc:Codemirror_ml_state.Text.t ->
  ranges:(int * int) list ->
  decorations:Codemirror_ml_view.Decoration.set list ->
  unit ->
  bool
(** Reconcile document windows and their decorations. Returns whether
    reconciliation produced a new tile tree. Offsets count UTF-16 code units. *)

val place_gaps :
  ('custom, 'node) t ->
  rect_for_gap:(from:int -> to_:int -> Geometry.rect option) ->
  unit

module Mounted : sig
  type 'node t

  val node : 'node t -> 'node
  val content : 'node t -> Codemirror_ml_view.Tile.content
  val from : 'node t -> int
  val to_ : 'node t -> int
  val children : 'node t -> 'node t list
end

val tiles : ('custom, 'node) t -> 'node Mounted.t list

val widget_target :
  ('custom, 'node) t -> 'node -> Codemirror_ml_view.View_event.widget_target option
(** An immutable view of the current retained render tree. Node handles are
    live until the next reconciliation or destruction. *)
(** Place gap nodes using parent-local coordinates supplied by layout. Call
    after updating viewport or height data. [None] restores the default flow. *)

type 'node block = {
  node : 'node;
  range : Geometry.range;
  rect : Geometry.rect;
}

val measure_blocks :
  ?range:Geometry.range -> ('custom, 'node) t -> 'node block list
(** With [range], read only that window and stop at the first missing sample
    or virtual gap. The height map consumes a contiguous run of blocks. *)
(** Measured lines and block widgets in document order, with client-space
    rectangles. A line's range excludes its trailing line break. *)

val rect_for_range :
  ('custom, 'node) t -> Geometry.range -> Geometry.rect option

type 'node target = { node : 'node; offset : int }

val resolve : ('custom, 'node) t -> pos:int -> side:int -> 'node target option

val destroy : ('custom, 'node) t -> unit
(** Release all adapter-owned nodes and destroy widgets. Idempotent. *)
