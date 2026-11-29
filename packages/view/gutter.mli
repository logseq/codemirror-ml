(** Viewport-scoped gutter rows and marker policy. *)

type 'payload marker = { element_class : string; content : 'payload option }
type 'payload value = 'payload marker Codemirror_ml_state.Range_value.t

val marker :
  ?kind:'payload marker Codemirror_ml_state.Range_value.kind ->
  ?element_class:string ->
  ?content:'payload ->
  unit ->
  'payload value

val at : int -> 'payload value -> 'payload marker Codemirror_ml_state.Range.t

type 'payload config = {
  markers : 'payload marker Codemirror_ml_state.Range_set.t list;
  line_marker :
    Heightmap.block_info -> 'payload value list -> 'payload value option;
  widget_marker :
    Decoration.Widget.t -> Heightmap.block_info -> 'payload value option;
  render_empty_elements : bool;
}

type 'payload row = {
  block : Heightmap.block_info;
  height : float;
  above : float;
  markers : 'payload value list;
}

val rows :
  'payload config ->
  viewport_from:int ->
  padding_top:float ->
  scale_y:float ->
  line_classes:'payload marker Codemirror_ml_state.Range_set.t list ->
  widget_classes:
    (Decoration.Widget.t -> Heightmap.block_info -> 'payload value option) list ->
  Heightmap.block_info list ->
  'payload row list
(** Render only the supplied viewport blocks in their layout order. The ranges
    in each marker set refer to document positions. Returned dimensions are in
    unscaled editor units. *)

val row_class : 'payload value list -> string

type 'payload active_line_highlighter

val active_line_highlighter : unit -> 'payload active_line_highlighter
(** Reuse a highlighter across updates to keep equal marker sets stable. *)

val active_lines :
  'payload active_line_highlighter ->
  line_start_at:(int -> int) ->
  Codemirror_ml_state.Editor_selection.t ->
  'payload marker Codemirror_ml_state.Range_set.t

val line_number :
  line_number_at:(int -> int) ->
  format:(int -> string) ->
  Heightmap.block_info ->
  'payload value list ->
  string option
(** A local or shared content marker suppresses the number. Class-only markers
    leave the number visible. *)

val max_line_number : int -> int

val covered_margins :
  active:bool ->
  fixed:bool ->
  direction:Scroll_layout.direction ->
  before:'owner * Scroll_layout.rect ->
  after:Scroll_layout.rect option ->
  'owner Scroll_layout.covered option

val detach_for_sync : before:Layer.interval -> after:Layer.interval -> bool

val event_height :
  document_top:float ->
  row_bounds:Scroll_layout.rect option ->
  client_y:float ->
  float
