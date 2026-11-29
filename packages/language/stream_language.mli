(** The portable StreamLanguage driver for a complete CodeMirror document. *)

module State = Codemirror_ml_state
module Parser = Codemirror_ml_streamparser.Stream_parser

type metadata = State.Editor_state.Language_data.value list
type 'state t
type 'state parsed
type token = { from : int; to_ : int; style : string }
type range = { from : int; to_ : int }
type error = Failed_to_advance of { position : int } | Invalid_ranges

val define : ('state, metadata) Parser.t -> 'state t
val name : 'state t -> string
val allows_nesting : 'state t -> bool

val parse :
  ?tab_size:int ->
  ?unit_width:int ->
  'state t ->
  State.Text.t ->
  ('state parsed, error) result
(** Parse directly, without EditorState. The default tab size and stream
    indentation unit are four and two respectively. In the absence of an
    explicit unit width, initial tokenizer state receives four. *)

val parse_ranges :
  ?tab_size:int ->
  ?unit_width:int ->
  'state t ->
  State.Text.t ->
  range list ->
  (token Seq.t, error) result
(** Parse ordered, non-overlapping ranges. Text between ranges is invisible
    to the tokenizer. Offsets stay in the original document, so a token may
    span a gap. An empty list or an out-of-bounds range is invalid. *)

val extension : 'state t -> State.Extension.t
(** Install the parser and its language data. Among multiple stream languages,
    the first in precedence order is active. *)

val set_viewport : range State.State_effect.key
(** Update the visible range in the new document's coordinates. Subsequent
    parsing stops at the viewport's last line and may skip distant input before
    the viewport. The initial viewport covers up to 3,000 code units, and its
    final line is parsed in full. Out-of-bounds ranges are ignored. *)

val data : 'state t -> (metadata, metadata list) State.Facet.t
(** Additional language data contributions precede the parser's defaults. *)

val parsed :
  'state t ->
  State.Editor_state.t ->
  ('state parsed, error) result option
(** [None] when the language is inactive. A successful parse shares reusable
    prefix chunks with states derived through EditorState transactions. *)

val tokens : 'state parsed -> token Seq.t
(** UTF-16 spans in document order carrying the tokenizer's raw style names.
    Empty styles produce no span. The Lezer tag table is a separate layer. *)

val indent :
  ?override_indentation:(int -> int option) ->
  'state parsed ->
  int ->
  (int option, error) result
(** Compute indentation at a position using a copy of a preceding tokenizer
    checkpoint. The override, when provided, receives each replayed line's
    start offset. Positions must be inside the parsed document. *)
