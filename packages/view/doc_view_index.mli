(** Indexed offset lookup over the retained display tree. *)

type 'node t
type 'node target = { tile : 'node Tile.t; offset : int }

val empty : unit -> 'node t
val build : 'node Tile.t list -> 'node t
val resolve_block : 'node t -> pos:int -> side:int -> 'node target option
val resolve : 'node t -> pos:int -> side:int -> 'node target option
