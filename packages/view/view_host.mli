(** Host capabilities consumed by the shared editor lifecycle. All document
    positions are UTF-16 offsets. Geometry query rectangles are in client space.
*)

type range = { from : int; to_ : int }
type rect = { left : float; top : float; right : float; bottom : float }
type direction = Left_to_right | Right_to_left
type point = { x : float; y : float }
type hit = { pos : int; assoc : int }
type drop_cursor = Hidden | At of rect

type motion_geometry = {
  editor_rect : rect;
  content_rect : rect;
  scroll_rect : rect;
  scroll_client_height : float;
  scroll_height : float;
  window_inner_height : float;
}
(** Unclipped client rectangles and heights for cursor and page motion. *)

type layout = {
  viewport : rect;  (** Clipped visible rectangle in client space. *)
  document_origin : point;  (** Client origin of the first document line. *)
  scale : point;
  content_width : float;
  content_height : float;
  editor_size : point;
  padding_top : float;
  padding_bottom : float;
  scroll_offset : float;
  scrolled_to_bottom : bool;
  line_height : float;
  char_width : float;
  text_height : float;
  wrapping : bool;
  direction : direction;
}

type render = {
  state : Codemirror_ml_state.Editor_state.t;
  changes : Codemirror_ml_state.Change_set.t option;
      (** [None] means replacement of the entire document and its retained
          state. *)
  viewport : range;
  visible_ranges : range list;
  render_ranges : range list;
  decorations : Decoration.set list;
  outer_decorations : Decoration.set list;
  line_gaps : Decoration.set;
  block_wrappers : Tile.Block_wrapper.set list;
  allow_block : (int -> bool) option;
      (** Restrict block decorations by source index in
          [decorations @ outer @ [line_gaps]], where [outer] is a single joined
          set when there are outer decorations. *)
  gap_rect : from:int -> to_:int -> rect;
      (** The virtual gap's content-local rectangle in unscaled pixels. *)
}

val tile_ranges : render -> (int * int) list
val tile_decorations : render -> Decoration.set list

(** Typed host operations for embedded and portal tooltip surfaces. *)
module Tooltip_surface : sig
  type payload
  type 'a key

  val key : unit -> 'a key
  val pack : 'a key -> 'a -> payload
  val unpack : 'a key -> payload -> 'a option

  type content =
    | Empty
    | Text of Codemirror_ml_state.Utf16.t
    | Custom of payload

  type node = payload
  type position = Fixed | Absolute
  type role = Tooltip | Hover | Section | Arrow

  type placement = {
    left : float;
    top : float;
    height : float option;
    above : bool;
    arrow_left : float;
    width : float;
    visible_height : float;
  }

  type geometry = {
    visible : rect;
    space : rect;
    parent : rect;
    scale : point;
    fixed_left : float;
    fixed_supported : bool;
  }

  type pointer =
    | Move of { at : point; in_content : bool; widget_pos : int option }
    | Leave of {
        target : node option;
        related : node option;
        toward_editor : bool;
      }

  val move_name : string
  val leave_name : string
  val move : pointer View_event.key
  val leave : pointer View_event.key

  type t = {
    container : payload option -> node;
        (** Acquire the editor's tooltip root or a new external container. *)
    release_container : node -> unit;
    create : role -> content -> node;
    remove : node -> unit;
    sync : parent:node -> node list -> unit;
        (** Mount or order the given children without replacing retained nodes.
            The root may contain children owned by other editor features. *)
    contains : node -> node -> bool;
    position : node -> position -> unit;
    arrow : node -> bool -> unit;
    rect : node -> rect option;
    pointer_rect : node -> rect option;
        (** The client-space hit area, extended vertically to include any arrow.
        *)
    geometry :
      parent:node -> position:position -> first:node -> geometry option;
    place : node -> placement option -> unit;
        (** Apply local positioning, or hide the node from view. *)
    watch :
      node -> resize:(unit -> unit) -> leave:(bool -> unit) -> unit -> unit;
        (** Observe layout changes and departure from the node. The leave
            callback receives whether the pointer returned to the editor.
            Returns cancellation for the subscriptions. *)
  }
end

type t = {
  request_frame : (unit -> unit) -> unit -> unit;
      (** Schedule asynchronously on the host domain and return a cancellation.
      *)
  set_timeout : delay_ms:float -> (unit -> unit) -> unit -> unit;
      (** Like [request_frame], using a monotonic nonnegative delay. *)
  defer : (unit -> unit) -> unit;
      (** Schedule after the current host callback. *)
  now_ms : unit -> float;
  keymap_platform : Keymap.platform;
  sync_panels : Panel_ui.t list -> unit;
  panel_has_focus : field:string option -> string -> bool;
  focus_panel : string -> Panel_ui.focus -> unit;
  announce : Codemirror_ml_state.Utf16.t list -> unit;
  mount_styles : Style_mod.t list -> unit;
  tooltip_surface : Tooltip_surface.t option;
  read_layout : unit -> layout option;
  motion_geometry : unit -> motion_geometry option;
  word_boundaries : Codemirror_ml_state.Utf16.t -> int list option;
      (** Optional locale-aware word segmentation, returning the UTF-16 start
          offset of each segment, including zero for nonempty input. *)
  measure_blocks : range -> Heightmap.measurement list;
      (** Measure the currently mounted blocks in the specified render viewport.
          Return an empty list when the host has no new measurements. *)
  render : render -> bool;  (** True if the document surface changed. *)
  render_overlays : Overlay.t list -> bool;
      (** Reconcile overlay membership. Return true if an overlay changed. *)
  overlay_rect : id:string -> rect option;
  compare_text : (int array -> int array -> int) option;
      (** Locale collation over immutable UTF-16 code-unit arrays. *)
  set_attributes :
    editor:View_attributes.t -> content:View_attributes.t -> unit;
  set_selection : Codemirror_ml_state.Selection_range.t -> unit;
  set_event_names : string list -> unit;
  has_focus : unit -> bool;
  has_overlay_focus : unit -> bool;
  focus : unit -> unit;
  hit_test : precise:bool -> point -> hit option;
  caret_rect : assoc:int -> int -> rect option;
  grapheme_rect : int -> rect option;
  measure_drop_cursor : rect -> rect;
      (** Project a client caret rectangle into the drop marker's local space. *)
  draw_drop_cursor : drop_cursor option -> unit;
      (** Set a measured marker, park it offscreen, or remove it. *)
  line_direction : int -> direction option;
  adjust_scroll : [ `By of float | `To_bottom ] -> bool;
      (** Return whether the host applied a scroll-anchor correction. *)
  scroll_into_view :
    Scroll_target.t -> [ `Unavailable | `Unchanged | `Scrolled ];
      (** Apply a pending request after the viewport is stable. [`Unavailable]
          preserves the request for a later layout invalidation. *)
  destroy : unit -> unit;
}

val inert : t
(** A detached host. Call [Editor_view.measure] explicitly to drive measurement.
*)
