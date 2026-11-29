(** Backend-neutral render tiles. Offsets and widths count UTF-16 code units. *)

type attributes = (string * string) list

module Block_wrapper : sig
  type t
  type range = t Codemirror_ml_state.Range.t
  type set = t Codemirror_ml_state.Range_set.t

  val create :
    ?attributes:attributes -> ?rank:int -> tag_name:string -> unit -> t

  val range : t -> from:int -> ?to_:int -> unit -> range
  val set : ?sort:bool -> range list -> set
  val tag_name : t -> string
  val attributes : t -> attributes
  val rank : t -> int
  val equal : t -> t -> bool
end

type widget_placement =
  | Point of { after : bool }
  | Replacement of { inclusive_start : bool; inclusive_end : bool }

type widget = {
  value : Decoration.Widget.t option;
  block : bool;
  placement : widget_placement;
}

type content =
  | Line of attributes
  | Mark of Decoration.t
  | Text of Codemirror_ml_state.Utf16.t
  | Widget of widget
  | Buffer of [ `Before | `After ]
  | Break
  | Block_wrapper of Block_wrapper.t
  | Gap of int
      (** An uncovered interval and its UTF-16 width. Height belongs to layout.
      *)

type plan = {
  content : content;
  from : int;
  to_ : int;
  break_after : bool;
  children : plan list;
}
(** A line break is owned by the preceding block. [to_] excludes it. *)

type 'node t

val content : 'node t -> content
val from : 'node t -> int
val to_ : 'node t -> int
val break_after : 'node t -> bool
val handle : 'node t -> 'node
val children : 'node t -> 'node t list

module Internal : sig
  val mount : plan -> handle:'node -> children:'node t list -> 'node t
  val content_equal : content -> content -> bool
  val category : content -> int
end
