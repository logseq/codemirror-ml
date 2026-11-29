(** A JavaScript string viewed as UTF-16 code units, including unpaired
    surrogates. These conversions do not transcode the string. *)

type t
type error = Invalid_code_unit of { index : int; value : int }

val of_js_string : Js.String.t -> t
val to_js_string : t -> Js.String.t

val decode_utf8 : string -> Js.String.t
(** Decode portable OCaml UTF-8 bytes for a browser API. Invalid UTF-8 sequences
    are replaced with U+FFFD. *)

val empty : t
val length : t -> int
val get : t -> int -> int
val sub : t -> int -> int -> t
(** [get] and [sub] raise [Invalid_argument] for invalid bounds. *)

val of_code_units : int array -> (t, error) result
val to_code_units : t -> int array
