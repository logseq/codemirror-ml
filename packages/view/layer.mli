(** Layer order, retained markers and client-space selection geometry. *)

type placement = Above | Below
type order_key

val order_key : unit -> order_key
val register_order : order_key -> Codemirror_ml_state.Extension.t
val same_order_key : order_key -> order_key -> bool

val order_changed :
  Codemirror_ml_state.Editor_state.t ->
  Codemirror_ml_state.Editor_state.t ->
  bool

val order_index : Codemirror_ml_state.Editor_state.t -> order_key -> int
(** The ordinal assigned by extension precedence. Both layer bands share the
    same order. *)

val z_index : placement -> index:int -> int
val needs_measure : update_requested:bool -> geometry_changed:bool -> bool
val measure_on_document_update : ?enabled:bool -> unit -> bool

type ('marker, 'handle) drawn

val empty : ('marker, 'handle) drawn
val handles : ('marker, 'handle) drawn -> 'handle list

val reconcile :
  equal:('marker -> 'marker -> bool) ->
  update:(old:'marker -> next:'marker -> 'handle -> bool) ->
  draw:('marker -> before:'handle option -> 'handle) ->
  remove:('handle -> unit) ->
  ('marker, 'handle) drawn ->
  'marker list ->
  ('marker, 'handle) drawn
(** An unchanged list keeps its existing handles. Otherwise try updating the
    first still-unconsumed handle for each marker. If update declines, draw
    before it and leave it available for the next marker. *)

type rectangle = {
  class_name : string;
  left : float;
  top : float;
  width : float option;
  height : float;
}

val equal_rectangle : rectangle -> rectangle -> bool
val can_update_rectangle : old:rectangle -> next:rectangle -> bool

type origin = { x : float; y : float }

val origin :
  direction:Scroll_layout.direction ->
  bounds:Scroll_layout.rect ->
  client_width:float ->
  scroll_left:float ->
  scroll_top:float ->
  scale_x:float ->
  scale_y:float ->
  origin

type interval = { from : int; to_ : int }
type association = Before | After | Before_block | After_block
type block_kind = Text of int | Widget

type block = {
  interval : interval;
  top : float;
  bottom : float;
  kind : block_kind;
}

type span = { interval : interval; direction : Scroll_layout.direction }

type geometry = {
  origin : origin;
  viewport : interval;
  visible_ranges : interval list;
  direction : Scroll_layout.direction;
  editor_bounds : Scroll_layout.rect;
  content_bounds : Scroll_layout.rect;
  line_padding_left : float;
  line_padding_right : float;
  text_indent : float;
  line_wrapping : bool;
  default_line_height : float;
  coords_at : int -> association -> Scroll_layout.rect option;
  pos_at_coords : x:float -> y:float -> int option;
  block_at : int -> Scroll_layout.side -> block;
  text_at_height : float -> bool;
  line_at : int -> interval * span list;
}
(** [line_at] returns the physical line and its bidi spans in visual order,
    starting from the layout's leading edge. Span bounds are line-relative
    UTF-16 offsets. *)

val rectangles_for_range :
  geometry ->
  class_name:string ->
  Codemirror_ml_state.Selection_range.t ->
  rectangle list
