(** Shared diff and transaction proposal rules from
    [@codemirror/view/src/domchange.ts]. All document coordinates are zero-based
    UTF-16 code-unit offsets. *)

type text = Codemirror_ml_state.Utf16.t

val of_code_units : int array -> text
(** Copies the input and rejects values outside 0..0xffff. Surrogates are valid
    units. *)

val to_code_units : text -> int array

type bounds = Input.bounds = { from_ : int; to_ : int }
type range = Codemirror_ml_state.Selection_range.t
type edit = { replaced : bounds; inserted : Codemirror_ml_state.Text.t }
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
  ?line_separator:Codemirror_ml_state.Utf16.t ->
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

val line_break_placeholder : text
(** The host represents each structural break in a DOM read by U+FFFF. *)

val detect_state_edit :
  Codemirror_ml_state.Editor_state.t ->
  from:int ->
  to_:int ->
  new_text:text ->
  type_over:bool ->
  preference ->
  edit option
(** Compare one affected region in the State snapshot with a normalized host
    buffer. [End] biases toward Backspace or Android-style deletion. *)

type document = {
  length : int;
  slice : from_:int -> to_:int -> text;
  line_at : int -> bounds;
  line_separator : Codemirror_ml_state.Utf16.t option;
}

type range_edit = { edit : edit; selection_after : range option }
(** A missing selection means map the original range through the change. An
    explicit selection is expressed in coordinates after this range's edit. *)

type edit_plan =
  | Ignore_read_only
  | Single of range_edit
  | Atomic_insert of { edit : edit; cursor_after : int }
  | Replace_selection of Codemirror_ml_state.Text.t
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

val apply_edit :
  ?handle:(edit -> default:(unit -> Codemirror_ml_state.Transaction.t) -> bool) ->
  ?update_input:(Input.t -> unit) ->
  Input.t ->
  state:Codemirror_ml_state.Editor_state.t ->
  now_ms:float ->
  new_main:range option ->
  composition_span_after:bounds option ->
  atomic_boundary:int option ->
  edit ->
  Input.t * Codemirror_ml_state.Transaction.t option
(** Build a typed transaction for a normalized edit. A host handler returning
    [true] takes responsibility for dispatch. The handler can synchronously
    consult the memoized [default] transaction. Record composition progress
    before invoking the handler and classify the event when [default] is first
    evaluated. [update_input] publishes the input tracker at these two points.
*)

type selection_origin = Keyboard | Pointer

val selection_transaction :
  ?skip_pointer_atoms:
    (Codemirror_ml_state.Editor_selection.t ->
    Codemirror_ml_state.Editor_selection.t) ->
  Codemirror_ml_state.Editor_state.t ->
  has_focus:bool ->
  editable:bool ->
  recent_origin:selection_origin option ->
  Codemirror_ml_state.Editor_selection.t ->
  Codemirror_ml_state.Transaction.t option
(** Convert a selection-only observation. The host supplies the selection origin
    if recorded within the upstream 50 ms window, and may supply the pointer
    selection's atomic-range adjustment. *)
