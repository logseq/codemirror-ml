(** The shared lossless UTF-16 type, with convenience constructors for State. *)

type t = Codemirror_unicode.Utf16.t

val empty : t

val of_utf8 : string -> t
(** Raises [Invalid_argument] for an invalid UTF-8 byte sequence. *)

val to_utf8 : t -> string
(** Raises [Invalid_argument] for a string containing an unpaired surrogate. *)

val of_code_units : int array -> t
(** Raises [Invalid_argument] if an array element falls outside [0x0000] through [0xFFFF]. *)

val of_utf8_result : string -> (t, Codemirror_unicode.Utf16.utf8_error) result
val of_utf8_lines_result : string -> (t list, Codemirror_unicode.Utf16.utf8_error) result
val to_utf8_result : t -> (string, Codemirror_unicode.Utf16.utf16_error) result
val utf8_length_result : t -> (int, Codemirror_unicode.Utf16.utf16_error) result
val write_utf8_result : bytes -> int -> t -> (int, Codemirror_unicode.Utf16.utf16_error) result
val of_code_units_result : int array -> (t, Codemirror_unicode.Utf16.code_unit_error) result
val to_code_units : t -> int array
val get : t -> int -> int
val length : t -> int
val sub : t -> int -> int -> t
val compact : t -> t
(** Copies a partial view to independent storage. A sequence already covering
    its full backing is returned unchanged. *)

val append : t -> t -> t
val concat : t list -> t
val equal : t -> t -> bool
val code_point_at : t -> int -> int option
val from_code_point : int -> t
val code_point_size : int -> int
