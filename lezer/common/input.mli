(** Parser access to document text in UTF-16 code-unit coordinates. *)

module Text : sig
  type t = Codemirror_unicode.Utf16.t
  (** An immutable sequence of UTF-16 code units. A slice can contain either
      half of a surrogate pair or an isolated surrogate. *)

  val of_code_units : int array -> t
  (** Copies an array of code units. This is the lossless boundary for
      JavaScript strings read with [charCodeAt]. Raises [Invalid_argument] for
      units outside 0 to 0xFFFF. *)

  val to_code_units : t -> int array
  (** Returns a fresh array of code units. *)

  val of_utf8 : string -> t
  (** Decodes a byte string as UTF-8. Raises [Invalid_argument] for malformed
      UTF-8, including surrogate encodings. *)

  val of_wtf8 : string -> t
  (** Decodes a byte string as UTF-8 with additional support for surrogate code
      points. Raises [Invalid_argument] for malformed byte sequences. *)

  val to_wtf8 : t -> string
  (** Encodes Unicode scalars as UTF-8 and unpaired surrogates as three-byte
      sequences. A well-formed UTF-16 sequence encodes as standard UTF-8. *)

  val length : t -> int

  val get : t -> int -> int
  (** Returns the code unit at the given position. Raises [Invalid_argument]
      when the position is outside the text. *)

  val slice : t -> from:int -> to_:int -> t
  (** A half-open slice with JavaScript string slice semantics. Negative
      positions count from the end, endpoints are clamped, and reversed ranges
      give empty text. *)
end

type t

val create :
  length:int ->
  line_chunks:bool ->
  chunk:(from:int -> Text.t) ->
  read:(from:int -> to_:int -> Text.t) ->
  t
(** Adapts a document. Length and positions count UTF-16 code units. [chunk]
    starts at the requested position and returns nonempty text before EOF. When
    [line_chunks] is true, a chunk is either a single line break or the text up
    to the next line break. [read] returns the requested slice. *)

val of_text : Text.t -> t
(** Uses the text suffix for [chunk] and reports [line_chunks] as false. *)

val length : t -> int
val line_chunks : t -> bool
val chunk : t -> from:int -> Text.t
val read : t -> from:int -> to_:int -> Text.t
