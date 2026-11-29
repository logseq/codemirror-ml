(** Realize the shared document view in an existing editable DOM element.

    The caller owns the root, viewport and selection. Reconciliation changes
    only the root's rendered descendants. Geometry is read on demand in CSS
    pixels, and document positions use UTF-16 code units. *)

type t

type widget_host = {
  mount : Codemirror_ml_view.Decoration.Widget.t -> Dom.element option;
  update :
    Dom.element ->
    previous:Codemirror_ml_view.Decoration.Widget.t ->
    Codemirror_ml_view.Decoration.Widget.t ->
    bool;
  destroy : Dom.element -> Codemirror_ml_view.Decoration.Widget.t -> unit;
  editable : Codemirror_ml_view.Decoration.Widget.t -> bool;
  coords :
    Dom.element ->
    Codemirror_ml_view.Decoration.Widget.t ->
    offset:int ->
    side:int ->
    Geometry.rect option;
}
(** [mount] returns an element with an identity distinct from any live renderer
    node. Returning [None] yields an empty noneditable placeholder. [update] may
    retain the element by returning [true]. [coords] may override its browser
    geometry. *)

val create : ?widgets:widget_host -> root:Dom.element -> unit -> t

val update :
  t ->
  ?changes:Codemirror_ml_state.Change_desc.t ->
  ?block_wrappers:Codemirror_ml_view.Tile.Block_wrapper.set list ->
  ?allow_block:(int -> bool) ->
  ?composition:int * int * Dom.node ->
  doc:Codemirror_ml_state.Text.t ->
  ranges:(int * int) list ->
  decorations:Codemirror_ml_view.Decoration.set list ->
  unit ->
  bool
(** Render the supplied document windows. The first call takes ownership of the
    root's children. The result reports whether the retained tree changed. *)

val dom_at_pos : t -> pos:int -> side:int -> Dom.point option
(** Resolve an editable point using the supplied affinity. Positions strictly
    inside a virtual gap, out-of-bounds positions and destroyed renderers return
    [None]. *)

val pos_from_dom : t -> Dom.point -> int option
(** Interpret a point under the root using the current document. An unmapped
    descendant uses the nearest retained ancestor. Outside points return [None].
*)

val widget_at : t -> Dom.node -> int option
val widget_target : t -> Dom.node -> Codemirror_ml_view.View_event.widget_target option
(** Start position of the nearest retained widget ancestor. *)

val coords_at_pos :
  t -> ?rtl:bool -> pos:int -> side:int -> unit -> Geometry.rect option
(** Read the rectangle at the requested side. With [rtl], flatten text and
    buffer rectangles to the corresponding caret edge. *)

val coords_for_char : t -> pos:int -> Geometry.rect option
(** Measure the grapheme starting at [pos] when it is represented by text. *)

val hit_test :
  t ->
  viewport:Codemirror_ml_view.View_host.range ->
  precise:bool ->
  line_order:
    (int ->
    Codemirror_ml_state.Text.line_bounds
    * Codemirror_ml_view.Bidi.direction
    * Codemirror_ml_view.Bidi.span array) ->
  Codemirror_ml_view.View_host.point ->
  Codemirror_ml_view.View_host.hit option
(** Resolve a viewport point against rendered glyphs and block boxes. Virtual
    gaps have no measured hit. Rendered lines outside the main viewport leave
    the estimate to the view model. *)

val line_element : t -> pos:int -> Dom.element option

val block_element : t -> pos:int -> Dom.element option
(** The rendered line or block widget for a document position. *)

val measure_visible_line_heights :
  t -> from:int -> to_:int -> Codemirror_ml_view.Heightmap.measurement list
(** Measure rendered blocks in order, including leading space contributed by
    wrappers. Virtual gaps are omitted. Ranges are in document coordinates. *)

val set_gap_heights : t -> height:(from:int -> to_:int -> float) -> unit
(** Apply the host's layout estimates to virtual gaps, without reading layout.
    Call in the write phase, after [update], when estimates change. *)

val restore_dom : t -> unit
(** Repair pending browser changes against the current retained rendering. Run
    inside the mutation observer's write exclusion. [update] also repairs dirty
    retained nodes against the newly supplied document. *)

module Mutation : sig
  (** Retained coordinates and invalidation for the native DOM reader. *)

  type retained = {
    parent : Dom.node;
    from : int;
    to_ : int;
    break_after : bool;
    content : Codemirror_ml_view.Tile.content;
  }

  type bounds = {
    from : int;
    to_ : int;
    before : Dom.node option;
    after : Dom.node option;
  }

  val root : t -> Dom.node
  val length : t -> int option
  val is_current : t -> Codemirror_ml_state.Text.t -> bool

  val retained : t -> Dom.node -> retained option
  (** The last rendering, including nodes temporarily detached by the browser.
  *)

  val bounds : t -> from:int -> to_:int -> bounds option
  (** Expand an old-document mutation interval to intact DOM anchors. The
      anchors themselves are excluded from the read. *)

  val dirty_children : t -> Dom.node -> unit
  val dirty_text : t -> Dom.node -> unit

  val dirty_attribute :
    t -> Dom.node -> name:string -> namespace:string option -> unit
end

val destroy : t -> unit
(** Idempotently clear rendered children and release mounted widgets. *)
