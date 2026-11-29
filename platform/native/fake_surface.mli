type 'custom node
type 'custom t

val create : unit -> 'custom t
val root : 'custom t -> 'custom node Surface.slot -> 'custom node
val capability : 'custom t -> ('custom, 'custom node) Surface.t
val check_live : 'custom t -> 'custom node -> unit
val node_id : 'custom t -> 'custom node -> int
val children : 'custom t -> 'custom node -> 'custom node list
val content : 'custom t -> 'custom node -> 'custom Surface.content
val attributes : 'custom t -> 'custom node -> Surface.attributes
val placement : 'custom t -> 'custom node -> Geometry.rect option
val set_rect : 'custom t -> 'custom node -> Geometry.rect option -> unit
