(** Navigate to the first location returned by the language server. Cross-file
    navigation uses the workspace's display callback. *)

val jump_to_definition : Plugin.editor -> bool
val jump_to_declaration : Plugin.editor -> bool
val jump_to_type_definition : Plugin.editor -> bool
val jump_to_implementation : Plugin.editor -> bool

val jump_to_definition_keymap : (string * (Plugin.editor -> bool)) list
(** The F12 binding prevents the host's default action. *)
