(* Adapted from CodeMirror @codemirror/commands 6.11.2 at
   2d2511920a7201ba65e3a9d86e5bd941aef8dc25 (MIT, see LICENSE). *)

open Codemirror_ml_state

type indentation_request =
  | Selected_line of { line_start : int; previous : line_start:int -> int option }
  | Simulated_break of Command_pure_edit.simulated_break

type indentation_provider = Editor_state.t -> indentation_request -> int option
type bracket_gap_provider =
  Editor_state.t -> pos:int -> Command_pure_edit.span option

val indentation_service : (indentation_provider, indentation_provider list) Facet.t
(** Providers run in extension precedence order until one supplies an
    indentation column. During [Selected_line], [previous] reports overrides
    made for earlier lines in the same command. The function is scoped to
    the provider call. *)

val matching_bracket_gap : (bracket_gap_provider, bracket_gap_provider list) Facet.t
(** For newline insertion, providers can identify the whitespace gap between
    syntax-matched brackets on the cursor's line. Return a valid half-open
    UTF-16 span enclosing [pos]. Directly adjacent ASCII bracket pairs are
    recognized before consulting providers. *)

val indent_unit : Utf16.t -> (Extension.t, Command_pure_edit.indentation_error) result
(** Configure a homogeneous ECMAScript whitespace unit. Defaults to two
    spaces, or uses the highest-precedence configured unit. Indentation
    commands require a positive state tab size. *)

val indentation_width : Editor_state.t -> int
val selected_line_spans : Editor_state.t -> Command_pure_edit.span list

val delete_group_with :
  skip_atomic:(forward:bool -> int -> int) ->
  announce_view:(string -> State_effect.t) option ->
  forward:bool ->
  Editor_state.command
(** Run group deletion with the host's atomic endpoint handling and optional
    announcement effect. The State-level announcement is still emitted. *)

val announce : string State_effect.key
(** Group deletion of a nonempty selection emits a localized announcement.
    Hosts with accessibility support can consume this effect. *)

val cursor_char_forward_logical : Editor_state.command
val cursor_char_backward_logical : Editor_state.command
val select_char_forward_logical : Editor_state.command
val select_char_backward_logical : Editor_state.command
val cursor_doc_start : Editor_state.command
val cursor_doc_end : Editor_state.command
val select_doc_start : Editor_state.command
val select_doc_end : Editor_state.command
val select_all : Editor_state.command
val select_line : Editor_state.command
val cursor_matching_bracket : Editor_state.command
val select_matching_bracket : Editor_state.command
val select_parent_syntax : Editor_state.command
val simplify_selection : Editor_state.command
val delete_group_backward : Editor_state.command
val delete_group_forward : Editor_state.command
val delete_trailing_whitespace : Editor_state.command
val split_line : Editor_state.command
val transpose_chars : Editor_state.command
val move_line_up : Editor_state.command
val move_line_down : Editor_state.command
val copy_line_up : Editor_state.command
val copy_line_down : Editor_state.command
val insert_newline : Editor_state.command
val insert_newline_keep_indent : Editor_state.command
val insert_newline_and_indent : Editor_state.command
val insert_blank_line : Editor_state.command
val indent_selection : Editor_state.command
val indent_more : Editor_state.command
val indent_less : Editor_state.command
val insert_tab : Editor_state.command

val find : Command_descriptor.t -> Editor_state.command option
(** Resolve a descriptor to an implemented non-history state command,
    including the comment and syntax commands. History and view-only
    commands return [None]. *)
