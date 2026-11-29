(** Clipboard and drag/drop policy shared by editor backends. Positions are
    zero-based UTF-16 offsets, with each document line break occupying one
    position. Transport, focus, hit testing and transaction dispatch belong to
    the host. *)

module Text : sig
  type t
  (** Lossless clipboard text, including unpaired UTF-16 surrogates. *)

  type error = Invalid_code_unit of { index : int; value : int }

  val of_utf16 : int array -> (t, error) result
  (** Copies the input. Valid code units are in [0x0000, 0xffff]. *)

  val to_utf16 : t -> int array
  (** Returns a copy. *)

  val length : t -> int
end

type span = { from : int; to_ : int }
type selection = { ranges : span list; main_index : int }
type line = { span : span; text : Text.t }

type document = {
  length : int;
  line_at : int -> line;
  slice : separator:Text.t -> from:int -> to_:int -> Text.t;
}
(** [line_at] returns the logical line's bounds and text excluding its
    terminator. [slice] serializes any covered line break using [separator]. *)

type editor = {
  document : document;
  selection : selection;
  line_separator : Text.t option;
  read_only : bool;
  input_filters : (Text.t -> Text.t) list;
  output_filters : (Text.t -> Text.t) list;
}
(** Supply one live snapshot with a valid nonempty, ordered, normalized
    selection. Filters run in list order and may close over the editor state.
    With no custom separator (or an empty one), input splits on CRLF, CR or LF,
    and output uses LF. *)

type insertion = private { lines : Text.t list; length : int }
(** A nonempty list of logical fragments, with an implicit one-unit line break
    between adjacent fragments. An empty insertion has one empty fragment. *)

type edit = { span : span; insert : insertion }

type cursor =
  | After_paste of int
      (** New cursor at this position, associated with the preceding character.
      *)
  | Mapped_cursor of { pos : int; source_index : int }
      (** Preserve metadata from this index in the original selection. *)
  | Merged_cursor of int
      (** New cursor at this position, with default association and metadata. *)

type selection_intent =
  | Map_existing
  | Set_cursors of { cursors : cursor list; main_index : int }
  | Select_drop of { anchor : int; head : int }

type user_event = Delete_cut | Input_paste | Input_drop | Move_drop

val user_event_name : user_event -> string

type transaction = {
  edits : edit list;
  selection : selection_intent;
  user_event : user_event;
  scroll_into_view : bool;
  focus_before_dispatch : bool;
}
(** Ordered, non-overlapping edits use original coordinates. Explicit selection
    intents use post-edit coordinates. Dispatch the edits in one transaction. *)

type marker

val empty_marker : marker
(** Create one marker per editor environment and thread it through copies made
    by all its editors. *)

type copy_action = Copy | Cut

type copy_result =
  | Copy_unhandled
  | Copied of { text : Text.t; marker : marker; cut : transaction option }

val copy : editor -> owns_selection:bool -> copy_action -> copy_result
(** Ownership is supplied by the host. On [Copied], record the marker and
    dispatch the optional cut before writing or capturing the clipboard. *)

type paste_payload =
  | Clipboard_unavailable
  | Clipboard_data of { plain : Text.t option; uri_list : Text.t option }

type paste_result = Paste_consumed | Capture_paste | Pasted of transaction

val paste : editor -> marker:marker -> paste_payload -> paste_result
(** For writable clipboard input, the supplied editor is the snapshot after any
    pending host edits have been flushed. [Capture_paste] requests the host's
    fallback. An available transfer with no usable payload pastes empty text. *)

val complete_paste : editor -> marker:marker -> Text.t -> transaction
(** Complete an accepted fallback paste using the live editor and marker. The
    writable check belongs to the initial request. *)

type drag_start = { source : span; transfer_text : Text.t option }

val start_drag :
  editor ->
  draggable_widget:span option ->
  transfer_available:bool ->
  drag_start
(** A draggable widget may supply its span. When transfer text is present, the
    host advertises copy and move. While the drag is active, the host maps its
    source through document changes and clears it on drag end. *)

type 'file drop_transfer =
  | No_transfer
  | Transfer of { text : Text.t option; files : 'file list }

type 'file drop_result =
  | Drop_unhandled
  | Drop_consumed
  | Read_files of 'file list
  | Dropped of transaction

val drop :
  editor ->
  position:(unit -> int) ->
  local_source:span option ->
  move:(unit -> bool) ->
  'file drop_transfer ->
  'file drop_result
(** [local_source] is the live span of a drag originating in this editor. [move]
    evaluates the first configured drop-time policy when applicable. By default,
    Alt on macOS or Ctrl on other platforms requests a copy. [position] performs
    the host's nearest-position hit test only when editing. [Dropped] also
    requests clearing the host's active drag source. *)

val complete_file_drop :
  editor -> position:(unit -> int) -> Text.t option list -> transaction option
(** Complete an accepted [Read_files] using the live editor and a hit test using
    the original event position. Supply results in transfer order, with failed
    reads as [None]. Files always insert by copy. The writable check belongs to
    the initial drop. [Some] also requests clearing the active drag source. *)
