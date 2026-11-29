(* Direct fixtures from CodeMirror @codemirror/commands 6.11.2,
   2d2511920a7201ba65e3a9d86e5bd941aef8dc25, test/test-comment.ts
   (MIT, see LICENSE). The numeric fixture ID is the upstream source line. *)

open Codemirror_ml_commands.Command_descriptor

let line_cases token =
  [
    (64, ToggleLineComment, "toggles in an empty single selection",
     [
       [ ("\nline 1\n  " ^ token ^ " " ^ token ^ " " ^ token ^ " " ^ token ^ "line| 2\nline 3\n");
         ("\nline 1\n  " ^ token ^ " " ^ token ^ " " ^ token ^ "line| 2\nline 3\n");
         ("\nline 1\n  " ^ token ^ " " ^ token ^ "line| 2\nline 3\n");
         ("\nline 1\n  " ^ token ^ "line| 2\nline 3\n");
         "\nline 1\n  line| 2\nline 3\n";
         ("\nline 1\n  " ^ token ^ " line| 2\nline 3\n") ];
       [ ("\nline 1\n  " ^ token ^ "line 2|\nline 3\n");
         "\nline 1\n  line 2|\nline 3\n";
         ("\nline 1\n  " ^ token ^ " line 2|\nline 3\n") ];
       [ ("\nline 1\n|  " ^ token ^ "line 2\nline 3\n");
         "\nline 1\n|  line 2\nline 3\n";
         ("\nline 1\n|  " ^ token ^ " line 2\nline 3\n") ];
       [ ("\nline 1\n|" ^ token ^ "\nline 3\n");
         "\nline 1\n|\nline 3\n";
         ("\nline 1\n" ^ token ^ " |\nline 3\n") ];
       [ ("\nline 1\n line 2\nline 3\n|" ^ token);
         "\nline 1\n line 2\nline 3\n|";
         ("\nline 1\n line 2\nline 3\n" ^ token ^ " |") ];
     ]);
    (89, ToggleLineComment, "toggles comments in a single line when the cursor is at the beginning",
     [
       [ "line 1\n  |line 2\nline 3\n";
         ("line 1\n  " ^ token ^ " |line 2\nline 3\n") ];
     ]);
    (94, ToggleLineComment, "toggles comments in a single line selection",
     [
       [ ("line 1\n  " ^ token ^ "li|ne |2\nline 3\n");
         "line 1\n  li|ne |2\nline 3\n";
         ("line 1\n  " ^ token ^ " li|ne |2\nline 3\n") ];
     ]);
    (100, ToggleLineComment, "toggles comments in a multi-line selection",
     [
       [ ("\n  " ^ token ^ "lin|e 1\n  " ^ token ^ "  line 2\n  " ^ token ^ " line |3\n");
         "\n  lin|e 1\n   line 2\n  line |3\n";
         ("\n  " ^ token ^ " lin|e 1\n  " ^ token ^ "  line 2\n  " ^ token ^ " line |3\n") ];
       [ ("\n  " ^ token ^ "lin|e 1\n  " ^ token ^ "  line 2\n   line 3\n  " ^ token ^ " li|ne 4\n");
         ("\n  " ^ token ^ " " ^ token ^ "lin|e 1\n  " ^ token ^ " " ^ token ^ "  line 2\n  " ^ token ^ "  line 3\n  " ^ token ^ " " ^ token ^ " li|ne 4\n") ];
       [ ("\n  " ^ token ^ " lin|e 1\n\n  " ^ token ^ " line |3\n");
         "\n  lin|e 1\n\n  line |3\n" ];
       [ ("\n  " ^ token ^ " lin|e 1\n     \n  " ^ token ^ " line |3\n");
         "\n  lin|e 1\n     \n  line |3\n" ];
       [ ("\n|\n  " ^ token ^ " line 2\n    | \n");
         "\n|\n  line 2\n    | \n" ];
       [ "\n|\n\n    | \n";
         "\n|\n\n    | \n" ];
     ]);
    (121, ToggleLineComment, "toggles comments in a multi-line multi-range selection",
     [
       [ "\n  lin|e 1\n  line |2\n  line 3\n  l|ine 4\n  line| 5\n";
         ("\n  " ^ token ^ " lin|e 1\n  " ^ token ^ " line |2\n  line 3\n  " ^ token ^ " l|ine 4\n  " ^ token ^ " line| 5\n") ];
     ]);
    (126, ToggleLineComment, "can handle multiple selections on one line",
     [
       [ "|line| |with| |ranges|";
         (token ^ " |line| |with| |ranges|") ];
     ]);
    (131, ToggleLineComment, "doesn't include lines in which a selection range ends",
     [
       [ "line| 1\nline 2\n|line 3";
         (token ^ " line| 1\n" ^ token ^ " line 2\n|line 3") ];
     ]);
    (136, ToggleLineComment, "leaves empty lines alone",
     [
       [ "line| 1\n\nline 3|";
         (token ^ " line| 1\n\n" ^ token ^ " line 3|") ];
     ]);
    (141, ToggleLineComment, "does comment empty lines with a cursor",
     [
       [ "|\nline 2";
         (token ^ " |\nline 2") ];
     ]);
  ]

let block_cases ~opening ~closing =
  [
    (158, ToggleBlockComment, "toggles block comment in multi-line selection",
     [
       [ "\n  lin|e 1\n  line 2\n  line 3\n  line |4\n  line 5\n";
         ("\n  lin" ^ opening ^ " |e 1\n  line 2\n  line 3\n  line | " ^ closing ^ "4\n  line 5\n") ];
     ]);
    (163, ToggleBlockComment, "toggles block comment in multi-line multi-range selection",
     [
       [ "\n  lin|e 1\n  line |2\n  l|ine 3\n  line 4\n  line |5\n";
         ("\n  lin" ^ opening ^ " |e 1\n  line | " ^ closing ^ "2\n  l" ^ opening ^ " |ine 3\n  line 4\n  line | " ^ closing ^ "5\n") ];
     ]);
    (168, ToggleBlockComment, "can toggle comments inside the selection",
     [
       [ ("|" ^ opening ^ " one\ntwo " ^ closing ^ "| three");
         "|one\ntwo| three";
         (opening ^ " |one\ntwo| " ^ closing ^ " three") ];
     ]);
    (174, ToggleBlockCommentByLine, "comments the entire line",
     [
       [ "one|\ntwo";
         (opening ^ " one| " ^ closing ^ "\ntwo") ];
     ]);
    (179, ToggleBlockCommentByLine, "comments multiple lines",
     [
       [ "on|e\nt|wo";
         (opening ^ " on|e\nt|wo " ^ closing) ];
     ]);
    (184, ToggleBlockCommentByLine, "joins selected blocks of lines",
     [
       [ "on|e\nt|w|o\nth|ree";
         (opening ^ " on|e\nt|w|o\nth|ree " ^ closing) ];
     ]);
    (189, ToggleBlockCommentByLine, "doesn't include lines that the selection stops at the start of",
     [
       [ "|one\n|two";
         (opening ^ " |one " ^ closing ^ "\n|two") ];
     ]);
    (193, ToggleBlockCommentByLine, "does include lines with cursor selection at the start",
     [
       [ "|one\ntwo";
         ("|" ^ opening ^ " one " ^ closing ^ "\ntwo") ];
     ]);
  ]
