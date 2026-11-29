(** Backend-neutral default pointer selection. Document positions are zero-based
    UTF-16 offsets. Screen coordinates are in host pixels in a single frame of
    reference. *)

type association = Before | Neutral | After

type range = {
  anchor : int;
  head : int;
  assoc : association;
  undirectional : bool;
  bidi_level : int option;
  goal_column : float option;
}

val range : ?assoc:association -> int -> int -> range
(** Build a directed range. A missing or neutral association on a nonempty range
    is resolved toward the inside of the range at the head. *)

type selection = private { ranges : range list; main_index : int }
type selection_error = Empty_selection | Invalid_main_index

val make_selection :
  main_index:int -> range list -> (selection, selection_error) result
(** Sort and merge ranges using CodeMirror selection rules. [main_index] is the
    index before normalization. Range endpoints must be valid for the document.
    Preserve range metadata when converting to and from the editor state. *)

val single : range -> selection
val main : selection -> range

type point = { x : float; y : float }
type hit = { offset : int; assoc : association }
type span = { from_ : int; to_ : int }

type line_bounds = { logical : span; visual : span option; has_break : bool }
(** The logical line containing the end of the visual line, or the hit if no
    visual line is available. Spans exclude the line break. [has_break]
    indicates a separator after the logical line (one modeled UTF-16 unit). *)

type scroll_bounds = {
  left : float;
  top : float;
  right : float;
  bottom : float;
}

type layout = {
  hit_test : point -> hit option;
  word_bounds : hit -> span option;
  line_bounds : hit -> line_bounds option;
  scroll_bounds : scroll_bounds option;
}
(** [hit_test] should allow imprecise hits beyond text and viewport edges when
    possible. [word_bounds] uses the character category and grapheme boundaries
    at the indicated side of the hit. [scroll_bounds] are the effective edges of
    the host's per-axis scroll targets after clipping for covered margins. *)

type platform = Mac | Other
type button = Primary | Non_primary

type click =
  | Single
  | Double
  | Line
      (** [Line] represents triple and higher click counts. The host normalizes
          native click counts. *)

type modifiers = { shift : bool; meta : bool; ctrl : bool }

type mouse_down = {
  at : point;
  time_ms : float;
  button : button;
  click : click;
  modifiers : modifiers;
  inside_primary_selection : bool option;
  adds_range_override : bool option;
}
(** Timestamps use the same monotonic clock as [Touch_start].
    [inside_primary_selection] comes from the primary selection's geometry.
    [None] models unavailable geometry and permits drag arbitration for any
    nonempty primary selection. [adds_range_override] is the resolved extension
    override when one exists. *)

type event =
  | Mouse_down of mouse_down
  | Mouse_move of { at : point; any_button_down : bool }
  | Mouse_up
  | Host_drag_started
  | Cancel
  | Touch_start of { time_ms : float; at : point option }
  | Touch_move
  | Touch_end
  | Touch_cancel
  | Document_changed of (assoc:association -> int -> int)
  | Scrolled
      (** [Mouse_up] uses the last eligible selection position. Send [Cancel] on
          capture loss, teardown or an [input.type] transaction. Send
          [Document_changed] with the editor's old-to-new UTF-16 position
          mapper. [Scrolled] asks the reducer to re-hit-test after the host
          applies a scroll tick. [Host_drag_started] hands selection control
          back to the host. *)

type context = {
  selection : selection;
  focused : bool;
  allow_multiple : bool;
  platform : platform;
  layout : layout;
  adjust_selection : selection -> selection;
}
(** The editor owns the authoritative selection. Pass its latest value,
    including any transaction filters. The reducer keeps the gesture's original
    selection independently and remaps it on document edits. [adjust_selection]
    is captured on mouse down and runs before comparing or emitting a selection.
    Use it to apply atomic range policy, or supply the identity function. *)

type effects = {
  selection : selection option;
  prevent_default : bool;
  focus_without_scroll : bool;
  record_pointer_origin : bool;
}
(** Dispatch any returned selection with [selection_user_event]. A set
    [record_pointer_origin] asks the host to record the same origin for a
    selection it handles itself. Apply the focus request before dispatching the
    selection. *)

val selection_user_event : string

type scroll_delta = { dx : float; dy : float }
type t

val initial : t
val gesture_active : t -> bool
val touch_active : t -> bool
val last_touch_point : t -> point option
val scroll_interval_ms : int

val scroll_intent : t -> scroll_delta
(** Pixel delta per tick. The host owns scroll targets and scheduling. Stop
    ticking when both axes are zero. *)

val step : context -> t -> event -> t * effects
