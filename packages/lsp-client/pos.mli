(** LSP positions and CodeMirror document offsets. All offsets and columns count
    UTF-16 code units. *)

type t = { line : int; character : int }
(** A zero-based line and column. *)

type 'doc document = {
  lines : 'doc -> int;
      (** The number of lines. Even an empty document has one line. *)
  line_at : 'doc -> int -> (int * int) option;
      (** The zero-based line index and UTF-16 start at an offset, or [None] for
          an offset outside the document. End of document is a valid offset. A
          line separator belongs to the preceding line. *)
  line : 'doc -> int -> (int * int) option;
      (** The UTF-16 start and length (excluding the separator) of a zero-based
          line, or [None] for an invalid line index. *)
}
(** Supply these callbacks directly from the editor's document index. Line
    starts are nonnegative and each line end is representable as an [int]. *)

val to_position : 'doc document -> 'doc -> int -> t option
(** [to_position index doc offset] returns [None] for an invalid offset. *)

val from_position : 'doc document -> 'doc -> t -> int option
(** Adds the column to the line start without checking the column against the
    line length. Returns [None] for an invalid line or an unrepresentable sum.
*)

val from_position_checked : 'doc document -> 'doc -> t -> int option
(** Returns [None] for an invalid line or a column outside zero through the line
    length, inclusive. *)

module Snapshot : sig
  type t
  (** An immutable, standalone snapshot. Construction takes linear time in the
      input size and builds a reusable line index. Line lookup takes constant
      time and offset lookup takes logarithmic time in the line count. *)

  val of_utf16 : int array -> (t, string) result
  (** Copies UTF-16 code units, including lone surrogates. Only LF separates
      lines. Normalize CRLF in the editor adapter when needed. Returns an error
      for values outside [0x0000] through [0xFFFF]. *)

  val of_utf8 : string -> (t, string) result
  (** Decodes a UTF-8 byte string. Returns an error for malformed UTF-8. Only LF
      separates lines, as in [of_utf16]. *)

  val length : t -> int
  (** Total UTF-16 length, including separators. *)

  val document : t document
end
