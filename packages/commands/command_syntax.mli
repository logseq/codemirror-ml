open Codemirror_ml_state

val move :
  Editor_state.t -> Selection_range.t -> forward:bool -> Selection_range.t

val cursor_matching_bracket : Editor_state.command
val select_matching_bracket : Editor_state.command
val select_parent_syntax : Editor_state.command

val matching_bracket_gap :
  Editor_state.t -> pos:int -> Command_pure_edit.span option
