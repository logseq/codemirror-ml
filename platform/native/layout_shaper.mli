(** Injectable font metrics and line shaping for native geometry. *)

type cluster = {
  from : int;
  to_ : int;
  advance : float;
  direction : Geometry.direction;
}
(** A cluster covers a half-open range of line-local UTF-16 offsets. Its
    advance is in logical pixels and may be zero for invisible controls. *)

type row = { from : int; to_ : int; advance : float; clusters : cluster array }
(** Rows are in logical line order. Each row covers a half-open range of
    line-local UTF-16 offsets. Its clusters are in physical left-to-right
    order in either paragraph direction. The row advance excludes [first_x]. *)

type t = {
  metrics : Geometry.font_metrics;
  shape :
    direction:Geometry.direction ->
    tab_size:int ->
    wrap_width:float option ->
    first_x:float ->
    Codemirror_unicode.Utf16.t ->
    row array;
}
(** Shape one logical line, excluding the line terminator. [first_x] is the
    width already occupied at the leading edge of the first row. Later rows
    start at zero. [wrap_width] is the total width available per row, or [None]
    for an unwrapped line. Even an empty line has a row. *)

val monospace : advance:float -> line_height:float -> t
(** Deterministic fixed-cell reference for native layout. Metrics use
    [line_height] for text height with an 80/20 ascent/descent split. Both
    dimensions must be finite and positive. Layout takes a finite nonnegative
    [first_x] and a nonnegative wrap width. A tab size below one uses one cell.

    Uses shared [Codemirror_unicode.Grapheme] breaks directly on UTF-16, so
    an isolated surrogate occupies a cell when it is its own cluster. Emoji,
    wide characters, and other visible clusters also occupy one cell.
    Clusters containing only zero-width format controls have zero advance.
    A tab-leading cluster advances to the next tab stop, measured from the
    leading edge of its row in logical order and including [first_x].

    Wraps greedily at grapheme boundaries. An occupied first row can have
    an empty text range when its first cluster does not fit. An oversized
    cluster can overflow a fresh row. The shared CodeMirror bidi order is
    computed for the whole line and restricted to each row; a cluster takes
    the direction and order of its first code unit. Lines exceeding the
    shared bidi limit use logical left-to-right order.

    Platform font engines can supply their own metrics and shaping through
    [t] for proportional fonts, glyph shaping, or browser-style line breaks. *)
