(** Line-local bidirectional ordering and visual grapheme motion. All span and
    isolate offsets are relative to the start of the line, in UTF-16 units. *)

type direction = Ltr | Rtl
type span = { from : int; to_ : int; level : int }

type isolate = {
  from : int;
  to_ : int;
  direction : direction;
  inner : isolate list;
}

type isolate_direction = Explicit of direction | Auto

val direction_of_span : span -> direction
val span_side : span -> end_:bool -> direction -> int

val find_span : span array -> index:int -> level:int option -> assoc:int -> int
(** Prefer a matching level, then the associated side (or the lowest level for
    association zero). Raises [Invalid_argument] outside the order. *)

val max_bidi_line : int
(** The EditorView limit above which callers use [trivial_order]. *)

val trivial_order : int -> span array

val compute_order :
  Codemirror_ml_state.Utf16.t -> direction -> isolate list -> span array
(** Spans in visual order from the base direction's leading edge. Sibling
    isolates must be sorted and nonoverlapping, and each nonempty nested isolate
    must be contained in its parent. *)

val isolates_equal : isolate list -> isolate list -> bool

val auto_direction :
  Codemirror_ml_state.Utf16.t -> from:int -> to_:int -> direction option
(** The first strong type in the indicated slice, using CodeMirror's table. *)

val isolates_of_spans :
  Codemirror_ml_state.Text.line ->
  iter:
    ((from:int -> to_:int -> isolate_direction list -> open_count:int -> unit) ->
    unit) ->
  isolate list
(** Reconstruct isolates from an ordered sweep over absolute document offsets
    clipped to this line. Give active ranges in inner-to-outer order and the
    open count at each span's start, as in [Range_set.spans]. Auto direction
    scans the whole isolate, excluding its children. *)

val move_visually :
  Codemirror_ml_state.Text.line ->
  span array ->
  direction ->
  start:Codemirror_ml_state.Selection_range.t ->
  forward:bool ->
  (Codemirror_ml_state.Selection_range.t * Codemirror_ml_state.Utf16.t) option
(** Move one visual grapheme, returning the cursor and crossed text together.
    Return [None] when motion leaves the line. *)
