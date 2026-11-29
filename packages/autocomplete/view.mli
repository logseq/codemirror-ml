(** EditorView integration for autocompletion. All timers and publication run on
    the view's host domain. Asynchronous sources must deliver their
    continuations on that domain. *)

module Editor = Codemirror_ml_state
module Host_view = Codemirror_ml_view

type command = Host_view.Editor_view.t -> bool
type movement = Option | Page

val autocompletion : ?config:Config.options -> unit -> Editor.Extension.t
val start_completion : command
val close_completion : command
val accept_completion : command
val move_completion_selection : forward:bool -> ?by:movement -> unit -> command

val apply_option : Host_view.Editor_view.t -> index:int -> bool
(** Pointer activation bypasses the keyboard interaction delay. *)

val completion_status : Editor.Editor_state.t -> [ `Active | `Pending ] option

val current_completions :
  Editor.Editor_state.t -> Completion.editor_completion list

val selected_completion :
  Editor.Editor_state.t -> Completion.editor_completion option

val selected_completion_index : Editor.Editor_state.t -> int option
val set_selected_completion : int -> Editor.State_effect.t

type key_binding = { key : string option; mac : string option; run : command }

val completion_keymap : key_binding list
val completion_editor_keymap : Host_view.Editor_view.key_binding list
(** Shared View bindings for composition with other package keymaps. *)

val keymap : key_binding list -> Editor.Extension.t
(** To override an enabled built-in binding use higher precedence, or disable it
    through [Config.make] and install a different binding group. *)
