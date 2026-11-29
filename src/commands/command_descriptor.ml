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

let catalog =
  [
    (CursorCharLeft, "cursorCharLeft", View);
    (CursorCharRight, "cursorCharRight", View);
    (CursorCharForward, "cursorCharForward", View);
    (CursorCharBackward, "cursorCharBackward", View);
    (CursorCharForwardLogical, "cursorCharForwardLogical", State);
    (CursorCharBackwardLogical, "cursorCharBackwardLogical", State);
    (CursorGroupLeft, "cursorGroupLeft", View);
    (CursorGroupRight, "cursorGroupRight", View);
    (CursorGroupForward, "cursorGroupForward", View);
    (CursorGroupBackward, "cursorGroupBackward", View);
    (CursorGroupForwardWin, "cursorGroupForwardWin", View);
    (CursorSubwordForward, "cursorSubwordForward", View);
    (CursorSubwordBackward, "cursorSubwordBackward", View);
    (CursorSyntaxLeft, "cursorSyntaxLeft", View);
    (CursorSyntaxRight, "cursorSyntaxRight", View);
    (CursorLineUp, "cursorLineUp", View);
    (CursorLineDown, "cursorLineDown", View);
    (CursorPageUp, "cursorPageUp", View);
    (CursorPageDown, "cursorPageDown", View);
    (CursorLineBoundaryForward, "cursorLineBoundaryForward", View);
    (CursorLineBoundaryBackward, "cursorLineBoundaryBackward", View);
    (CursorLineBoundaryLeft, "cursorLineBoundaryLeft", View);
    (CursorLineBoundaryRight, "cursorLineBoundaryRight", View);
    (CursorLineStart, "cursorLineStart", View);
    (CursorLineEnd, "cursorLineEnd", View);
    (CursorMatchingBracket, "cursorMatchingBracket", State);
    (SelectMatchingBracket, "selectMatchingBracket", State);
    (SelectCharLeft, "selectCharLeft", View);
    (SelectCharRight, "selectCharRight", View);
    (SelectCharForward, "selectCharForward", View);
    (SelectCharBackward, "selectCharBackward", View);
    (SelectCharForwardLogical, "selectCharForwardLogical", State);
    (SelectCharBackwardLogical, "selectCharBackwardLogical", State);
    (SelectGroupLeft, "selectGroupLeft", View);
    (SelectGroupRight, "selectGroupRight", View);
    (SelectGroupForward, "selectGroupForward", View);
    (SelectGroupBackward, "selectGroupBackward", View);
    (SelectGroupForwardWin, "selectGroupForwardWin", View);
    (SelectSubwordForward, "selectSubwordForward", View);
    (SelectSubwordBackward, "selectSubwordBackward", View);
    (SelectSyntaxLeft, "selectSyntaxLeft", View);
    (SelectSyntaxRight, "selectSyntaxRight", View);
    (SelectLineUp, "selectLineUp", View);
    (SelectLineDown, "selectLineDown", View);
    (SelectPageUp, "selectPageUp", View);
    (SelectPageDown, "selectPageDown", View);
    (SelectLineBoundaryForward, "selectLineBoundaryForward", View);
    (SelectLineBoundaryBackward, "selectLineBoundaryBackward", View);
    (SelectLineBoundaryLeft, "selectLineBoundaryLeft", View);
    (SelectLineBoundaryRight, "selectLineBoundaryRight", View);
    (SelectLineStart, "selectLineStart", View);
    (SelectLineEnd, "selectLineEnd", View);
    (CursorDocStart, "cursorDocStart", State);
    (CursorDocEnd, "cursorDocEnd", State);
    (SelectDocStart, "selectDocStart", State);
    (SelectDocEnd, "selectDocEnd", State);
    (SelectAll, "selectAll", State);
    (SelectLine, "selectLine", State);
    (SelectParentSyntax, "selectParentSyntax", State);
    (AddCursorAbove, "addCursorAbove", View);
    (AddCursorBelow, "addCursorBelow", View);
    (SimplifySelection, "simplifySelection", State);
    (DeleteCharBackward, "deleteCharBackward", View);
    (DeleteCharBackwardStrict, "deleteCharBackwardStrict", View);
    (DeleteCharForward, "deleteCharForward", View);
    (DeleteGroupBackward, "deleteGroupBackward", State);
    (DeleteGroupForward, "deleteGroupForward", State);
    (DeleteGroupForwardWin, "deleteGroupForwardWin", View);
    (DeleteToLineEnd, "deleteToLineEnd", View);
    (DeleteToLineStart, "deleteToLineStart", View);
    (DeleteLineBoundaryBackward, "deleteLineBoundaryBackward", View);
    (DeleteLineBoundaryForward, "deleteLineBoundaryForward", View);
    (DeleteTrailingWhitespace, "deleteTrailingWhitespace", State);
    (SplitLine, "splitLine", State);
    (TransposeChars, "transposeChars", State);
    (MoveLineUp, "moveLineUp", State);
    (MoveLineDown, "moveLineDown", State);
    (CopyLineUp, "copyLineUp", State);
    (CopyLineDown, "copyLineDown", State);
    (DeleteLine, "deleteLine", View);
    (InsertNewline, "insertNewline", State);
    (InsertNewlineKeepIndent, "insertNewlineKeepIndent", State);
    (InsertNewlineAndIndent, "insertNewlineAndIndent", State);
    (InsertBlankLine, "insertBlankLine", State);
    (IndentSelection, "indentSelection", State);
    (IndentMore, "indentMore", State);
    (IndentLess, "indentLess", State);
    (ToggleTabFocusMode, "toggleTabFocusMode", View);
    (TemporarilySetTabFocusMode, "temporarilySetTabFocusMode", View);
    (InsertTab, "insertTab", State);
    (ToggleComment, "toggleComment", State);
    (ToggleLineComment, "toggleLineComment", State);
    (LineComment, "lineComment", State);
    (LineUncomment, "lineUncomment", State);
    (ToggleBlockComment, "toggleBlockComment", State);
    (BlockComment, "blockComment", State);
    (BlockUncomment, "blockUncomment", State);
    (ToggleBlockCommentByLine, "toggleBlockCommentByLine", State);
    (Undo, "undo", State);
    (Redo, "redo", State);
    (UndoSelection, "undoSelection", State);
    (RedoSelection, "redoSelection", State);
  ]

let all = List.map (fun (command, _, _) -> command) catalog

let describe command = List.find (fun (candidate, _, _) -> candidate = command) catalog
let name command = let _, name, _ = describe command in name
let target command = let _, _, target = describe command in target

let key_for_platform platform binding =
  let override =
    match platform with
    | Mac -> binding.mac
    | Windows -> binding.win
    | Linux -> binding.linux
    | Other -> None
  in
  match override with Some _ -> override | None -> binding.key

let binding ?key ?mac ?win ?linux ?shift ?(prevent_default = false) run =
  { key; mac; win; linux; run; shift; scope = "editor"; prevent_default; stop_propagation = false }

let emacs_style_keymap =
  [
    binding ~key:"Ctrl-b" ~shift:SelectCharLeft ~prevent_default:true CursorCharLeft;
    binding ~key:"Ctrl-f" ~shift:SelectCharRight CursorCharRight;
    binding ~key:"Ctrl-p" ~shift:SelectLineUp CursorLineUp;
    binding ~key:"Ctrl-n" ~shift:SelectLineDown CursorLineDown;
    binding ~key:"Ctrl-a" ~shift:SelectLineStart CursorLineStart;
    binding ~key:"Ctrl-e" ~shift:SelectLineEnd CursorLineEnd;
    binding ~key:"Ctrl-d" DeleteCharForward;
    binding ~key:"Ctrl-h" DeleteCharBackward;
    binding ~key:"Ctrl-k" DeleteToLineEnd;
    binding ~key:"Ctrl-Alt-h" DeleteGroupBackward;
    binding ~key:"Ctrl-o" SplitLine;
    binding ~key:"Ctrl-t" TransposeChars;
    binding ~key:"Ctrl-v" CursorPageDown;
  ]

let standard_keymap =
  [
    binding ~key:"ArrowLeft" ~shift:SelectCharLeft ~prevent_default:true CursorCharLeft;
    binding ~key:"Mod-ArrowLeft" ~mac:"Alt-ArrowLeft" ~shift:SelectGroupLeft
      ~prevent_default:true CursorGroupLeft;
    binding ~mac:"Cmd-ArrowLeft" ~shift:SelectLineBoundaryLeft ~prevent_default:true
      CursorLineBoundaryLeft;
    binding ~key:"ArrowRight" ~shift:SelectCharRight ~prevent_default:true CursorCharRight;
    binding ~key:"Mod-ArrowRight" ~mac:"Alt-ArrowRight" ~shift:SelectGroupRight
      ~prevent_default:true CursorGroupRight;
    binding ~mac:"Cmd-ArrowRight" ~shift:SelectLineBoundaryRight ~prevent_default:true
      CursorLineBoundaryRight;
    binding ~key:"ArrowUp" ~shift:SelectLineUp ~prevent_default:true CursorLineUp;
    binding ~mac:"Cmd-ArrowUp" ~shift:SelectDocStart CursorDocStart;
    binding ~mac:"Ctrl-ArrowUp" ~shift:SelectPageUp CursorPageUp;
    binding ~key:"ArrowDown" ~shift:SelectLineDown ~prevent_default:true CursorLineDown;
    binding ~mac:"Cmd-ArrowDown" ~shift:SelectDocEnd CursorDocEnd;
    binding ~mac:"Ctrl-ArrowDown" ~shift:SelectPageDown CursorPageDown;
    binding ~key:"PageUp" ~shift:SelectPageUp CursorPageUp;
    binding ~key:"PageDown" ~shift:SelectPageDown CursorPageDown;
    binding ~key:"Home" ~shift:SelectLineBoundaryBackward ~prevent_default:true
      CursorLineBoundaryBackward;
    binding ~key:"Mod-Home" ~shift:SelectDocStart CursorDocStart;
    binding ~key:"End" ~shift:SelectLineBoundaryForward ~prevent_default:true
      CursorLineBoundaryForward;
    binding ~key:"Mod-End" ~shift:SelectDocEnd CursorDocEnd;
    binding ~key:"Enter" ~shift:InsertNewlineAndIndent InsertNewlineAndIndent;
    binding ~key:"Mod-a" SelectAll;
    binding ~key:"Backspace" ~shift:DeleteCharBackward ~prevent_default:true DeleteCharBackward;
    binding ~key:"Delete" ~prevent_default:true DeleteCharForward;
    binding ~key:"Mod-Backspace" ~mac:"Alt-Backspace" ~prevent_default:true DeleteGroupBackward;
    binding ~key:"Mod-Delete" ~mac:"Alt-Delete" ~prevent_default:true DeleteGroupForward;
    binding ~mac:"Mod-Backspace" ~prevent_default:true DeleteLineBoundaryBackward;
    binding ~mac:"Mod-Delete" ~prevent_default:true DeleteLineBoundaryForward;
  ]
  @ List.map (fun b -> binding ?mac:b.key ?shift:b.shift b.run) emacs_style_keymap

let default_keymap =
  [
    binding ~key:"Alt-ArrowLeft" ~mac:"Ctrl-ArrowLeft" ~shift:SelectSyntaxLeft CursorSyntaxLeft;
    binding ~key:"Alt-ArrowRight" ~mac:"Ctrl-ArrowRight" ~shift:SelectSyntaxRight CursorSyntaxRight;
    binding ~key:"Alt-ArrowUp" MoveLineUp;
    binding ~key:"Shift-Alt-ArrowUp" CopyLineUp;
    binding ~key:"Alt-ArrowDown" MoveLineDown;
    binding ~key:"Shift-Alt-ArrowDown" CopyLineDown;
    binding ~key:"Mod-Alt-ArrowUp" AddCursorAbove;
    binding ~key:"Mod-Alt-ArrowDown" AddCursorBelow;
    binding ~key:"Escape" SimplifySelection;
    binding ~key:"Mod-Enter" InsertBlankLine;
    binding ~key:"Alt-l" ~mac:"Ctrl-l" SelectLine;
    binding ~key:"Mod-i" ~prevent_default:true SelectParentSyntax;
    binding ~key:"Mod-[" IndentLess;
    binding ~key:"Mod-]" IndentMore;
    binding ~key:"Mod-Alt-\\" IndentSelection;
    binding ~key:"Shift-Mod-k" DeleteLine;
    binding ~key:"Shift-Mod-\\" CursorMatchingBracket;
    binding ~key:"Mod-/" ToggleComment;
    binding ~key:"Alt-A" ~mac:"Ctrl-A" ToggleBlockComment;
    binding ~key:"Ctrl-m" ~mac:"Shift-Alt-m" ToggleTabFocusMode;
  ]
  @ standard_keymap

let history_keymap =
  [
    binding ~key:"Mod-z" ~prevent_default:true Undo;
    binding ~key:"Mod-y" ~mac:"Mod-Shift-z" ~prevent_default:true Redo;
    binding ~linux:"Ctrl-Shift-z" ~prevent_default:true Redo;
    binding ~key:"Mod-u" ~prevent_default:true UndoSelection;
    binding ~key:"Alt-u" ~mac:"Mod-Shift-u" ~prevent_default:true RedoSelection;
  ]

let indent_with_tab = binding ~key:"Tab" ~shift:IndentLess IndentMore
