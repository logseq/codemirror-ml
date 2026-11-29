(** Shared diff and transaction proposal rules from
    [@codemirror/view/src/domchange.ts]. All document coordinates are zero-based
    UTF-16 code-unit offsets. *)

type text

val of_code_units : int array -> text
(** Copies the input and rejects values outside 0..0xffff. Surrogates are valid
    units. *)

val to_code_units : text -> int array

type bounds = Input.bounds = { from_ : int; to_ : int }
type range = Input.range = { anchor : int; head : int }
type edit = { replaced : bounds; inserted : text }
type preference = Start | End
type difference = { from_ : int; old_to : int; new_to : int }

val find_diff :
  old_text:text ->
  new_text:text ->
  preferred_pos:int ->
  preference ->
  difference option
(** Finds the minimal single replacement, using the preferred position and side
    to resolve ambiguous repeated text as in CodeMirror's [findDiff]. *)

val detect_edit :
  region_start:int ->
  old_text:text ->
  new_text:text ->
  main:range ->
  type_over:bool ->
  preference ->
  edit option
(** Detects a normalized replacement in a region read from the host. The
    selection takes precedence when the prefix and suffix outside it match.
    [type_over] allows an explicit replacement even if the text is unchanged. *)

type document = {
  length : int;
  slice : from_:int -> to_:int -> text;
  line_at : int -> bounds;
}

type range_edit = { edit : edit; selection_after : range option }
(** A missing selection means map the original range through the change. An
    explicit selection is expressed in coordinates after this range's edit. *)

type edit_plan =
  | Ignore_read_only
  | Single of range_edit
  | Atomic_insert of { edit : edit; cursor_after : int }
  | Replace_selection of text
  | Change_by_range of range_edit option array
      (** [Atomic_insert] places the cursor with negative association.
          [Replace_selection] uses the state core's normal replace-selection
          rule. [Change_by_range] is indexed by the original ranges. [None]
          leaves that range to state-core mapping. The caller combines per-range
          edits and maps their selections through one another, as with upstream
          [changeByRange]. *)

val plan_edit :
  Input.t ->
  document:document ->
  read_only:bool ->
  ranges:range array ->
  main_index:int ->
  new_main:range option ->
  composition_span_after:bounds option ->
  atomic_boundary:int option ->
  edit ->
  edit_plan
(** The adapter supplies any composition node span in post-edit coordinates, and
    the position reached by skipping an adjacent atomic range. When the span is
    absent, composition cannot fan out within the main cursor's line. Supply a
    valid ordered editor selection and a replacement in the document. *)
