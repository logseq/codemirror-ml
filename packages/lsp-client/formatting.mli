(** Request document formatting using the editor's configured indentation.
    Discard a response when a local edit has touched any replacement range. *)

val format_document : Plugin.editor -> bool

val format_keymap : (string * (Plugin.editor -> bool)) list
(** The Shift-Alt-f binding prevents the host's default action. *)
