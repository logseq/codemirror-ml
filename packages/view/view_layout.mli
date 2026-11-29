type t

val create :
  wrapping:bool ->
  decorations:Decoration.set list ->
  Codemirror_ml_state.Editor_state.t ->
  t

val viewport : t -> View_host.range
val visible_ranges : t -> View_host.range list
val render_ranges : t -> View_host.range list
val in_view : t -> bool

val update :
  t ->
  changes:Codemirror_ml_state.Change_set.t ->
  target:Scroll_target.t option ->
  decorations:Decoration.set list ->
  Codemirror_ml_state.Editor_state.t ->
  View_update.flags

val measure :
  t ->
  sample:View_host.layout option ->
  line_heights:(View_host.range -> Heightmap.measurement list) ->
  View_update.flags

val line_block_at : t -> int -> View_state.block_info
val document_height : t -> float
val metrics : t -> View_state.metrics
val sample : t -> View_host.layout option
val line_block_at_height : t -> float -> View_state.block_info
val element_at_height : t -> float -> View_state.block_info
val document_top : t -> float
val viewport_line_blocks : t -> View_state.block_info list
val content_height : t -> float
val document_padding_top : t -> float
val scale_y : t -> float
val line_gap_decorations : t -> Decoration.set
val clear_scroll_target : t -> unit
val clear_scroll_anchor : t -> unit
val scroll_adjustment : t -> [ `By of float | `To_bottom ] option
val direction : t -> Bidi.direction
val scale : t -> View_host.point

val gap_rect :
  t -> Codemirror_ml_state.Text.t -> from:int -> to_:int -> View_host.rect

val estimate_hit : t -> View_host.point -> View_host.hit option
