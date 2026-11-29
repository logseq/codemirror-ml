(** Backend-neutral default pointer selection. Document positions are zero-based
    UTF-16 offsets. Screen coordinates are in host pixels in a single frame of
    reference. *)

type association = Before | Neutral | After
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
  line_bounds : hit -> line_bounds option;
  scroll_bounds : scroll_bounds option;
}
(** [hit_test] should allow imprecise hits beyond text and viewport edges when
    possible, and return a position within the document. Double clicks group
    graphemes of the same character category on the indicated side. When
    [line_bounds] returns [None], triple clicks use the state's logical line
    bounds. The double-click scan can materialize that line. [scroll_bounds] are
    the effective edges of the host's per-axis scroll targets after clipping for
    covered margins. *)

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
  | Scrolled
      (** [Mouse_up] uses the last eligible selection position. Send [Cancel] on
          capture loss or teardown. [Scrolled] asks the reducer to re-hit-test
          after the host applies a scroll tick. [Host_drag_started] hands
          selection control back to the host. *)

type context = {
  state : Codemirror_ml_state.Editor_state.t;
  focused : bool;
  platform : platform;
  layout : layout;
  adjust_selection :
    Codemirror_ml_state.Editor_selection.t ->
    Codemirror_ml_state.Editor_selection.t;
}
(** Pass the latest editor state and corresponding layout after the host flushes
    pending input. The reducer reads the selection and multiple-selection facet
    from the state. [adjust_selection] is captured on mouse down and runs before
    comparing or proposing a selection. Use it to apply atomic range policy, or
    supply the identity function. *)

type effects = {
  transaction : Codemirror_ml_state.Transaction.t option;
  prevent_default : bool;
  focus_without_scroll : bool;
  record_pointer_origin : bool;
}
(** The selection proposal is resolved through the state's transaction filters
    with [selection_user_event] and no default scroll request. Apply the focus
    request before dispatching, and dispatch only while the transaction's start
    state is current. A set [record_pointer_origin] asks the host to record the
    same origin for a selection it handles itself. *)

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

val apply_transactions : t -> Codemirror_ml_state.Transaction.t list -> t
(** Feed each committed editor update in apply order before supplying the
    resulting state to [step]. A transaction tagged ["input.type"] or one of its
    subevents cancels the gesture and clears its scroll intent. Otherwise the
    batch's composed changes remap the original selection and hit. *)

type selection_style = {
  select :
    Codemirror_ml_state.Editor_state.t ->
    point ->
    multiple:bool ->
    Codemirror_ml_state.Editor_selection.t;
  map :
    before:Codemirror_ml_state.Editor_state.t ->
    after:Codemirror_ml_state.Editor_state.t ->
    Codemirror_ml_state.Change_desc.t ->
    selection_style;
}

val step : ?style:selection_style -> context -> t -> event -> t * effects
(** A supplied selection style applies only to a new mouse down and is kept
    for the lifetime of that gesture. *)
