(* Adapted from CodeMirror @codemirror/commands 6.11.2 at
   2d2511920a7201ba65e3a9d86e5bd941aef8dc25 (MIT, see LICENSE). *)

open Codemirror_ml_state

type block_tokens = Editor_state.Language_data.block_comment = {
  opening : Utf16.t;
  closing : Utf16.t;
}
type tokens = Editor_state.Language_data.comment_tokens = {
  line : Utf16.t option;
  block : block_tokens option;
}

val tokens : tokens Editor_state.Language_data.key
(** The first value provided by language data after the line or range start
    supplies its comment syntax. *)

val toggle_comment : Editor_state.command
val toggle_line_comment : Editor_state.command
val line_comment : Editor_state.command
val line_uncomment : Editor_state.command
val toggle_block_comment : Editor_state.command
val block_comment : Editor_state.command
val block_uncomment : Editor_state.command
val toggle_block_comment_by_line : Editor_state.command
