type 'a node = 'a Fake_host.node
type 'a piece = Text | Widget of 'a node | Gap of 'a node
type 'a cell = { cluster : Geometry.cluster; piece : 'a piece }
type 'a row = {
  range : Geometry.range;
  rect : Geometry.rect;
  cells : 'a cell array;
  logical_order : int array option;
}

type 'a t

val create :
  'a Fake_host.t ->
  shaper:Layout_shaper.t ->
  widget_size:('a -> Geometry.point) ->
  direction:Geometry.direction ->
  wrapping:bool ->
  width:float ->
  'a t

val update :
  'a t -> width:float -> tab_size:int -> wrapping:bool ->
  'a node Editor_render.Mounted.t list -> unit

val clear : 'a t -> unit
val size : 'a t -> Geometry.point
val rows : 'a t -> 'a row array
val block_widgets : 'a t -> ('a node * Geometry.rect) list
val line_rows : 'a t -> 'a node -> 'a row array option
val hit_test : 'a t -> Geometry.point -> Geometry.hit option
val caret : 'a t -> Geometry.affinity -> int -> Geometry.rect option
val grapheme : 'a t -> int -> Geometry.rect option
val range_rects : 'a t -> Geometry.range -> Geometry.rect list
val union : Geometry.rect -> Geometry.rect -> Geometry.rect
