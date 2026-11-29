(** Rectangular mouse selection and crosshair behavior from CodeMirror View. *)

type utf16_pos = int
type utf16_offset = int
type line_number = int

type line = {
  number : line_number;
  from : utf16_pos;
  length : int;
  code_unit_at : utf16_offset -> int;
  next_cluster_break : utf16_offset -> utf16_offset;
}
(** The one-based line number, zero-based document start and UTF-16 length.
    Both callbacks take line-relative UTF-16 offsets strictly below [length].
    [next_cluster_break] must advance to the next CodeMirror cluster boundary
    at or before [length]. *)

type document = {
  line_at : utf16_pos -> line;
  line : line_number -> line;
  tab_size : int;
}
(** A document snapshot with a positive tab size. *)

type pointer = { x : float; y : float }

type geometry = {
  position_at : pointer -> utf16_pos option;
  viewport_start_x : unit -> float option;
  default_character_width : float;
}
(** [position_at] is an imprecise hit test and should return an estimated
    position when exact layout is unavailable. [viewport_start_x] measures
    the left edge of the caret rectangle at the start of the viewport, in
    the same coordinate space as [pointer]. It can return [None]. *)

type point
type raw_range = { anchor : utf16_pos; head : utf16_pos }

val point_at : document -> geometry -> pointer -> point option

val rectangle_for : document -> point -> point -> raw_range list
(** Project two points from the given document snapshot onto logical rows.
    The raw-offset fallback can omit rows or return positions beyond the
    document. Pass the result through the ordinary selection constructor and
    transaction validation at the state boundary. *)

type modifier = Alt | Control | Shift | Meta
type modifiers = { alt : bool; control : bool; shift : bool; meta : bool }
type mouse_down = { pointer : pointer; button : int; modifiers : modifiers }

type platform = Mac | Other

val default_click_adds_range : platform -> modifiers -> bool
(** The host can override this default and also checks whether the state
    allows multiple selections. *)

type 'selection drag

val begin_drag :
  ?event_filter:(mouse_down -> bool) ->
  document:document ->
  geometry:geometry ->
  selection:'selection ->
  mouse_down ->
  'selection drag option
(** Captures the hit and the current selection. The default filter accepts
    Alt with primary mouse button (0). A supplied filter replaces it. *)

type ('selection, 'change) change_mapping = {
  map_pos_before : 'change -> utf16_pos -> utf16_pos;
  map_selection : 'change -> 'selection -> 'selection;
}

val rebase_drag :
  before:document ->
  after:document ->
  mapping:('selection, 'change) change_mapping ->
  change:'change ->
  'selection drag ->
  'selection drag
(** Call on a document change. Maps the old anchor line start with before
    association, retains the anchor column, limits its offset to the new
    line length, and maps the saved selection. *)

val drag_selection :
  document:document ->
  geometry:geometry ->
  create_selection:(raw_range list -> append:'selection option -> 'selection) ->
  multiple:bool ->
  'selection drag ->
  pointer ->
  'selection
(** Returns the saved selection if there is no hit or no projected ranges.
    Otherwise the state adapter must normalize the projected ranges, followed
    by [append]'s ranges if supplied, with the first projected range as main
    before normalization. [multiple] is the host's mouse-down gesture decision.
    Shift extension has no effect on this selection style. *)

type key_event = { key_code : int; held : modifiers }
type crosshair_event = Key_down of key_event | Key_up of key_event | Mouse_move of modifiers
type crosshair

val crosshair : ?key:modifier -> unit -> crosshair
val crosshair_is_down : crosshair -> bool

val update_crosshair : crosshair -> crosshair_event -> crosshair option
(** [Some] reports a visibility change. UI adapters apply their content
    cursor style on that transition. Keyboard adapters use View's key codes
    (Alt 18, Control 17, Shift 16, Meta 91) or pass modifier flags. *)
