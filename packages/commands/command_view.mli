(** CodeMirror commands and keymaps for a live EditorView. *)

module View = Codemirror_ml_view.Editor_view

val of_state : Codemirror_ml_state.Editor_state.command -> View.command
(** Run a State command with the view's live state and transaction dispatch. *)

val find : Command_descriptor.t -> View.command
(** Resolve every upstream command, including the State and History commands. *)

val cursor_char_left : View.command
val cursor_char_right : View.command
val cursor_char_forward : View.command
val cursor_char_backward : View.command
val cursor_group_left : View.command
val cursor_group_right : View.command
val cursor_group_forward : View.command
val cursor_group_backward : View.command
val cursor_group_forward_win : View.command
val cursor_subword_forward : View.command
val cursor_subword_backward : View.command
val cursor_syntax_left : View.command
val cursor_syntax_right : View.command
val cursor_line_up : View.command
val cursor_line_down : View.command
val cursor_page_up : View.command
val cursor_page_down : View.command
val cursor_line_boundary_forward : View.command
val cursor_line_boundary_backward : View.command
val cursor_line_boundary_left : View.command
val cursor_line_boundary_right : View.command
val cursor_line_start : View.command
val cursor_line_end : View.command
val select_char_left : View.command
val select_char_right : View.command
val select_char_forward : View.command
val select_char_backward : View.command
val select_group_left : View.command
val select_group_right : View.command
val select_group_forward : View.command
val select_group_backward : View.command
val select_group_forward_win : View.command
val select_subword_forward : View.command
val select_subword_backward : View.command
val select_syntax_left : View.command
val select_syntax_right : View.command
val select_line_up : View.command
val select_line_down : View.command
val select_page_up : View.command
val select_page_down : View.command
val select_line_boundary_forward : View.command
val select_line_boundary_backward : View.command
val select_line_boundary_left : View.command
val select_line_boundary_right : View.command
val select_line_start : View.command
val select_line_end : View.command
val add_cursor_above : View.command
val add_cursor_below : View.command
val delete_char_backward : View.command
val delete_char_backward_strict : View.command
val delete_char_forward : View.command
val delete_group_backward : View.command
val delete_group_forward : View.command
val delete_group_forward_win : View.command
val delete_to_line_end : View.command
val delete_to_line_start : View.command
val delete_line_boundary_backward : View.command
val delete_line_boundary_forward : View.command
val delete_line : View.command
val toggle_tab_focus_mode : View.command
val temporarily_set_tab_focus_mode : View.command

val binding : Command_descriptor.binding -> View.key_binding
val emacs_style_keymap : View.key_binding list
val standard_keymap : View.key_binding list
val default_keymap : View.key_binding list
val history_keymap : View.key_binding list
val indent_with_tab : View.key_binding
