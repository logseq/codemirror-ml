(** Backend-independent cursor movement. Layout-dependent callers can supply
    bidi order and block boundaries obtained from the view. *)

type line_order =
  Codemirror_ml_state.Text.line -> Bidi.direction * Bidi.span array

val move_by_char :
  ?by:(Codemirror_ml_state.Utf16.t -> Codemirror_ml_state.Utf16.t -> bool) ->
  doc:Codemirror_ml_state.Text.t ->
  line_order:line_order ->
  start:Codemirror_ml_state.Selection_range.t ->
  forward:bool ->
  unit ->
  Codemirror_ml_state.Selection_range.t
(** Move over one visual grapheme or line break. A supplied [by] receives the
    initial grapheme and decides which successive graphemes to cross. As in
    CodeMirror, a single motion uses the base direction of its starting line,
    including when the predicate takes it across a physical line break. *)

val move_by_group :
  categorize:
    (Codemirror_ml_state.Utf16.t -> Codemirror_ml_state.Char_category.t) ->
  doc:Codemirror_ml_state.Text.t ->
  line_order:line_order ->
  start:Codemirror_ml_state.Selection_range.t ->
  forward:bool ->
  Codemirror_ml_state.Selection_range.t

val line_boundary :
  from:int -> to_:int -> forward:bool -> Codemirror_ml_state.Selection_range.t
(** Non-wrapping block boundary, including outward cursor association. *)

type atomic_ranges =
  | Atomic_ranges : 'a Codemirror_ml_state.Range_set.t -> atomic_ranges

type bias = Toward_start | Nearest | Toward_end

val skip_atomic_ranges : atomic_ranges list -> pos:int -> bias:bias -> int

val skip_atoms_for_selection :
  atomic_ranges list ->
  Codemirror_ml_state.Editor_selection.t ->
  Codemirror_ml_state.Editor_selection.t

val skip_atoms :
  atomic_ranges list ->
  old_pos:Codemirror_ml_state.Selection_range.t ->
  Codemirror_ml_state.Selection_range.t ->
  Codemirror_ml_state.Selection_range.t
