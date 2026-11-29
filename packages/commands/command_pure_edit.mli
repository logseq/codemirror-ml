(* Adapted from CodeMirror @codemirror/commands 6.11.2 at
   2d2511920a7201ba65e3a9d86e5bd941aef8dc25 (MIT, see LICENSE). *)

(** All offsets and lengths count UTF-16 code units. Spans are half-open.
    Lines are one-based and each logical line break occupies one document
    position, independently of the configured external separator. *)
type span = { from : int; to_ : int }
type line = { number : int; line_span : span }
type direction = Backward | Forward
type association = Before | Neutral | After
type range = { anchor : int; head : int; assoc : association }
type category = Space | Word | Other
type line_block = { block_span : span; ranges : range list }
type 'text change = { span : span; insert : 'text }

type 'text range_edit = {
  changes : 'text change list;
  selection : range option;
      (** New range in the coordinate space after this entry's changes.
          [None] retains the original range and its metadata. *)
}

type 'text move = {
  move_changes : 'text change list;
  selection_candidates : range list;
      (** New ranges in the coordinate space after all move changes.
          Upstream includes ranges from moved blocks only. *)
}

type indentation_error = Invalid_tab_size | Invalid_indent_unit
type simulated_break = { pos : int; double : bool }
type indentation_service =
  line:line -> previous:(line_start:int -> int option) -> int option

type group_services = {
  cluster_break : line:line -> pos:int -> direction -> int;
      (** Return the next strictly directional boundary on the specified
          line. The planner handles crossing line breaks. *)
  categorize : at:int -> span -> category;
      (** Categorize a cluster with the rules at the original cursor [at]. *)
  skip_atomic : pos:int -> direction -> int;
      (** The view can expand a position strictly inside atomic ranges
          toward the specified boundary. For a state-only target return [pos]. *)
}

val is_space : int -> bool
(** Test for an ECMAScript whitespace or line terminator code unit. *)

val is_matching_ascii_pair : int -> int -> bool
(** Test two code units for a pair of parentheses, square brackets, or braces. *)

module type Text = sig
  type t

  val length : t -> int
  val line_count : t -> int
  val line : t -> int -> line

  (** Find the line containing a position. A position at a line's end belongs
      to that line. The following line starts one code unit later. *)
  val line_at : t -> int -> line

  val code_unit : t -> int -> int
  val slice : t -> span -> t

  (** Preserve every input code unit, including isolated surrogates. *)
  val of_code_units : int array -> t

  val concat : t list -> t
  val empty : t

  (** One logical document break with length one. *)
  val line_break : t
end

(** Planners work against the original document. Provide valid, sorted and
    normalized editor ranges for list-based operations. Apply read-only and
    dispatch semantics at the command boundary. Use the state layer's
    [changeByRange] semantics to combine per-range plans before dispatch. *)
module Make (Text : Text) : sig
  type indentation

  (** The unit must be nonempty, whitespace, and repeat a single code unit.
      The tab size must be positive. *)
  val indentation :
    tab_size:int -> unit:Text.t -> (indentation, indentation_error) result

  (** Collect contiguous selected lines. A nonempty selection ending at the
      start of a line excludes that line. Spans exclude the final line break. *)
  val selected_line_blocks : Text.t -> range list -> line_block list

  val delete_trailing_whitespace : Text.t -> Text.t change list

  (** Return one plan per original range, processing each line at most once. *)
  val indent_more : indentation -> Text.t -> range list -> Text.t range_edit list
  val indent_less : indentation -> Text.t -> range list -> Text.t range_edit list
  val indent_selection :
    indentation -> indentation_service -> Text.t -> range list -> Text.t range_edit list

  val insert_newline_keep_indent : Text.t -> range -> Text.t range_edit

  (** [matching_brackets] supplies the gap inside syntax-matched brackets
      on the cursor's line. Adjacent ASCII (), [] and {} are recognized
      directly. [indent_at_break] returns the language's indentation column
      for the simulated break. [None] carries over the line's indentation.
      With [at_line_end], insert a blank line after the last selected line. *)
  val newline_and_indent :
    indentation ->
    at_line_end:bool ->
    matching_brackets:(pos:int -> span option) ->
    indent_at_break:(simulated_break -> int option) ->
    Text.t -> range -> Text.t range_edit

  (** [Some direction] indicates that a cursor requested a positional delete
      before atomic expansion, to derive the transaction's user event. *)
  val delete_group :
    group_services -> direction -> Text.t -> range ->
    Text.t range_edit * direction option

  (** Return no plan when every selected block is at the requested edge. Pass
      the candidates and the original main index to state selection creation
      to follow the upstream move-line command. *)
  val move_lines : direction -> Text.t -> range list -> Text.t move option
end
