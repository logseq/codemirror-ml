(** Backend-neutral viewport and vertical layout state. Positions are UTF-16
    offsets. Heights and pixel viewports are content-local and exclude the top
    padding, unless a field explicitly describes the scroll container. *)

open Codemirror_ml_state

type t
type viewport = { from : int; to_ : int }

type pixel_viewport = {
  left : float;
  right : float;
  top : float;
  bottom : float;
}

type direction = Ltr | Rtl

type metrics = {
  line_height : float;
  char_width : float;
  text_height : float;
  line_length : float;
  line_wrapping : bool;
}

val default_metrics : metrics

type geometry = {
  pixel_viewport : pixel_viewport;
  content_width : float;
  content_height : float;
  editor_width : float;
  editor_height : float;
  padding_top : float;
  padding_bottom : float;
  scale_x : float;
  scale_y : float;
  scroll_offset : float;
  scrolled_to_bottom : bool;
  editor_in_window : bool;
  direction : direction;
}
(** The host clips [pixel_viewport] to the visible content area. Padding and
    scroll offset are already in scaled pixels. Editor dimensions are in
    unscaled pixels. *)

val initial_geometry : geometry

type scroll_alignment = Nearest | Start | End | Center
type scroll_target = { range : Selection_range.t; y : scroll_alignment }

type scroll_anchor =
  | At_position of { pos : int; top : float }
  | At_end of float

type scroll_adjustment = Scroll_by of float | Scroll_to_bottom

type flags = {
  height_changed : bool;
  geometry_changed : bool;
  viewport_changed : bool;
  viewport_moved : bool;
}

type block_info = Heightmap.block_info = private {
  from : int;
  length : int;
  top : float;
  height : float;
  content : block_content;
}

and block_content = Heightmap.block_content =
  | Text of int
  | Widget_before of Decoration.Widget.t option
  | Widget_after of Decoration.Widget.t option
  | Widget_range of Decoration.Widget.t option
  | Composite of block_info list

val block_end : block_info -> int
val block_bottom : block_info -> float

type line_gap = {
  from : int;
  to_ : int;
  size : float;
  display_size : float;
  vertical : bool;
}

val line_gap_widget : Decoration.Widget.t -> (float * bool) option
(** Display size in scaled pixels and whether to render a vertical spacer. *)

val create :
  ?metrics:metrics -> Editor_state.t -> decorations:Decoration.set list -> t

val update :
  t ->
  state:Editor_state.t ->
  changes:Change_set.t ->
  decorations:Decoration.set list ->
  ?scroll_target:scroll_target ->
  unit ->
  t * flags
(** Supply the resolved editor state and its changes from the previous state.
    Decorations are the static, height-affecting sources in facet order. An
    outstanding scroll target is mapped through changes. A new target uses
    positions in the resolved state. *)

val measure :
  t ->
  geometry:geometry ->
  ?metrics:metrics ->
  ?line_heights:(viewport -> Heightmap.measurement list) ->
  ?visual_line_start:(int -> int option) ->
  ?force:bool ->
  unit ->
  t * flags
(** Measurements are requested for currently rendered windows, before the
    viewport changes. [visual_line_start] optionally snaps vertical virtual gap
    ends to measured visual line boundaries in currently visible text. [force]
    invalidates previous measurements when the host changes its layout context.
*)

val viewport : t -> viewport
val render_windows : t -> viewport list
val visible_ranges : t -> viewport list
val viewport_line_blocks : t -> block_info list
val line_gaps : t -> line_gap list
val line_gap_decorations : t -> Decoration.set
val metrics : t -> metrics
val geometry : t -> geometry
val in_view : t -> bool
val document_height : t -> float
val content_height : t -> float
val line_block_at : t -> int -> block_info
val line_block_at_height : t -> float -> block_info
val element_at_height : t -> float -> block_info
val scroll_target : t -> scroll_target option
val clear_scroll_target : t -> t

val scroll_anchor : t -> scroll_anchor option
(** The anchor captured before the latest update or measurement. Position
    anchors are mapped to the current document; heights describe the layout
    before that change, in scaled pixels. *)

val scroll_adjustment : t -> scroll_adjustment option
(** The correction needed to preserve the current anchor, in scroll-container
    units. A pending explicit target takes precedence over the anchor. *)

val clear_scroll_anchor : t -> t
(** Call after the host settles a measurement sequence or applies its
    correction. Subsequent measurements capture a new anchor. *)
