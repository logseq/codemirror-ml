(** Persistent, layered sets of UTF-16 ranges. *)

type 'a t

val empty : 'a t
val is_empty : 'a t -> bool

val size : 'a t -> int
(** Number of ranges, including points and ranges shadowed by points. *)

val length : 'a t -> int
(** Greatest end position across all layers, or zero for the empty set. *)

val of_ranges : ?sort:bool -> 'a Range.t list -> 'a t
(** Input must be sorted by start position and then start side, unless [sort] is
    true. Raises [Invalid_argument] for out-of-order input. *)

val singleton : 'a Range.t -> 'a t
val join : 'a t list -> 'a t

module Builder : sig
  type 'a set = 'a t
  type 'a t

  val create : unit -> 'a t

  val add : 'a t -> from:int -> to_:int -> 'a Range_value.t -> unit
  (** Add a range in start-position and start-side order. *)

  val finish : 'a t -> 'a set
  (** Consume the builder. *)
end

val update :
  ?add:'a Range.t list ->
  ?sort:bool ->
  ?filter:(int -> int -> 'a Range_value.t -> bool) ->
  ?filter_from:int ->
  ?filter_to:int ->
  'a t ->
  'a t
(** Merge additions and retain existing ranges for which [filter] returns true.
    Filtering is restricted to ranges touching the inclusive window, which
    defaults to the extent of the existing set. Additions must be sorted unless
    [sort] is true. *)

val map : 'a t -> Change_desc.t -> 'a t

val between :
  'a t ->
  from:int ->
  to_:int ->
  (int -> int -> 'a Range_value.t -> bool) ->
  unit
(** Visit all ranges touching the inclusive window, in unspecified order. A
    false callback result stops the entire traversal. *)

module Cursor : sig
  type 'a t

  val current : 'a t -> 'a Range.t option

  val rank : 'a t -> int option
  (** Zero-based index of the current range's source set. *)

  val next : 'a t -> unit

  val goto : 'a t -> int -> unit
  (** Reposition to the first range ending at or after the given position. *)
end

val iter : ?from:int -> 'a t -> 'a Cursor.t

val iter_sets : ?from:int -> 'a t list -> 'a Cursor.t
(** Start positioned on the first eligible range in start order. *)

type 'a comparator = {
  compare_range :
    int -> int -> 'a Range_value.t list -> 'a Range_value.t list -> unit;
  compare_point :
    int -> int -> 'a Range_value.t option -> 'a Range_value.t option -> unit;
  bound_change : (int -> unit) option;
}

val compare :
  ?min_point_size:int ->
  ?equal_value:('a Range_value.t -> 'a Range_value.t -> bool) ->
  old_sets:'a t list ->
  new_sets:'a t list ->
  text_diff:Change_desc.t ->
  'a comparator ->
  unit
(** Compare coverage across the unchanged portions of [text_diff] and report
    differences in new-document coordinates. [equal_value] defaults to
    [Range_value.equal]. It must consider each value equal to itself, as
    physically shared chunks may be skipped. [bound_change] also reports
    changed point boundaries under equal coverage. *)

val equal : ?from:int -> ?to_:int -> 'a t list -> 'a t list -> bool
(** CodeMirror's point-span equivalence for two groups of sets. *)

type 'a span_iterator = {
  span : int -> int -> 'a Range_value.t list -> int -> unit;
  point :
    int ->
    int ->
    'a Range_value.t ->
    'a Range_value.t list ->
    int ->
    int ->
    unit;
}
(** Callbacks receive start and end positions, active values and the open count
    at the start. Point callbacks also receive the point value and its source
    set's zero-based rank. *)

val spans :
  ?min_point_size:int ->
  'a t list ->
  from:int ->
  to_:int ->
  'a span_iterator ->
  int
(** Sweep coverage and return the open count at the end. A nonnegative
    [min_point_size] restricts the scan to points of at least that width. *)

module For_testing : sig
  type chunk_id

  val same_chunk : chunk_id -> chunk_id -> bool
  val top_chunks : 'a t -> chunk_id list
  val next_layer : 'a t -> 'a t

  val compare :
    on_chunk_access:(chunk_id -> unit) ->
    ?min_point_size:int ->
    old_sets:'a t list ->
    new_sets:'a t list ->
    text_diff:Change_desc.t ->
    'a comparator ->
    unit
  (** Run the ordinary comparison with a local callback before any access to a
      chunk's ranges. The observer does not alter the set or its chunks. *)
end
