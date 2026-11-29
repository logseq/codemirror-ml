type t
(** Persistent Lezer syntax tree storage. Positions use UTF-16 code units. *)

type child = Node of t | Buffer of Tree_buffer.t

type mount = {
  tree : t;
  overlay : Range.t list option;
  parser : Parser_id.t;
  bracketed : bool;
}
(** [None] replaces the host. [Some ranges] covers only those host-relative
    regions. The mounted tree starts at the first overlay range. *)

val mounted : (Node_prop.tree_scope, mount) Node_prop.t

val make :
  ?props:Node_prop.tree_scope Node_prop.binding list ->
  Node_type.t ->
  (int * child) array ->
  length:int ->
  t

val empty : t

val identity_hash : t -> int
(** Stable hash for physically keyed tables. Compare keys with [(==)]. *)

val length : t -> int
val node_type : t -> Node_type.t
val children : t -> (int * child) array
val child_count : t -> int
val child : t -> int -> int * child
val prop : t -> ('scope, 'a) Node_prop.t -> 'a option
val prop_values : t -> Node_prop.tree_scope Node_prop.binding list
val with_prop : t -> (Node_prop.tree_scope, 'a) Node_prop.t -> 'a -> t
val to_string : t -> string

type side = Left | Neutral | Right
type mode

val mode :
  ?exclude_buffers:bool ->
  ?include_anonymous:bool ->
  ?ignore_mounts:bool ->
  ?ignore_overlays:bool ->
  ?enter_bracketed:bool ->
  unit ->
  mode

type child_tree = t
type syntax_node
type cursor
type node_iterator = { node : syntax_node; next : unit -> node_iterator option }

val top_node : t -> syntax_node
val cursor : ?mode:mode -> t -> cursor
val cursor_from : ?mode:mode -> t -> from:int -> cursor
val cursor_at : ?side:side -> ?mode:mode -> t -> int -> cursor
val resolve : ?side:side -> t -> int -> syntax_node
val resolve_inner : ?side:side -> t -> int -> syntax_node
val resolve_stack : ?side:side -> t -> int -> node_iterator

val rewrite_nodes : t -> (syntax_node * (t -> t)) list -> t
(** Apply edits to nodes visited in the original tree with mounts ignored.
    Packed paths to edited nodes are materialized. Untouched tree objects and
    buffers retain their identities. *)

val iterate :
  ?from:int ->
  ?to_:int ->
  ?mode:mode ->
  ?leave:(cursor -> unit) ->
  enter:(cursor -> bool) ->
  t ->
  unit

module Syntax_node : sig
  type t = syntax_node

  val from : t -> int
  val to_ : t -> int
  val node_type : t -> Node_type.t
  val name : t -> string
  val tree : t -> child_tree option
  val to_tree : t -> child_tree
  val prop : t -> ('scope, 'a) Node_prop.t -> 'a option
  val parent : t -> t option
  val first_child : t -> t option
  val last_child : t -> t option
  val child_after : t -> int -> t option
  val child_before : t -> int -> t option
  val enter : ?side:side -> ?mode:mode -> t -> int -> t option
  val next_sibling : t -> t option
  val prev_sibling : t -> t option
  val cursor : ?mode:mode -> t -> cursor
  val resolve : ?side:side -> t -> int -> t
  val resolve_inner : ?side:side -> t -> int -> t
  val enter_unfinished_nodes_before : t -> int -> t
  val match_context : t -> string list -> bool
  val match_context_reversed : t -> string list -> bool
  (** Like [match_context], with the direct parent first. Use this to reuse a
      precompiled path without reversing it for every node. *)

  val get_child :
    ?before:Node_type.selector ->
    ?after:Node_type.selector ->
    t ->
    Node_type.selector ->
    t option

  val get_children :
    ?before:Node_type.selector ->
    ?after:Node_type.selector ->
    t ->
    Node_type.selector ->
    t list
end

module Tree_cursor : sig
  type t = cursor

  val from : t -> int
  val to_ : t -> int
  val node_type : t -> Node_type.t
  val name : t -> string
  val tree : t -> child_tree option
  val node : t -> syntax_node
  val to_string : t -> string
  val first_child : t -> bool
  val last_child : t -> bool
  val child_after : t -> int -> bool
  val child_before : t -> int -> bool
  val enter : ?side:side -> ?mode:mode -> t -> int -> bool
  val parent : t -> bool
  val next_sibling : t -> bool
  val prev_sibling : t -> bool
  val next : ?enter:bool -> t -> bool
  val prev : ?enter:bool -> t -> bool
  val move_to : ?side:side -> t -> int -> unit
  val match_context : t -> string list -> bool
  val match_context_reversed : t -> string list -> bool
  (** Like [match_context], with the direct parent first. Use this to reuse a
      precompiled path without reversing it for every cursor position. *)
  val iterate : ?leave:(t -> unit) -> enter:(t -> bool) -> t -> unit
end

(** Associates values with reused tree storage, independently of syntax node
    wrappers. A map does not retain trees or packed buffers. Synchronize access
    when sharing a map between domains. *)
module Node_weak_map : sig
  type 'a t

  val create : unit -> 'a t
  val set : 'a t -> syntax_node -> 'a -> unit
  val get : 'a t -> syntax_node -> 'a option
  val cursor_set : 'a t -> cursor -> 'a -> unit
  val cursor_get : 'a t -> cursor -> 'a option
end
