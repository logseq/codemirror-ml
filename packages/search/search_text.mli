type t
(** Immutable UTF-16 text. Positions are zero-based code-unit offsets. *)

type span = { from : int; to_ : int }
(** An absolute half-open range of code units. *)

val empty : t
val length : t -> int
val get : t -> int -> int

val slice : t -> from:int -> to_:int -> t
(** A half-open view. Either boundary may split a surrogate pair. Raises
    [Invalid_argument] for out-of-bounds or inverted ranges. *)

val concat : t list -> t
val equal : t -> t -> bool

val of_code_units : int array -> t
(** Copies the array. Each element must be in [0x0000, 0xFFFF], including
    isolated surrogates. Raises [Invalid_argument] for an invalid code unit. *)

val to_code_units : t -> int array

val of_utf16 : Codemirror_ml_state.Utf16.t -> t
val to_utf16 : t -> Codemirror_ml_state.Utf16.t

val of_document : Codemirror_ml_state.Text.t -> t
(** Read a State rope without flattening it. A structural break contributes
    one LF code unit, regardless of the external State line separator. *)

val line_at : t -> int -> span
(** Physical line bounds for a State document. Other sources use LF as the
    delimiter. The position at a line's end still belongs to that line. *)

val of_view : length:int -> get:(int -> int) -> t
(** Exposes an existing immutable document without flattening it. The getter
    must return the same valid UTF-16 code unit on every call with
    [0 <= index && index < length]. Raises [Invalid_argument] if [length] is
    negative. *)
