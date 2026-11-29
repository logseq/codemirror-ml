(** Request, display, and cycle through language-server signatures. *)

val show_signature_help : Plugin.editor -> bool
(** Request signature help at the primary selection head. Installs signature
    help on demand without adding key bindings. *)

val next_signature : Plugin.editor -> bool

val prev_signature : Plugin.editor -> bool
(** Return [true] when a signature tooltip is open, including at an end of the
    list. *)

val signature_keymap : (string * (Plugin.editor -> bool)) list
(** Bind [Mod-Shift-Space] to request signature help and the corresponding up
    and down arrow shortcuts to cycle the current signatures. *)

val signature_help : ?keymap:bool -> unit -> Codemirror_ml_state.Extension.t
(** Request help on server-defined triggers during typing. The default
    configuration enables [signature_keymap]. *)
