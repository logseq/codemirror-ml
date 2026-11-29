(* Adapted from CodeMirror @codemirror/commands 6.11.2 at
   2d2511920a7201ba65e3a9d86e5bd941aef8dc25 (MIT, see LICENSE). *)

type t =
  | CursorCharLeft
  | CursorCharRight
  | CursorCharForward
  | CursorCharBackward
  | CursorCharForwardLogical
  | CursorCharBackwardLogical
  | CursorGroupLeft
  | CursorGroupRight
  | CursorGroupForward
  | CursorGroupBackward
  | CursorGroupForwardWin
  | CursorSubwordForward
  | CursorSubwordBackward
  | CursorSyntaxLeft
  | CursorSyntaxRight
  | CursorLineUp
  | CursorLineDown
  | CursorPageUp
  | CursorPageDown
  | CursorLineBoundaryForward
  | CursorLineBoundaryBackward
  | CursorLineBoundaryLeft
  | CursorLineBoundaryRight
  | CursorLineStart
  | CursorLineEnd
  | CursorMatchingBracket
  | SelectMatchingBracket
  | SelectCharLeft
  | SelectCharRight
  | SelectCharForward
  | SelectCharBackward
  | SelectCharForwardLogical
  | SelectCharBackwardLogical
  | SelectGroupLeft
  | SelectGroupRight
  | SelectGroupForward
  | SelectGroupBackward
  | SelectGroupForwardWin
  | SelectSubwordForward
  | SelectSubwordBackward
  | SelectSyntaxLeft
  | SelectSyntaxRight
  | SelectLineUp
  | SelectLineDown
  | SelectPageUp
  | SelectPageDown
  | SelectLineBoundaryForward
  | SelectLineBoundaryBackward
  | SelectLineBoundaryLeft
  | SelectLineBoundaryRight
  | SelectLineStart
  | SelectLineEnd
  | CursorDocStart
  | CursorDocEnd
  | SelectDocStart
  | SelectDocEnd
  | SelectAll
  | SelectLine
  | SelectParentSyntax
  | AddCursorAbove
  | AddCursorBelow
  | SimplifySelection
  | DeleteCharBackward
  | DeleteCharBackwardStrict
  | DeleteCharForward
  | DeleteGroupBackward
  | DeleteGroupForward
  | DeleteGroupForwardWin
  | DeleteToLineEnd
  | DeleteToLineStart
  | DeleteLineBoundaryBackward
  | DeleteLineBoundaryForward
  | DeleteTrailingWhitespace
  | SplitLine
  | TransposeChars
  | MoveLineUp
  | MoveLineDown
  | CopyLineUp
  | CopyLineDown
  | DeleteLine
  | InsertNewline
  | InsertNewlineKeepIndent
  | InsertNewlineAndIndent
  | InsertBlankLine
  | IndentSelection
  | IndentMore
  | IndentLess
  | ToggleTabFocusMode
  | TemporarilySetTabFocusMode
  | InsertTab
  | ToggleComment
  | ToggleLineComment
  | LineComment
  | LineUncomment
  | ToggleBlockComment
  | BlockComment
  | BlockUncomment
  | ToggleBlockCommentByLine
  | Undo
  | Redo
  | UndoSelection
  | RedoSelection

type target = State | View

type platform = Mac | Windows | Linux | Other

type binding = {
  key : string option;
  mac : string option;
  win : string option;
  linux : string option;
  run : t;
  shift : t option;
  scope : string;
  prevent_default : bool;
  stop_propagation : bool;
}

(** All upstream callable command identities in @codemirror/commands. *)
val all : t list

(** The exact upstream export name, including its original casing. *)
val name : t -> string

(** The target required by the upstream command. A state command can also run
    through a view that supplies its state and dispatch function. *)
val target : t -> target

(** Pick an explicit platform override if it exists, otherwise the generic key.
    Key names are CodeMirror key strings. The host's keymap layer normalizes
    modifiers (including [Mod]), expands the Shift handler, and dispatches. *)
val key_for_platform : platform -> binding -> string option

val emacs_style_keymap : binding list
val standard_keymap : binding list
val default_keymap : binding list
val history_keymap : binding list
val indent_with_tab : binding
