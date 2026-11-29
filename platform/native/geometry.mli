(** Geometry observations used by the native view adapter.
    See upstream [viewstate.ts], [cursor.ts], [docview.ts], and [dom.ts]. *)

type point = { x : float; y : float }
type rect = { left : float; top : float; right : float; bottom : float }
(** Logical pixel edges. Geometry queries return client-space rectangles. *)
type range = { from : int; to_ : int }
(** Half-open absolute document offsets in UTF-16 code units. *)
type direction = Left_to_right | Right_to_left
type affinity = Before | Neutral | After
type precision = Precise | Estimated
type hit = { pos : int; affinity : affinity }
type selection = { anchor : int; head : int; affinity : affinity }

type font_metrics = {
  text_height : float;
  line_height : float;
  average_char_width : float;
  ascent : float;
  descent : float;
}

type text_run = {
  text : Codemirror_unicode.Utf16.t;
  direction : direction;
  (** A run is a slice selected by the view. Its text holds UTF-16 code units. *)
}

type text_extent = { advance : float; height : float }

type cluster = { range : range; rect : rect; direction : direction }
type visual_row = { range : range; rect : rect; clusters : cluster list }

(** Absolute UTF-16 ranges and client rectangles. Clusters appear in visual
    order. A wrapped line can have multiple rows. *)

type viewport = {
  visible : rect;
  (** The effective clipped editor viewport in client coordinates. *)
  document_origin : point;
  (** Client point of the first line, including editor padding. *)
  scale : point;
  content_width : float;
  content_height : float;
  padding_top : float;
  padding_bottom : float;
  direction : direction;
  wrapping : bool;
}

type 'node scroll_target = {
  element : 'node option;
  (** [None] represents a target such as the root window without a node. *)
  bounds : rect;
  (** The scrollport in client coordinates, excluding scrollbars. A
      non-scrollable boundary still has a scrollport and both axes disabled. *)
  scale : point;
  (** Positive axis scales from local to client coordinates. *)
  offset : unit -> point;
  min_offset : point;
  max_offset : point;
  scroll_by : point -> point;
  (** Request a delta in the local coordinate space. Return the actual applied
      delta after any clamping. Positive deltas move content left or up. *)
  scroll_x : bool;
  scroll_y : bool;
  stop_at_boundary : bool;
}

type 'node t = {
  font_metrics : 'node -> font_metrics option;
  measure_text : 'node -> text_run -> text_extent option;
  viewport : unit -> viewport option;
  (** [None] when the host is detached or geometry is unavailable. *)
  hit_test : precision -> point -> hit option;
  (** [Precise] can fail for unrendered content. [Estimated] also permits a
      layout estimate. The shared view can fall back to its height map when
      even an estimated host hit is unavailable. *)
  caret_rect : affinity -> int -> rect option;
  (** The caret edge on the requested side of a UTF-16 position. *)
  grapheme_rect : int -> rect option;
  (** The grapheme beginning here, if rendered as text. *)
  rect_for_range : range -> rect option;
  (** Native IME can request the bounding rectangle for a document range. *)
  visual_rows : 'node -> visual_row list option;
  scroll_targets : unit -> 'node scroll_target list;
  (** Targets and fixed/sticky boundaries in order from inner to outer. The
      view supplies the margins and decides which targets to visit. *)
}
