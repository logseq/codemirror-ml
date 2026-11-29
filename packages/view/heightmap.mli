(** Sparse, persistent vertical layout for UTF-16 document offsets. *)

module Document : sig
  type t
  type line = { from : int; to_ : int; number : int }

  (** An adapter for a persistent text document. [line_at] must accept every
      position in [0, length], including EOF. A newline's position belongs to
      the preceding line. [line] takes a one-based line number. *)
  module type Source = sig
    type t

    val length : t -> int
    val line_at : t -> int -> line
    val line : t -> int -> line
  end

  val of_source : (module Source with type t = 'a) -> 'a -> t

  val of_line_lengths : int list -> t
  (** Construct line geometry directly, with one code unit between lines.
      Requires at least one nonnegative UTF-16 line length. This copies the full
      line table. Use [of_source] with persistent text for editor edits. *)

  val length : t -> int
end

type oracle

val oracle :
  ?line_wrapping:bool ->
  ?line_height:float ->
  ?line_length:float ->
  Document.t ->
  oracle
(** Supply the renderer's line height and estimated wrap length, defaulting to
    14 pixels and 30 code units respectively. Both must be positive. *)

val line_height : oracle -> float

type block_info = private {
  from : int;
  length : int;
  top : float;
  height : float;
  content : block_content;
}

and block_content =
  | Text of int  (** Number of line breaks introduced by inline widgets. *)
  | Widget_before of Decoration.Widget.t option
  | Widget_after of Decoration.Widget.t option
  | Widget_range of Decoration.Widget.t option
  | Composite of block_info list

val block_end : block_info -> int
val block_bottom : block_info -> float

val map_block_heights : (float -> float) -> block_info -> block_info
(** Map the top and bottom of the block and all composite children through a
    vertical coordinate transform. *)

type measurement = {
  height : float;  (** Total height, including [space_before]. *)
  space_before : float;  (** Leading block space inside the measured height. *)
}

type changed_range = { from_a : int; to_a : int; from_b : int; to_b : int }
type query = By_pos of int | By_height of float
type t

val empty : t
(** Zero-height initial map for use before the document has been laid out. *)

val create : oracle:oracle -> decorations:Decoration.set list -> t
(** Estimate the full document at the supplied metrics. *)

val length : t -> int
val height : t -> float
val size : t -> int
val depth : t -> int

val apply_changes :
  t ->
  old_doc:Document.t ->
  oracle:oracle ->
  decorations:Decoration.set list ->
  changed_range list ->
  t
(** Update in reverse order, keeping unaffected subtrees and measured lines.
    Ranges must be sorted and non-overlapping in both documents. They include
    document changes and changes to height-relevant decorations. The oracle and
    decoration sets refer to the new document, [old_doc] to the current map's
    document. If wrapping metrics change, refresh the layout estimates via
    [measure] with [force:true]. *)

val apply_changes_with_flag :
  t ->
  old_doc:Document.t ->
  oracle:oracle ->
  decorations:Decoration.set list ->
  changed_range list ->
  t * bool
(** Like [apply_changes], with a flag for local height or block shape changes
    even if the document's total height stays the same. *)

val measure :
  t ->
  oracle:oracle ->
  ?force:bool ->
  ?gaps:(int * int) list ->
  from:int ->
  measurement list ->
  t * bool
(** Measurements arrive in block order starting at the start of a rendered line.
    Heights must be finite with [0 <= space_before <= height]. Gaps are omitted
    portions of text that still require estimation. [force] also recomputes text
    and gap estimates with the supplied metrics. Forced refresh visits the
    entire layout tree. Returns the updated map and the per-update height-change
    flag. *)

val block_at : t -> oracle:oracle -> float -> block_info
(** Height queries choose the next block at a shared boundary and the first or
    last block outside the document. Wrapped gaps use estimated geometry. *)

val line_at : t -> oracle:oracle -> query -> block_info
(** A line query joins all blocks on the visual line. *)

val iter_lines :
  t -> oracle:oracle -> from:int -> to_:int -> (block_info -> unit) -> unit
(** Iterate over lines intersecting the inclusive query interval. *)

val to_debug_string : t -> string
(** Diagnostic output matching upstream's leaf and line-break notation. *)
