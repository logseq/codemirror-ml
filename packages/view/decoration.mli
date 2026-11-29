(** Backend-neutral CodeMirror decorations over UTF-16 document offsets. *)

module Widget : sig
  type t

  val create : ?estimated_height:float -> ?line_breaks:int -> unit -> t
  (** Create a widget with its own identity. The default estimated height of
      [-1.] means unknown. The default inline line-break count is zero. *)

  val estimated_height : t -> float
  val line_breaks : t -> int
  val equal : t -> t -> bool

  (** Each application defines a widget family. Equality by content and typed
      extraction are confined to widgets of that family. A renderer can use
      [content] to recover its own widget description. *)
  module Make
      (Content : sig
        type t

        val equal : t -> t -> bool
      end)
      () : sig
    val create : ?estimated_height:float -> ?line_breaks:int -> Content.t -> t
    val content : t -> Content.t option
  end
end

type t
type range
type set
type kind = Mark | Line | Widget | Replace
type bidi_isolate = Ltr | Rtl | Auto
type map_mode = Track_del | Track_before | Track_after
type block_type = Widget_before | Widget_after | Widget_range

val mark :
  ?class_name:string ->
  ?attributes:(string * string) list ->
  ?tag_name:string ->
  ?bidi_isolate:bidi_isolate ->
  ?inclusive:bool ->
  ?inclusive_start:bool ->
  ?inclusive_end:bool ->
  unit ->
  t

val line : ?class_name:string -> ?attributes:(string * string) list -> unit -> t
val widget : ?side:int -> ?block:bool -> ?inline_order:bool -> Widget.t -> t

val replace :
  ?inclusive:bool ->
  ?inclusive_start:bool ->
  ?inclusive_end:bool ->
  ?block:bool ->
  ?widget:Widget.t ->
  unit ->
  t

val block_gap : ?widget:Widget.t -> unit -> t
(** The inclusive replacement used for a virtualized block gap. *)

val kind : t -> kind
val start_side : t -> int
val end_side : t -> int
val map_mode : t -> map_mode
val is_block : t -> bool
val block_type : t -> block_type option
val is_point : t -> bool
val widget_of : t -> Widget.t option
val height_relevant : t -> bool

val attributes : t -> (string * string) list
(** Effective mark or line attributes, with at most one value per name. Later
    duplicate names in the constructor's input take precedence. *)

val tag_name : t -> string option
val bidi_isolate : t -> bidi_isolate option

val equal : t -> t -> bool
(** Rendering equality, matching CodeMirror's decoration comparison. Endpoint
    biases of marks affect range mapping independently. *)

val range : t -> from:int -> to_:int -> range
(** Raises [Invalid_argument] for negative or reversed offsets, empty marks,
    nonempty widget or line ranges, and empty replacements that exclude both
    endpoints. *)

val range_from : range -> int
val range_to : range -> int
val range_value : range -> t
val none : set

val set : range list -> set
(** Ranges are sorted by start offset and side. Equal starts preserve input
    order within each nonoverlapping layer. *)

val point_ranges : set -> t Codemirror_ml_state.Range_set.t
(** The persistent point projection used by viewport spans and height diffs. *)

val iter_height_spans :
  set list ->
  from:int ->
  to_:int ->
  span:(from:int -> to_:int -> unit) ->
  point:(from:int -> to_:int -> t -> unit) ->
  unit
(** Iterate over the window using CodeMirror's point-only span semantics.
    Visible replacements and other points are emitted in priority order,
    including zero-width points at either boundary. Uncovered text is emitted as
    nonempty spans. Point ranges crossing a window edge are clipped to that
    edge. Raises [Invalid_argument] for invalid offsets. *)
