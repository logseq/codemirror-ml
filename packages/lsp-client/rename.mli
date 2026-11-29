(** Prompt for a symbol's new name and apply the server's edits to open
    workspace files. Like upstream, only [WorkspaceEdit.changes] is used. *)

type prompt = {
  label : string;
  name : string;
  value : string;
  focus : bool;
  submit_label : string;
  class_name : string;
}

type prompt_handle = { reset : string -> unit; close : unit -> unit }
(** [reset] replaces the value and selects it. [close] removes the prompt. *)

type host =
  Plugin.editor -> prompt -> finish:(string option -> unit) -> prompt_handle
(** [finish] accepts a submitted name or [None] on cancellation. It can run
    inline or later on the editor event loop. The command closes the handle. *)

val extension : host -> Codemirror_ml_state.Extension.t
(** Install the prompt host on this editor. Removing the extension or the LSP
    editor plugin, or destroying the editor, closes an outstanding prompt. *)

val rename_symbol : Plugin.editor -> bool

val rename_keymap : (string * (Plugin.editor -> bool)) list
(** The F2 binding prevents the host's default action. *)
