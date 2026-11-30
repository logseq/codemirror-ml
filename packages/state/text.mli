(** Immutable CodeMirror documents with UTF-16 code-unit positions. Structural
    line breaks occupy one position regardless of the separator used to render
    the document. Local edits share untouched subtrees and the untouched
    chunks of long lines. Rendering a long line as [Utf16.t] can materialize
    its contents. *)

type t

type line_bounds = private { from : int; to_ : int; number : int }
(** UTF-16 bounds of one logical line, excluding its structural break.
    [number] is one-based. *)

type line = { from : int; to_ : int; number : int; text : Utf16.t }

val empty : t
val length : t -> int
val lines : t -> int

val children : t -> t list option
(** Branch children in document order. A leaf has no children. *)

val of_lines : Utf16.t list -> t
(** Build a document from at least one physical line. The contents of each line
    are used verbatim. An empty list raises [Invalid_argument]. *)

val to_lines : t -> Utf16.t list
val to_json : t -> Utf16.t list
(** The upstream JSON representation is an array of physical lines. *)

val of_string : ?line_separator:Utf16.t -> Utf16.t -> t
(** Split a string as CodeMirror state does. A nonempty separator is matched
    literally. Otherwise split on CRLF, CR, and LF. *)

val of_utf8 : string -> (t, Codemirror_unicode.Utf16.utf8_error) result
(** Decode UTF-8 directly into independently owned line storage using the
    default CRLF/CR/LF splitting rules. This avoids a temporary whole-document
    UTF-16 backing on large-document load paths. *)

val line : t -> int -> line
(** Look up a 1-based line number. An invalid number raises [Invalid_argument]. *)

val line_at : t -> int -> line
(** Look up the line containing a code-unit position. A position at a break
    belongs to the previous line. A position outside the document raises
    [Invalid_argument]. *)

val line_bounds : t -> int -> line_bounds
(** Like [line], without reading or materializing line contents. *)

val line_bounds_at : t -> int -> line_bounds
(** Like [line_at], without reading or materializing line contents.
    The position equal to the document length belongs to the last line. *)

val line_length : line -> int

val chunk_at : t -> int -> int * Utf16.t
(** Return the start and backing text of the contiguous chunk containing a
    valid code-unit index. A structural line break is a single LF chunk.
    The returned string shares storage with the document and may cover only
    part of a logical line. *)

val replace : t -> from:int -> to_:int -> t -> t
val append : t -> t -> t
val slice : t -> from:int -> ?to_:int -> unit -> t
val slice_string :
  t -> ?from:int -> ?to_:int -> ?line_separator:Utf16.t -> unit -> Utf16.t
(** [replace], [slice], and [slice_string] clip their endpoints to the document.
    A reversed interval ends at its clipped start. [slice_string] uses LF by
    default. An explicit separator replaces only structural breaks. *)

val to_string : t -> Utf16.t
(** Render the whole document with LF at structural breaks. *)

val to_utf8 : t -> (string, Codemirror_unicode.Utf16.utf16_error) result
(** Encode the complete document as UTF-8 with LF at structural breaks,
    without materializing per-line intermediate strings. *)

val equal : t -> t -> bool

type direction = Forward | Backward

module Cursor : sig
  type t

  val next : ?skip:int -> t -> t
  (** Advance this cursor in place and return it. A positive skip advances in
      the traversal direction. A negative skip rewinds before advancing. *)

  val value : t -> Utf16.t
  val done_ : t -> bool
  val line_break : t -> bool

  val to_seq : t -> Utf16.t Seq.t
  (** A one-shot sequence starting at the cursor's next item. *)
end

val iter : ?direction:direction -> t -> Cursor.t
(** Yield nonempty text segments and standalone LF break tokens. Backward
    traversal preserves the code-unit order within each segment. *)

val iter_range : t -> from:int -> ?to_:int -> unit -> Cursor.t
(** Iterate over a range (backwards if [from > to_]), trimming partial items. *)

val iter_lines : t -> ?from:int -> ?to_:int -> unit -> Cursor.t
(** Yield physical lines with no break tokens, including empty lines. Any
    bounds are 1-based line numbers, with an exclusive end. As upstream, the
    end is ignored when the start is omitted. *)

val to_seq : t -> Utf16.t Seq.t
(** Iterate the document forwards. Each new traversal starts at the beginning. *)
