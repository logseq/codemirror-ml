(** Indexed offset lookup over the retained display tree. *)

type 'node t
type 'node entry
type 'node target = { tile : 'node Tile.t; offset : int }

val empty : unit -> 'node t
val entry : 'node Tile.t -> 'node entry
val tile : 'node entry -> 'node Tile.t

val build : 'node entry list -> 'node t
(** Compose the top-level index. Retained entries carry their existing block and
    leaf arrays. *)

val resolve_block : 'node t -> pos:int -> side:int -> 'node target option
val resolve : 'node t -> pos:int -> side:int -> 'node target option
