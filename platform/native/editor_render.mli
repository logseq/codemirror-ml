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

type 'custom positioned_widget =
  block:bool ->
  position:(unit -> int option) ->
  Codemirror_ml_view.Decoration.Widget.t ->
  'custom option
(** The position is read from the current tile. It is absent before the initial
    mount and after retirement. Equal widgets retain their custom content and
    position callback. Other changes remount them. *)

val create :
  ?widgets:('custom, 'node) widgets ->
  ?positioned_widget:'custom positioned_widget ->
  ('custom, 'node) Host.t ->
  ('custom, 'node) t
(** Uses the host's [Surface.Content] root. On mount, [positioned_widget]
    receives the first opportunity to provide custom content. *)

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
(** Place gap nodes using parent-local coordinates supplied by layout. Call
    after updating viewport or height data. [None] restores the default flow. *)

type 'node block = {
  node : 'node;
  range : Geometry.range;
  rect : Geometry.rect;
}

val measure_blocks : ('custom, 'node) t -> 'node block list
(** Measured lines and block widgets in document order, with client-space
    rectangles. A line's range excludes its trailing line break. *)

val rect_for_range :
  ('custom, 'node) t -> Geometry.range -> Geometry.rect option

type 'node target = { node : 'node; offset : int }

val resolve : ('custom, 'node) t -> pos:int -> side:int -> 'node target option

val destroy : ('custom, 'node) t -> unit
(** Release all adapter-owned nodes and destroy widgets. Idempotent. *)
