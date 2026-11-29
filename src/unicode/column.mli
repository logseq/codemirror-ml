(** Logical CodeMirror columns. Offsets are UTF-16 code units and tab sizes are
    positive integers. A grapheme contributes one column, with tabs expanded to
    the next tab stop. *)

val count_column : ?to_:int -> tab_size:int -> Utf16.t -> int
(** Counts clusters beginning before [to_] (by default, the end of the string).
    A tab at the current position advances by exactly one code unit, even if the
    grapheme algorithm would join it with the following text. Raises
    [Invalid_argument] for nonpositive tab sizes or integer overflow. *)

val find_column :
  ?strict:bool -> tab_size:int -> column:int -> Utf16.t -> int option
(** Returns the first reached boundary at or past [column]. Tabs advance to the
    next grapheme boundary in this scan. With [strict = false] (the default),
    missing columns return [Some (Utf16.length text)]. With [strict = true], a
    miss returns [None], corresponding to upstream [-1]. Raises
    [Invalid_argument] for nonpositive tab sizes. *)
