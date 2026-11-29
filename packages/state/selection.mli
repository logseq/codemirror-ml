(** Editor selections and individual ranges from CodeMirror State's [selection.ts]. *)

module Range = Selection_range
include module type of Editor_selection with type t = Editor_selection.t
