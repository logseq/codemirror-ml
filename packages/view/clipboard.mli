(** Clipboard and drag/drop policy shared by editor backends. Positions are
    zero-based UTF-16 offsets, with each structural line break occupying one
    position. The host owns clipboard transport, focus, hit testing and
    dispatch. Call these functions with the live state that will receive the
    transaction. *)

open Codemirror_ml_state

type text_filter = Utf16.t -> Editor_state.t -> Utf16.t

val clipboard_input_filter : (text_filter, text_filter list) Facet.t

val clipboard_output_filter : (text_filter, text_filter list) Facet.t
(** Filters receive the current state and run in facet precedence order. *)

type marker

val empty_marker : marker
(** Create one marker per editor environment and thread it through copies made
    by all its editors. *)

type copy_action = Copy | Cut

type copy_result =
  | Copy_unhandled
  | Copied of { text : Utf16.t; marker : marker; cut : Transaction.t option }

val copy : Editor_state.t -> owns_selection:bool -> copy_action -> copy_result
(** Check selection ownership in the host. On [Copied], record the marker and
    dispatch the optional cut before writing or capturing the clipboard. *)

type paste_payload =
  | Clipboard_unavailable
  | Clipboard_data of { plain : Utf16.t option; uri_list : Utf16.t option }

type paste_result = Paste_consumed | Capture_paste | Pasted of Transaction.t

val paste : Editor_state.t -> marker:marker -> paste_payload -> paste_result
(** For writable clipboard input, pass the state after pending host edits have
    been flushed. [Capture_paste] requests the host's fallback. An available
    transfer with no usable payload pastes empty text. *)

val complete_paste : Editor_state.t -> marker:marker -> Utf16.t -> Transaction.t
(** Complete an accepted fallback paste using the live state and marker. The
    writable check belongs to the initial request. *)

type span = { from : int; to_ : int }
type drag_start = { source : Selection_range.t; transfer_text : Utf16.t option }

val start_drag :
  Editor_state.t ->
  draggable_widget:span option ->
  transfer_available:bool ->
  drag_start
(** A draggable widget may supply its span. When transfer text is present, the
    host advertises copy and move. *)

val map_drag_source : Selection_range.t -> Change_desc.t -> Selection_range.t
(** Maps the active source through document changes. The host stores the result
    and clears it on drag end. *)

type 'file drop_transfer =
  | No_transfer
  | Transfer of { text : Utf16.t option; files : 'file list }

type 'file drop_result =
  | Drop_unhandled
  | Drop_consumed
  | Read_files of 'file list
  | Dropped of Transaction.t

val drop :
  Editor_state.t ->
  position:(unit -> int) ->
  local_source:Selection_range.t option ->
  move:(unit -> bool) ->
  'file drop_transfer ->
  'file drop_result
(** [local_source] is the mapped source of a drag originating in this editor.
    [move] evaluates the first configured drop-time host policy when applicable.
    By default, Alt on macOS or Ctrl on other platforms requests a copy.
    [position] performs the host's nearest-position hit test only when editing.
    On [Dropped], focus before dispatch and clear the active drag source after
    dispatching. *)

val complete_file_drop :
  Editor_state.t ->
  position:(unit -> int) ->
  Utf16.t option list ->
  Transaction.t option
(** Complete an accepted [Read_files] using the live state and a hit test using
    the original event position. Supply results in transfer order, with failed
    reads as [None]. Files always insert by copy. The writable check belongs to
    the initial drop. On [Some], focus before dispatch and clear the active drag
    source after dispatching. *)
