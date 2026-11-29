(** Construct and balance Lezer trees from parser reduction buffers. *)

module Buffer_cursor : sig
  type entry = { id : int; start : int; end_ : int; size : int }
  (** A raw postfix record. For a node, [id] is the node type ID and [size]
      counts scalar slots in the node and its descendants, including the node's
      own four slots.

      A [size] of [-1] uses [id] as an index into the reused trees. Sizes [-3]
      and [-4] use [id] as the current context hash and the current absolute
      look-ahead position, respectively. *)

  type t

  val make :
    pos:(unit -> int) ->
    current:(unit -> entry) ->
    next:(unit -> unit) ->
    fork:(unit -> t) ->
    t
  (** Adapt an existing backwards cursor. [pos] is four times the number of
      records remaining. At positive positions, [current] reads the record just
      before [pos] and [next] decreases [pos] by four. [fork] provides a cursor
      at the same position whose movement is independent. *)

  val of_array : int array -> t
  (** Start at the end of a postfix array. The caller must leave the array
      unmodified while this cursor or any of its forks is in use. *)

  val pos : t -> int
  val current : t -> entry
  val next : t -> unit
  val fork : t -> t
end

type buffer = Flat of int array | Cursor of Buffer_cursor.t

val default_buffer_length : int
(** The default limit of 1024 code units for packing multiple nodes. *)

val build :
  ?start:int ->
  ?buffer_start:int ->
  ?length:int ->
  ?max_buffer_length:int ->
  ?reused:Tree.t array ->
  ?min_repeat_type:int ->
  node_set:Node_set.t ->
  top_id:int ->
  buffer ->
  Tree.t
(** Wrap postfix children in the node identified by [top_id]. The [Flat] array
    contains [id; start; end_; size] quads with children before their parents. A
    supplied [Cursor] is consumed down to position zero. [start] defaults to
    zero and sets the origin of the returned children's offsets. Without
    [length], the wrapper ends at the end of its last child, or has length zero
    when empty.

    [buffer_start] defaults to zero and limits how far a packed group of
    top-level children may extend backwards in the postfix buffer.
    [max_buffer_length] defaults to [default_buffer_length]. [reused] defaults
    to an empty array, and [min_repeat_type] defaults to the size of [node_set].
    An unrecognized negative record size raises [Invalid_argument]. *)

val balance :
  ?make_tree:((int * Tree.child) array -> length:int -> Tree.t) ->
  Tree.t ->
  Tree.t
(** Balance the direct children of a tree. Trees with at most eight direct
    children are returned by identity. New internal groups use [Node_type.none]
    unless [make_tree] is provided. The root retains its type, length, and
    properties. *)
