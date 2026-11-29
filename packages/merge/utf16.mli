type t = Codemirror_ml_state.Utf16.t
(** Immutable UTF-16 code-unit input for the diff engine, shared with State. *)

val of_utf8 : string -> t
(** Decode a well-formed UTF-8 string. Raises [Invalid_argument] on malformed
    UTF-8. Use [of_units] for JavaScript strings containing lone surrogates. *)

val of_units : int array -> t
(** Copy the supplied code units. Every unit must be in [0x0000..0xffff]. *)

val length : t -> int
val get : t -> int -> int

val sub : t -> start:int -> length:int -> t
(** Take a checked, constant-time slice. *)

val to_units : t -> int array
