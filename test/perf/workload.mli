(** Deterministic ASCII inputs. Byte and UTF-16 offsets coincide. *)

val document : seed:int -> line_width:int -> units:int -> string
(** Generate exactly [units] code units. Complete lines have [line_width]
    code units including the newline and start with a repeated CodeMirror
    marker where space permits. *)

type span = { from : int; to_ : int }

val spans : seed:int -> count:int -> length:int -> max_width:int -> span array
(** Generate [count] half-open ranges within [[0, length]]. Widths may be zero.
    Use [max_width:0] to generate point positions, including the end position. *)
