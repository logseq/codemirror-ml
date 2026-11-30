(** Event transport for upstream [input.ts] and [domobserver.ts]. View
    handlers own extension ordering, transaction policy, and gesture state. *)

type modifiers = { alt : bool; ctrl : bool; meta : bool; shift : bool }
type text = Codemirror_unicode.Utf16.t
(** Symbolic key names and lossless produced text are distinct. *)
type key = Named of string | Character of text

type keyboard = {
  key : key;
  base_key : key option;
  shifted_key : key option;
  physical_key : string option;
  legacy_code : int option;
  modifiers : modifiers;
  is_modifier : bool;
  repeat : bool;
  composing : bool option;
}

type device = Mouse | Pen | Touch
type button = Primary | Auxiliary | Secondary | Other of int

type pointer = {
  pointer_id : int;
  device : device;
  at : Geometry.point;
  button : button option;
  buttons : button list;
  click_count : int;
  modifiers : modifiers;
}

type pointer_phase = Down | Move | Up | Enter | Leave | Cancel | Capture_lost
type composition_phase = Start | Update | End | Cancel_composition
type revision = int

type composition = {
  phase : composition_phase;
  revision : revision;
  marked : Geometry.range option;
}

type selection_change = {
  revision : revision;
  selection : Geometry.selection option;
}

type text_edit = {
  revision : revision;
  replace : Geometry.range;
  (** Range in the old document identified by [revision]. *)
  insert : text;
  selection : Geometry.selection option;
  (** Absolute positions in the proposed new document. *)
}

type text_edit_source = [ `Typing | `Paste | `Composition ]

type surrounding_text = {
  revision : revision;
  from : int;
  text : text;
  (** Immutable window of text beginning at [from]. *)
  selection : Geometry.selection;
  marked : Geometry.range option;
}

type format = Plain_text | Uri_list | Mime of string
type transfer_error = Unavailable | Denied | Failed of string

type clipboard = {
  read_format : format -> text option;
  replace : (format * text) list -> (unit, transfer_error) result;
  (** Atomically replace the clipboard contents on success. Old formats
      are no longer visible unless included in the replacement. *)
}

type file = {
  name : string;
  mime_type : string option;
  (** Start a fresh asynchronous read. Cancellation releases the callback. *)
  read_text : ((text, transfer_error) result -> unit) -> Clock.cancel;
}

type drag_action = Copy | Move | Link
type transfer = {
  read : format -> text option;
  (** A missing format is [None]. An empty payload is [Some empty]. *)
  write : format -> text -> (unit, transfer_error) result;
  files : file list;
  set_drag_actions : drag_action list -> unit;
}

type clipboard_action = Copy_request | Cut_request | Paste_request
type drag_phase = Drag_start | Drag_enter | Drag_over | Drag_leave | Drop | Drag_end
type focus = { content_focused : bool; window_focused : bool }
type invalidation = Layout | Metrics | Visibility | Surface | Attachment | Gap_visibility

type edit_action =
  | Insert_text
  | Insert_line_break
  | Insert_paragraph
  | Delete_forward
  | Delete_backward
  | Undo
  | Redo
  | Other_edit of string

type edit_intent = {
  action : edit_action;
  revision : revision;
  ranges : Geometry.range list;
  text : text option;
  transfer : transfer option;
}

type event =
  | Key_down of keyboard
  | Key_up of keyboard
  | Pointer of pointer_phase * pointer
  | Wheel of { at : Geometry.point; delta : Geometry.point; modifiers : modifiers }
  | Drag of drag_phase * pointer * transfer option
  | Clipboard of clipboard_action * transfer option
  | Focus_changed of focus
  | Selection_changed of selection_change
  | Composition of composition
  | Before_edit of edit_intent
  | Text_edit of text_edit
  | Text_edit_lines of text_edit * text_edit_source
  (** Like [Text_edit], with logical line breaks decoded from CR, LF and CRLF
      independently of the editor's output line separator. *)
  | Scrolled
  | Invalidated of invalidation

type route = Direct | Bubble
type 'node delivery = {
  event : event;
  route : route;
  target : 'node option;
  related_target : 'node option;
  default_prevented : bool;
  time_ms : float;
}

type disposition = { prevent_default : bool; stop_propagation : bool }

val pass : disposition

type 'node t = {
  (** Subscribe once per view. The listener runs synchronously on the host
      domain. Cancellation is idempotent and releases the listener. *)
  listen : ('node delivery -> disposition) -> Clock.cancel;
  focus : unit -> focus;
  request_focus : 'node -> prevent_scroll:bool -> unit;
  selection : unit -> Geometry.selection option;
  (** Synchronize the host's main selection without reporting an echo as a
      user-initiated [Selection_changed]. *)
  set_selection : Geometry.selection option -> unit;
  set_editable : bool -> unit;
  (** Synchronize native IME without generating a new text proposal. Clear
      the snapshot when text input becomes inactive. *)
  set_surrounding_text : surrounding_text option -> unit;
  owns_selection : unit -> bool;
  capture_pointer : 'node -> int -> (unit, [ `Unavailable ]) result;
  release_pointer : int -> unit;
  clipboard : clipboard;
  (** System clipboard transport when no event-scoped transfer is supplied. *)
}
