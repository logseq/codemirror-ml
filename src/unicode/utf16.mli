(** Immutable, lossless UTF-16 code-unit sequences.

    Indices are zero-based code-unit offsets. Unpaired surrogates are ordinary
    code units and can occur in input, slices and intermediate editor states. *)

type t = Packed_utf16.t
type code_unit_error = Invalid_code_unit of { index : int; value : int }
type utf8_error = Malformed_utf8 of { byte_offset : int }
type utf16_error = Unpaired_surrogate of { index : int; code_unit : int }

val empty : t
val length : t -> int
val equal : t -> t -> bool

val index_of : ?from:int -> t -> needle:t -> int option
(** The first matching code-unit index at or after [from] (default zero).
    An empty needle matches at [from]. Raises [Invalid_argument] for a starting
    position outside the sequence. *)

val get : t -> int -> int
(** Constant-time indexed access. Raises [Invalid_argument] outside the
    sequence. *)

val is_ecmascript_whitespace : int -> bool
(** Whether a code unit matches the ECMAScript [\s] character class, including
    line terminators and the byte order mark. *)

val sub : t -> int -> int -> t
(** [sub text start len] returns a constant-time view, sharing backing storage
    with [text]. The view can start or end inside a surrogate pair. Raises
    [Invalid_argument] for an invalid range. *)

val append : t -> t -> t
val concat : t list -> t

val compact : t -> t
(** Copies a partial view's code units into independently owned storage in time
    proportional to its length. Returns a sequence covering its entire backing
    allocation unchanged. *)

val init : int -> (int -> int) -> (t, code_unit_error) result
(** Calls the initializer in ascending index order. Each result must be in
    [0x0000..0xFFFF]. Stops at the first invalid unit. Raises [Invalid_argument]
    for a negative or unrepresentable length. *)

val of_code_units : int array -> (t, code_unit_error) result
(** Copies the array. *)

val to_code_units : t -> int array
(** Returns a fresh array. *)

val of_utf8 : string -> (t, utf8_error) result
(** Decodes well-formed UTF-8, reporting the starting byte of the first
    malformed subsequence, including any UTF-8 encoding of a surrogate. *)

val of_utf8_lines : string -> (t list, utf8_error) result
(** Decode UTF-8 directly into independently owned physical lines, excluding
    structural LF/CRLF/CR separators. The result always contains at least one
    line and matches [Text.of_string] default line splitting. *)

val utf8_length : t -> (int, utf16_error) result
(** Exact UTF-8 byte length, or the first unpaired surrogate. *)

val write_utf8 : bytes -> int -> t -> (int, utf16_error) result
(** Writes UTF-8 at the given byte offset, which must have enough room, and
    returns the next offset. *)

val to_utf8 : t -> (string, utf16_error) result
(** Encodes Unicode scalar values, reporting the first unpaired surrogate
    without replacing it. Use code units for lossless interchange of arbitrary
    UTF-16. *)

val code_point_at : t -> int -> int option
(** Combines a high surrogate followed by a low surrogate within the sequence.
    At every other in-bounds index, returns that single code unit. An
    out-of-bounds index returns [None], corresponding to CodeMirror's [NaN]. *)

val from_code_point : int -> t
(** Packs an integer using CodeMirror's [fromCodePoint] semantics. Surrogates
    are supported. Out-of-range integers undergo the same truncating
    [fromCharCode] and signed 32-bit shift as the upstream function. *)

val code_point_size : int -> int
(** Returns one below [0x10000] and two otherwise. *)
