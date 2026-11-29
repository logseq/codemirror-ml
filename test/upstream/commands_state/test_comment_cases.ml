(* Direct fixtures from CodeMirror @codemirror/commands 6.11.2,
   2d2511920a7201ba65e3a9d86e5bd941aef8dc25, test/test-comment.ts
   (MIT, see LICENSE). The numeric fixture ID is the upstream source line. *)

open Codemirror_ml_commands.Command_descriptor

let line_cases token =
  let line_fixtures =
    [
      ("toggles in an empty single selection", 64, ToggleLineComment,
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
      ("toggles comments in a single line when the cursor is at the beginning", 89, ToggleLineComment,
       [
         [ "line 1\n  |line 2\nline 3\n";
           ("line 1\n  " ^ token ^ " |line 2\nline 3\n") ];
       ]);
      ("toggles comments in a single line selection", 94, ToggleLineComment,
       [
         [ ("line 1\n  " ^ token ^ "li|ne |2\nline 3\n");
           "line 1\n  li|ne |2\nline 3\n";
           ("line 1\n  " ^ token ^ " li|ne |2\nline 3\n") ];
       ]);
      ("toggles comments in a multi-line selection", 100, ToggleLineComment,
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
      ("toggles comments in a multi-line multi-range selection", 121, ToggleLineComment,
       [
         [ "\n  lin|e 1\n  line |2\n  line 3\n  l|ine 4\n  line| 5\n";
           ("\n  " ^ token ^ " lin|e 1\n  " ^ token ^ " line |2\n  line 3\n  " ^ token ^ " l|ine 4\n  " ^ token ^ " line| 5\n") ];
       ]);
      ("can handle multiple selections on one line", 126, ToggleLineComment,
       [
         [ "|line| |with| |ranges|";
           (token ^ " |line| |with| |ranges|") ];
       ]);
      ("doesn't include lines in which a selection range ends", 131, ToggleLineComment,
       [
         [ "line| 1\nline 2\n|line 3";
           (token ^ " line| 1\n" ^ token ^ " line 2\n|line 3") ];
       ]);
      ("leaves empty lines alone", 136, ToggleLineComment,
       [
         [ "line| 1\n\nline 3|";
           (token ^ " line| 1\n\n" ^ token ^ " line 3|") ];
       ]);
      ("does comment empty lines with a cursor", 141, ToggleLineComment,
       [
         [ "|\nline 2";
           (token ^ " |\nline 2") ];
       ]);
    ]
  in
  line_fixtures

let block_cases ~opening ~closing =
  let block_fixtures =
    [
      ("toggles block comment in multi-line selection", 158, ToggleBlockComment,
       [
         [ "\n  lin|e 1\n  line 2\n  line 3\n  line |4\n  line 5\n";
           ("\n  lin" ^ opening ^ " |e 1\n  line 2\n  line 3\n  line | " ^ closing ^ "4\n  line 5\n") ];
       ]);
      ("toggles block comment in multi-line multi-range selection", 163, ToggleBlockComment,
       [
         [ "\n  lin|e 1\n  line |2\n  l|ine 3\n  line 4\n  line |5\n";
           ("\n  lin" ^ opening ^ " |e 1\n  line | " ^ closing ^ "2\n  l" ^ opening ^ " |ine 3\n  line 4\n  line | " ^ closing ^ "5\n") ];
       ]);
      ("can toggle comments inside the selection", 168, ToggleBlockComment,
       [
         [ ("|" ^ opening ^ " one\ntwo " ^ closing ^ "| three");
           "|one\ntwo| three";
           (opening ^ " |one\ntwo| " ^ closing ^ " three") ];
       ]);
      ("comments the entire line", 174, ToggleBlockCommentByLine,
       [
         [ "one|\ntwo";
           (opening ^ " one| " ^ closing ^ "\ntwo") ];
       ]);
      ("comments multiple lines", 179, ToggleBlockCommentByLine,
       [
         [ "on|e\nt|wo";
           (opening ^ " on|e\nt|wo " ^ closing) ];
       ]);
      ("joins selected blocks of lines", 184, ToggleBlockCommentByLine,
       [
         [ "on|e\nt|w|o\nth|ree";
           (opening ^ " on|e\nt|w|o\nth|ree " ^ closing) ];
       ]);
      ("doesn't include lines that the selection stops at the start of", 189, ToggleBlockCommentByLine,
       [
         [ "|one\n|two";
           (opening ^ " |one " ^ closing ^ "\n|two") ];
       ]);
      ("does include lines with cursor selection at the start", 193, ToggleBlockCommentByLine,
       [
         [ "|one\ntwo";
           ("|" ^ opening ^ " one " ^ closing ^ "\ntwo") ];
       ]);
    ]
  in
  block_fixtures
