type t = { before_nodes : int; after_nodes : int; shared_nodes : int }

val measure :
  key:('node -> int) ->
  iter_nodes:(('node -> unit) -> 'root -> unit) ->
  before:'root ->
  after:'root ->
  t
(** Count distinct allocated node identities reachable from each root and
    their intersection. [iter_nodes] must visit the allocated nodes of interest
    and may report an identity more than once. Supply a stable [key] for every
    identity across both traversals. Collisions are resolved with [( == )].
    Works with references to actual heap nodes; avoid immediate values or
    freshly boxed views of a node. *)
