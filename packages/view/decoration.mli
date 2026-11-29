(** Backend-neutral CodeMirror decorations over UTF-16 document offsets. *)

module Widget : sig
  type t

  val create : ?estimated_height:float -> ?line_breaks:int -> unit -> t
  (** Create a widget with its own identity. The default estimated height of
      [-1.] means unknown. The default inline line-break count is zero. *)

  val estimated_height : t -> float
  val line_breaks : t -> int
  val attributes : t -> View_attributes.t option
  (** Attributes for the default noneditable host element, when provided by
      the widget family. *)
  val text : t -> Codemirror_ml_state.Utf16.t option
  (** Text content of the default noneditable host element. *)

  val text_widget : attributes:View_attributes.t -> Codemirror_ml_state.Utf16.t -> t
  (** A noneditable single-line text widget. *)
  val equal : t -> t -> bool

  val same_family : t -> t -> bool
  (** Whether [update] may reuse one widget's host node for the other. A widget
      created outside a family is compatible only with itself. *)

  (** Each application defines a widget family. Equality by content and typed
      extraction are confined to widgets of that family. A renderer can use
      [content] to recover its own widget description. *)
  module Make
      (Content : sig
        type t

        val equal : t -> t -> bool
      end)
      () : sig
    val create :
      ?estimated_height:float -> ?line_breaks:int ->
      ?attributes:View_attributes.t -> ?text:Codemirror_ml_state.Utf16.t ->
      Content.t -> t
    (** Supply the same attributes and text for equal widget-family contents. *)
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

val map : set -> Codemirror_ml_state.Change_desc.t -> set

val replace_within : set -> from:int -> to_:int -> range list -> set
(** Remove ranges contained in [[from, to_]] and insert the supplied sorted
    ranges, preserving untouched portions of the index. *)

val filter : ?filter_from:int -> ?filter_to:int -> (int -> int -> t -> bool) -> set -> set
(** Retain decorations for which the predicate succeeds. An optional window
    limits filtering to decorations touching that window. *)

val join : set list -> set
(** Combine sources at the same rendering precedence, as used for outer
    decorations. *)

val indexed_ranges : set -> t Codemirror_ml_state.Range_set.t
(** The shared persistent index, with point values already tagged for
    point-restricted range-set sweeps. *)

val iter_render_spans :
  set list ->
  from:int ->
  to_:int ->
  span:(from:int -> to_:int -> marks:t list -> open_start:int -> unit) ->
  point:
    (from:int ->
    to_:int ->
    t ->
    marks:t list ->
    open_start:int ->
    rank:int ->
    unit) ->
  int
(** Sweep the indexed ranges of a visible interval. The input sets run from
    highest to lowest precedence. Marks run from innermost to outermost.
    [open_start] counts ranges open at the start of the span, and [rank]
    identifies a point's source set. Return the open count at the end. *)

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
