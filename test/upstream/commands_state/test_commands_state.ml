(* Adapted from CodeMirror @codemirror/commands 6.11.2 at
   2d2511920a7201ba65e3a9d86e5bd941aef8dc25 (MIT, see LICENSE). *)

open Codemirror_ml_state
open Codemirror_ml_commands

let check label condition = if not condition then failwith label
let utf16 = Utf16.of_utf8

let multiple = Facet.of_ Editor_state.allow_multiple_selections true

let make_state ?(extensions = []) doc selection =
  Editor_state.create ~doc:(Change_set.String doc) ~selection
    ~extensions:(Extension.group (multiple :: extensions)) ()

type markup = Mixed | Paired

let parse markup source =
  let text = Utf16.to_code_units (utf16 source) in
  let ranges = ref [] and delimiters = ref [] and start = ref None in
  let contents = Array.make (Array.length text) 0 in
  let pos = ref 0 in
  Array.iter
    (fun unit ->
      match markup, unit with
      | Mixed, 124 -> ranges := Selection_range.cursor !pos :: !ranges
      | Mixed, 60 -> start := Some !pos
      | Mixed, 62 ->
          ranges := Selection_range.undirectional ~from:(Option.get !start) !pos :: !ranges;
          start := None
      | Paired, 124 -> delimiters := !pos :: !delimiters
      | _ -> contents.(!pos) <- unit; incr pos)
    text;
  let rec pair = function
    | [] -> []
    | [ pos ] -> [ Selection_range.cursor pos ]
    | anchor :: head :: rest -> Selection_range.range ~anchor head :: pair rest
  in
  let ranges = match markup with Mixed -> List.rev !ranges | Paired -> pair (List.rev !delimiters) in
  let selection = match ranges with [] -> Editor_selection.single 0 | _ -> Editor_selection.create ranges in
  (Utf16.of_code_units (Array.sub contents 0 !pos), selection)

let run_command command state =
  let execute = Option.get (Command_state.find command) in
  let transaction = ref None in
  let dispatch tr =
    check "command dispatched more than once" (Option.is_none !transaction);
    transaction := Some tr
  in
  let handled = execute ~state ~dispatch in
  (handled, !transaction)

let execute command state =
  match run_command command state with
  | true, Some transaction -> transaction
  | _ -> failwith (Command_descriptor.name command ^ " did not dispatch")

let run_state command state =
  match run_command command state with _, None -> state | _, Some tr -> Transaction.state tr

let expect ?(selection = true) markup label expected state =
  let doc, expected_selection = parse markup expected in
  let actual_doc = Text.to_string (Editor_state.doc state) in
  if not (Utf16.equal doc actual_doc) then
    failwith
      (Printf.sprintf "%s\nexpected document %S\nactual document   %S" label
         (Utf16.to_utf8 doc) (Utf16.to_utf8 actual_doc));
  if selection then
    check (label ^ ": selection endpoints")
      (Editor_selection.equal expected_selection (Editor_state.selection state) ())

let indent_unit text =
  match Command_state.indent_unit (utf16 text) with Ok ext -> ext | Error _ -> failwith "invalid indent unit"

let direct_editing () =
  List.iter
    (fun (line, command, tab_unit, title, input, expected) ->
      let label = Printf.sprintf "test-commands.ts:%d %s" line title in
      let extensions = if tab_unit then [ indent_unit "\t" ] else [] in
      let doc, selection = parse Mixed input in
      let state = make_state ~extensions doc selection |> run_state command in
      expect ~selection:(command <> Command_descriptor.DeleteTrailingWhitespace) Mixed label expected state)
    Test_command_cases.direct_cases

let syntax_selection_cases =
  [ (57, "if (0)\nfoo()|", "if (0)\n  foo()|", [ 2 ]);
    (60, "if (0)\n | foo()", "if (0)\n  |foo()", [ 2 ]);
    (63, "if (0) {\n<one\ntwo\nthree>\n}", "if (0) {\n  <one\n  two\n  three>\n}", [ 2; 2; 2 ]);
    (66, "<{\n{\n{\n{}\n}\n}\n}>", "<{\n  {\n    {\n      {}\n    }\n  }\n}>", []) ]

let syntax_break_cases =
  [ (90, "{|", "{\n  |", [ (2, false) ], None);
    (93, "{|\n  foo()|", "{\n  |\n  foo()\n  |", [ (2, false); (2, false) ], None);
    (96, "{|two", "{\n  |two", [ (2, false) ], None);
    (99, "    |", "\n|", [ (0, false) ], None);
    (102, "{<one>two", "{\n  |two", [ (2, false) ], None);
    (105, "let x = [|]", "let x = [\n  |\n]", [ (2, true) ], None);
    (108, "{\n  foo(|)", "{\n  foo(\n    |\n  )", [ (4, true) ], None);
    (111, "foo( | )", "foo(\n  |\n)", [ (2, true) ], Some { Command_pure_edit.from = 4; to_ = 6 });
    (114, "foo(\n  |\n)", "foo(\n\n  |\n)", [ (2, false) ], None) ]

let syntax_indentation () =
  let run line command ~extensions input expected =
    let doc, selection = parse Mixed input in
    let label = Printf.sprintf "test-commands.ts:%d (injected indentation)" line in
    run_state command (make_state ~extensions doc selection) |> expect Mixed label expected
  in
  List.iter
    (fun (line, input, expected, columns) ->
      (* Syntax parsing is outside these fixtures. For the relative indentation
         case, each simulated language decision uses the overrides from the
         preceding selected lines. *)
      let remaining = ref columns in
      let service state = function
        | Command_state.Simulated_break _ -> failwith "expected a selected line"
        | Selected_line { line_start; previous } when line = 66 ->
            if line_start = 0 then Some 0
            else
              let doc = Editor_state.doc state in
              let before = Text.line_at doc (line_start - 1) and current = Text.line_at doc line_start in
              let columns = if before.from = 0 then 0 else Option.get (previous ~line_start:before.from) in
              Some (columns + if Utf16.get current.text 0 = 125 then -2 else 2)
        | Selected_line _ ->
            match !remaining with
            | columns :: rest -> remaining := rest; Some columns
            | [] -> failwith "unexpected indentation request"
      in
      let extensions = [ Facet.of_ Command_state.indentation_service service ] in
      run line Command_descriptor.IndentSelection ~extensions input expected;
      check "all selected-line requests executed" (!remaining = []))
    syntax_selection_cases;
  List.iter
    (fun (line, input, expected, requests, gap) ->
      let remaining = ref requests in
      let indentation _ = function
        | Command_state.Selected_line _ -> failwith "expected a simulated line break"
        | Simulated_break { double; _ } ->
            match !remaining with
            | (column, expected_double) :: rest ->
                check "simulated line break double flag" (double = expected_double);
                remaining := rest;
                Some column
            | [] -> failwith "unexpected simulated line break"
      in
      let bracket_gap _ ~pos =
        match gap with
        | Some (span : Command_pure_edit.span) when span.from <= pos && pos <= span.to_ -> gap
        | _ -> None
      in
      let extensions =
        [ Facet.of_ Command_state.indentation_service indentation;
          Facet.of_ Command_state.matching_bracket_gap bracket_gap ]
      in
      run line Command_descriptor.InsertNewlineAndIndent ~extensions input expected;
      check "all simulated break requests executed" (!remaining = []))
    syntax_break_cases

let comment_config tokens =
  let provider _ _ _ = [ [ Editor_state.Language_data.Value (Comment.tokens, tokens) ] ] in
  Facet.of_ Editor_state.language_data provider

let line_config token = Comment.{ line = Some (utf16 token); block = None }
let block_config opening closing =
  Comment.{ line = None; block = Some { opening = utf16 opening; closing = utf16 closing } }

let comment_fixtures () =
  let check_chains language tokens cases =
    List.iter
      (fun (title, line, command, chains) ->
        let label = Printf.sprintf "test-comment.ts:%d %s %s" line language title in
        List.iter
          (function
            | [ ] | [ _ ] -> failwith "empty comment toggle chain"
            | input :: rest ->
                let doc, selection = parse Paired input in
                let initial = make_state ~extensions:[ comment_config tokens ] doc selection in
                let back = List.nth (input :: rest) (List.length rest - 1) in
                List.fold_left
                  (fun state expected ->
                    let state = run_state command state in
                    expect Paired label expected state;
                    state)
                  initial (rest @ [ back ])
                |> ignore)
          chains)
      cases
  in
  List.iter
    (fun token -> check_chains token (line_config token) (Test_comment_cases.line_cases token))
    [ "//"; "#" ];
  List.iter
    (fun (opening, closing) ->
      let cases = Test_comment_cases.block_cases ~opening ~closing in
      check_chains opening (block_config opening closing) cases)
    [ ("/*", "*/"); ("<!--", "-->") ]

let mixed_language () =
  let mixed_language_fixture =
    (207,
     "<script>\n  // This is a |line comment\n  console.log(\"Hello\");\n</script>\n<!-- HTML only provides block comments -->",
     "<script>\n  This is a |line comment\n  console.log(\"Hello\");\n</script>\n<!-- HTML only provides block comments -->")
  in
  let line, fixture, expected = mixed_language_fixture in
  let doc, selection = parse Paired fixture in
  let provider state pos side =
    let line = Text.line_at (Editor_state.doc state) pos in
    let tokens = if side = Editor_state.Language_data.After && line.number = 2 then
        line_config "//" else block_config "<!--" "-->" in
    [ [ Editor_state.Language_data.Value (Comment.tokens, tokens) ] ]
  in
  make_state ~extensions:[ Facet.of_ Editor_state.language_data provider ] doc selection
  |> run_state Command_descriptor.ToggleLineComment
  |> expect Paired (Printf.sprintf "test-comment.ts:%d mixed-language token service" line) expected

let utf16_split_line () =
  let doc = Utf16.of_code_units [| 0xd800; 0x61; 0xd83d; 0xde00; 0xdc00 |] in
  let selection =
    Editor_selection.create ~main_index:1
      [ Selection_range.cursor 1; Selection_range.cursor 4 ]
  in
  let state =
    Editor_state.create ~doc:(Change_set.String doc) ~selection
      ~extensions:(Facet.of_ Editor_state.allow_multiple_selections true) ()
  in
  let tr = execute Command_descriptor.SplitLine state in
  assert (Transaction.is_user_event tr "input" && Transaction.scroll_into_view tr);
  assert (Utf16.to_code_units (Text.to_string (Transaction.new_doc tr)) =
          [| 0xd800; 0x0a; 0x61; 0xd83d; 0xde00; 0x0a; 0xdc00 |]);
  let selection = Transaction.new_selection tr in
  assert (Editor_selection.main_index selection = 1);
  assert (List.map Selection_range.head (Editor_selection.ranges selection) = [ 1; 5 ])

let initial ?extensions source =
  let doc, selection = parse Mixed source in
  make_state ?extensions doc selection

let metadata event scroll tr =
  check "command user event" (Transaction.annotation tr Transaction.user_event = Some event);
  check "command scroll policy" (Transaction.scroll_into_view tr = scroll)

let logical_motion () =
  let open Command_descriptor in
  let doc = Utf16.of_code_units [| 0xd800; 0xd83d; 0xde00; 0xdc00; 10; 0x61; 0x0300 |] in
  let selection =
    Editor_selection.create ~main_index:1 [ Selection_range.cursor 1; Selection_range.cursor 5 ]
  in
  let start = make_state doc selection in
  let check_ranges heads assoc tr =
    metadata "select" true tr;
    let selection = Transaction.new_selection tr in
    check "logical motion retains primary range" (Editor_selection.main_index selection = 1);
    check "logical UTF-16 motion across graphemes and line breaks"
      (List.map Selection_range.head (Editor_selection.ranges selection) = heads);
    check "logical cursor association"
      (List.for_all (fun range -> Selection_range.assoc range = assoc) (Editor_selection.ranges selection))
  in
  let next = execute CursorCharForwardLogical start in
  check_ranges [ 3; 7 ] (-1) next;
  check_ranges [ 1; 5 ] 1 (execute CursorCharBackwardLogical (Transaction.state next));
  check_ranges [ 0; 4 ] 1 (execute CursorCharBackwardLogical start);
  let edge = initial "a|" in
  let affined = execute CursorCharForwardLogical edge |> Transaction.state in
  check "same-position affinity update"
    (Selection_range.assoc (Editor_selection.main (Editor_state.selection affined)) = -1);
  check "forward cursor no-op after affinity update"
    (run_command CursorCharForwardLogical affined = (false, None));
  check "extend at end ignores association" (run_command SelectCharForwardLogical edge = (false, None));
  let backwards = execute SelectCharBackwardLogical (initial "a<bc>d") in
  let main = Editor_selection.main (Transaction.new_selection backwards) in
  check "extending an undirectional range reorients it before moving"
    (Selection_range.anchor main = 3 && Selection_range.head main = 0 && Selection_range.assoc main = 1);
  let forwards = execute SelectCharForwardLogical (initial "a<bc>d") in
  let main = Editor_selection.main (Transaction.new_selection forwards) in
  check "forward extension keeps the directional anchor"
    (Selection_range.anchor main = 1 && Selection_range.head main = 4)

let document_selection () =
  let open Command_descriptor in
  let doc = utf16 "aa\nbb\ncc\ndd" in
  let selection =
    Editor_selection.create ~main_index:1
      [ Selection_range.range ~anchor:1 3; Selection_range.cursor 10 ]
  in
  let state = make_state doc selection in
  let tr = execute SelectLine state in
  metadata "select" false tr;
  let selection = Transaction.new_selection tr in
  check "line selection excludes line starting at range end"
    (Editor_selection.main_index selection = 0
     && List.map (fun range -> Selection_range.from range, Selection_range.to_ range)
          (Editor_selection.ranges selection) = [ (0, 3); (9, 11) ]);
  check "line selection is undirectional"
    (List.for_all Selection_range.is_undirectional (Editor_selection.ranges selection));
  List.iter
    (fun (command, anchor, head, scroll) ->
      let tr = execute command state in
      metadata "select" scroll tr;
      check "document selection uses only the main range or full document"
        (Editor_selection.equal (Transaction.new_selection tr) (Editor_selection.single ~head anchor) ()))
    [ (CursorDocStart, 0, 0, true); (CursorDocEnd, 11, 11, true); (SelectDocStart, 10, 0, true);
      (SelectDocEnd, 10, 11, true); (SelectAll, 0, 11, false); (SimplifySelection, 10, 10, true) ];
  let tr = execute SimplifySelection (initial "a<bc>d") in
  check "simplify selection collapses to head"
    (Editor_selection.equal (Transaction.new_selection tr) (Editor_selection.single 3) ());
  check "simplify cursor no-op" (run_command SimplifySelection (initial "a|") = (false, None))

let copy_lines () =
  let open Command_descriptor in
  let source = initial "a<b\nc>d\nef" in
  let up = execute CopyLineUp source and down = execute CopyLineDown source in
  metadata "input.copyline" true up;
  metadata "input.copyline" true down;
  expect Mixed "copy selects the top copy" "a<b\nc>d\nab\ncd\nef" (Transaction.state up);
  expect Mixed "copy selects the bottom copy" "ab\ncd\na<b\nc>d\nef" (Transaction.state down);
  let crlf = Facet.of_ Editor_state.line_separator (utf16 "\r\n") in
  let state = make_state ~extensions:[ crlf ] (utf16 "ab\r\ncd\r\nef")
      (Editor_selection.single ~head:4 0) in
  let tr = execute CopyLineDown state in
  check "copy inserts LF inside the copied block when CRLF is configured"
    (Text.lines (Transaction.new_doc tr) = 4
     && Utf16.equal (Text.to_string (Transaction.new_doc tr)) (utf16 "ab\ncd\nab\ncd\nef")
     && Editor_selection.equal (Transaction.new_selection tr) (Editor_selection.single ~head:10 6) ())

let transpose_across_boundaries () =
  let open Command_descriptor in
  let tr = execute TransposeChars (initial "ab|\ncd") in
  metadata "move.character" true tr;
  expect Mixed "transpose across a line break" "a\nb|cd" (Transaction.state tr);
  let doc = Utf16.of_code_units [| 0x61; 0xd800; 0xd83d; 0xde00; 0xdc00; 0x7a |] in
  let tr = execute TransposeChars (make_state doc (Editor_selection.single 2)) in
  check "transpose uses grapheme boundaries and preserves raw units"
    (Utf16.to_code_units (Text.to_string (Transaction.new_doc tr))
     = [| 0x61; 0xd83d; 0xde00; 0xd800; 0xdc00; 0x7a |]);
  check "transpose does not dispatch at the boundary" (run_command TransposeChars (initial "|a") = (false, None))

let delete_groups () =
  let open Command_descriptor in
  let custom_word_chars =
    [ [ Editor_state.Language_data.Value (Editor_state.Language_data.word_chars, utf16 "-") ] ]
  in
  let word_chars _ _ _ = custom_word_chars in
  let state = make_state ~extensions:[ Facet.of_ Editor_state.language_data word_chars ]
      (utf16 "ab-cd ef")
      (Editor_selection.create ~main_index:1 [ Selection_range.cursor 0; Selection_range.range ~anchor:3 7 ])
  in
  let tr = execute DeleteGroupForward state in
  expect Mixed "overlapping group edits map and coalesce selections" "|f" (Transaction.state tr);
  metadata "delete.forward" true tr;
  check "positional deletion has no announcement" (Transaction.effects tr = []);
  let position_dependent _ pos _ =
    if pos = 0 then custom_word_chars else []
  in
  initial ~extensions:[ Facet.of_ Editor_state.language_data position_dependent ] "|-foo |-bar"
  |> run_state DeleteGroupForward
  |> expect Mixed "each group uses word characters at its own original cursor" "| |bar";
  let phrases = Facet.of_ Editor_state.phrases [ ("Selection deleted", "Lost") ] in
  let tr = execute DeleteGroupBackward (initial ~extensions:[ phrases ] "ab <cd> ef") in
  metadata "delete.selection" true tr;
  check "the pure selection deletion announcement is localized"
    (List.find_map (State_effect.get Command_state.announce) (Transaction.effects tr) = Some "Lost");
  check "the deletion cursor attaches to preceding text"
    (Selection_range.assoc (Editor_selection.main (Transaction.new_selection tr)) = -1);
  let cancel = Facet.of_ Editor_state.change_filter (fun _ -> Editor_state.Cancel) in
  let tr = execute DeleteGroupForward (initial ~extensions:[ cancel ] "|abc") in
  check "accepted commands dispatch through the state change filter"
    (not (Transaction.doc_changed tr) && Transaction.is_user_event tr "delete.forward");
  check "group deletion at the edge is unhandled"
    (run_command DeleteGroupForward (initial "abc|") = (false, None))

let blank_line () =
  let tr = execute Command_descriptor.InsertBlankLine (initial "<A\n  B > rest\nC") in
  metadata "input" true tr;
  expect Mixed "blank line uses the final selected line's indentation" "A\n  B  rest\n  |\nC"
    (Transaction.state tr)

let read_only_and_indent_noops () =
  let open Command_descriptor in
  let read_only = Facet.of_ Editor_state.read_only_facet true in
  let cursor = initial ~extensions:[ read_only ] "a|bc" in
  let selection = initial ~extensions:[ read_only ] "<a>bc" in
  List.iter
    (fun command ->
      check (name command ^ " read-only guard") (run_command command selection = (false, None)))
    [ SplitLine; TransposeChars; InsertTab; InsertBlankLine; InsertNewlineAndIndent;
      MoveLineDown; CopyLineDown; DeleteTrailingWhitespace; DeleteGroupForward;
      IndentMore; IndentLess; IndentSelection ];
  List.iter
    (fun (command, expected) ->
      let tr = execute command cursor in
      metadata "input" true tr;
      expect Mixed "upstream unguarded insertion" expected (Transaction.state tr))
    [ (InsertTab, "a\t|bc"); (InsertNewline, "a\n|bc"); (InsertNewlineKeepIndent, "a\n|bc") ];
  let state = initial "text|" in
  check "indent selection returns true without dispatching when unchanged"
    (run_command IndentSelection state = (true, None));
  let tr = execute IndentLess state in
  metadata "delete.dedent" false tr;
  check "dedent dispatches a selection even without edits"
    (not (Transaction.doc_changed tr) && Option.is_some (Transaction.selection tr));
  let tr = execute InsertTab (initial "<a>bc") in
  metadata "input.indent" false tr;
  expect Mixed "Tab indents a nonempty selection" "  <a>bc" (Transaction.state tr)

let comment_modes () =
  let open Command_descriptor in
  let check_steps tokens source steps =
    let state = initial ~extensions:[ comment_config tokens ] source in
    List.fold_left
      (fun state (command, expected) ->
        let next = run_state command state in
        expect Mixed (name command) expected next;
        next)
      state steps |> ignore
  in
  check_steps (line_config "//") "a|bc"
    [ (LineComment, "// a|bc"); (LineComment, "// a|bc"); (LineUncomment, "a|bc");
      (ToggleComment, "// a|bc") ];
  check_steps (block_config "/*" "*/") "a<b>c"
    [ (BlockComment, "a/* <b> */c"); (BlockUncomment, "a<b>c") ];
  check_steps (block_config "/*" "*/") "a|bc"
    [ (ToggleComment, "/* a|bc */"); (ToggleComment, "a|bc") ];
  let read_only = Facet.of_ Editor_state.read_only_facet true in
  let state = initial ~extensions:[ read_only; comment_config (line_config "//") ] "|abc" in
  check "comment commands respect read-only" (run_command ToggleComment state = (false, None))

let partial_line_move () =
  let open Command_descriptor in
  let state =
    make_state (utf16 "A\nB\nC\nD")
      (Editor_selection.create ~main_index:1 [ Selection_range.cursor 0; Selection_range.cursor 6 ])
  in
  let tr = execute MoveLineDown state in
  metadata "move.line" true tr;
  (* The upstream transaction reports an out-of-bounds main index here.
     This state can only represent a valid main range. *)
  expect Mixed "move drops the immovable range and retains a valid main" "B\n|A\nC\nD" (Transaction.state tr)

let indentation_separator () =
  let open Command_descriptor in
  let check_line_insert extensions expected_lines expected_pos =
    let tr = execute IndentMore (initial ~extensions "a|bc") in
    metadata "input.indent" false tr;
    check "indentation insertion uses the configured line separator"
      (Text.lines (Transaction.new_doc tr) = expected_lines);
    check "mapped indentation selection uses the parsed insertion length"
      (Selection_range.head (Editor_selection.main (Transaction.new_selection tr)) = expected_pos)
  in
  check_line_insert [ indent_unit "\r\r" ] 3 3;
  check_line_insert [ Facet.of_ Editor_state.line_separator (utf16 "  ") ] 2 2;
  let service _ = function
    | Command_state.Simulated_break { pos = 1; double = true } -> Some 0
    | _ -> failwith "expected a double break at the rendered bracket pair"
  in
  let extensions =
    [ Facet.of_ Editor_state.line_separator (utf16 "()");
      Facet.of_ Command_state.indentation_service service ]
  in
  let tr = execute InsertNewlineAndIndent (initial ~extensions "a|()b") in
  check "an adjacent rendered bracket pair explodes across a custom separator"
    (Text.lines (Transaction.new_doc tr) = 4)

let additional_cases =
  [ utf16_split_line; logical_motion; document_selection; copy_lines; transpose_across_boundaries;
    delete_groups; blank_line; read_only_and_indent_noops; comment_modes; partial_line_move;
    indentation_separator ]

let () =
  direct_editing ();
  syntax_indentation ();
  comment_fixtures ();
  mixed_language ();
  List.iter (fun run -> run ()) additional_cases;
  Printf.printf "%d direct upstream editing, %d with injected indentation, 34 direct comment, 1 injected mixed-language and %d additional Commands contract groups passed\n"
    (List.length Test_command_cases.direct_cases)
    (List.length syntax_selection_cases + List.length syntax_break_cases)
    (List.length additional_cases)
