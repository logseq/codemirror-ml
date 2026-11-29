(** Backend-neutral rules for normalized composition and text input. All
    document coordinates are zero-based UTF-16 code-unit offsets. *)

type text

val of_code_units : int array -> text
(** Copies the input and rejects values outside 0..0xffff. Surrogates are valid
    units. *)

val to_code_units : text -> int array

type bounds = { from_ : int; to_ : int }
type range = { anchor : int; head : int }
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

type t

val initial : t
val started : t -> bool
val composing : t -> bool

type flush_timing = Microtask | Next_frame

type directive =
  | Delete_selection of bounds list
  | Flush_changes of flush_timing
  | Refresh_composition_view of { delay_ms : int }

type event =
  | Begin_or_update of {
      read_only : bool;
      selection : range list;
      main_spans_line_blocks : bool;
    }
  | End_observed of {
      now_ms : float;
      pending_changes : bool;
      android_chrome : bool;
    }
  | End_direct
  | Abandon
  | Record_change

val reduce : t -> event -> t * directive list
(** [Record_change] records a normalized edit reaching default/input-handler
    dispatch, before any handler takes ownership. Clock readings share an epoch.
    Dispatch [Delete_selection] as an [input] user event. Coalesce [Next_frame]
    flushes. Execute delayed refresh only while idle and the host still shows
    composition. *)

type key_route = Dispatch | Ignore_for_composition

val route_key :
  t -> now_ms:float -> safari_desktop:bool -> synthetic:bool -> t * key_route
(** For keyboard events. Desktop Safari swallows one real event within 100 ms of
    observed composition end. The adapter supplies its platform facts. *)

type origin = Type | Compose_start | Compose

val user_event : origin -> string

val classify_default_insert : t -> now_ms:float -> t * origin
(** Call once when evaluating the default transaction. A custom input handler
    may take ownership without evaluating it. *)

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
  t ->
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
