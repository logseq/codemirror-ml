(* Ported from @codemirror/lang-markdown test/test-commands.ts at
   7c1d1986d689b603d4e65e2b578a008321e764b4.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Codemirror_ml_state
open Codemirror_ml_language
module Commands = Codemirror_ml_lang_markdown.Commands
module Keymap = Codemirror_ml_view.Keymap

let insert_newline_continue_markup_cases =
  [
    ( "insertNewlineContinueMarkup doesn't continue anything at the top level",
      [ ("one|", "one|", false, false) ] );
    ( "insertNewlineContinueMarkup doesn't do anything in non-Markdown content",
      [ ("- <div|>", "- <div|>", false, false) ] );
    ( "insertNewlineContinueMarkup can continue blockquotes",
      [ ("> one|", "> one\n> |", false, true) ] );
    ( "insertNewlineContinueMarkup will end blockquotes after two empty lines",
      [ ("> one\n>\n> |", "> one\n\n|", false, true) ] );
    ( "insertNewlineContinueMarkup will end nested blockquotes after two empty \
       lines",
      [ ("> > one\n> >\n> > |", "> > one\n> \n> |", false, true) ] );
    ( "insertNewlineContinueMarkup can continue nested blockquotes",
      [ ("> > one|", "> > one\n> > |", false, true) ] );
    ( "insertNewlineContinueMarkup preserves the absence of a blockquote space",
      [ (">>one|", ">>one\n>>|", false, true) ] );
    ( "insertNewlineContinueMarkup can continue bullet lists with dashes",
      [ (" - one|", " - one\n - |", false, true) ] );
    ( "insertNewlineContinueMarkup can continue bullet lists with asterisks",
      [ (" *  one|", " *  one\n *  |", false, true) ] );
    ( "insertNewlineContinueMarkup can continue bullet lists with plus signs",
      [ ("+ one|", "+ one\n+ |", false, true) ] );
    ( "insertNewlineContinueMarkup can continue ordered lists with dots",
      [ (" 1. one|", " 1. one\n 2. |", false, true) ] );
    ( "insertNewlineContinueMarkup can continue ordered lists with parens",
      [ ("2)  one|", "2)  one\n3)  |", false, true) ] );
    ( "insertNewlineContinueMarkup can continue lists inside blockquotes",
      [ ("> - one|", "> - one\n> - |", false, true) ] );
    ( "insertNewlineContinueMarkup can continue markup for multiple cursors",
      [ ("> one|\n\n- two|", "> one\n> |\n\n- two\n- |", false, true) ] );
    ( "insertNewlineContinueMarkup can continue nested lists",
      [ (" - one\n    1. two|", " - one\n    1. two\n    2. |", false, true) ]
    );
    ( "insertNewlineContinueMarkup will leave space before nested blockquotes",
      [ (" - one\n   > quoted|", " - one\n   > quoted\n   > |", false, true) ]
    );
    ( "insertNewlineContinueMarkup can drop trailing space when pressing enter \
       in a blockquote",
      [ (">  |", ">\n> |", false, true) ] );
    ( "insertNewlineContinueMarkup can move list markup when pressing enter \
       directly after it",
      [ (" - one\n - |", " - one\n\n - |", false, true) ] );
    ( "insertNewlineContinueMarkup will preserve non-tight list after second \
       item",
      [ (" - one\n\n - two|", " - one\n\n - two\n\n - |", false, true) ] );
    ( "insertNewlineContinueMarkup will preserve tight list after second item",
      [ (" - one\n - two|", " - one\n - two\n - |", false, true) ] );
    ( "insertNewlineContinueMarkup exits tight list after second item",
      [ (" - one\n - two\n - |", " - one\n - two\n|", false, true) ] );
    ( "insertNewlineContinueMarkup can drop list markup after an empty line",
      [ (" - one\n\n - |", " - one\n\n|", false, true) ] );
    ( "insertNewlineContinueMarkup deletes the first list marker",
      [ (" - |", "|", false, true) ] );
    ( "insertNewlineContinueMarkup will keep the current ordered list number \
       when moving a marker",
      [ (" 1. one\n 2. |", " 1. one\n\n 2. |", false, true) ] );
    ( "insertNewlineContinueMarkup can move list markup inside a blockquote",
      [ ("> 1. one\n> 2. |", "> 1. one\n>\n> 2. |", false, true) ] );
    ( "insertNewlineContinueMarkup can preserve list tightness inside a \
       blockquote",
      [
        ( "> 1. one\n>\n> 2. two|",
          "> 1. one\n>\n> 2. two\n>\n> 3. |",
          false,
          true );
      ] );
    ( "insertNewlineContinueMarkup renumbers following ordered list items",
      [ ("1. one|\n2. two", "1. one\n2. |\n3. two", false, true) ] );
    ( "insertNewlineContinueMarkup renumbers after removed markers",
      [ ("1. one\n\n2. |\n\n3. three", "1. one\n\n|\n\n2. three", false, true) ]
    );
    ( "insertNewlineContinueMarkup stops renumbering on discontinuities",
      [
        ( "1. one|\n2. two\n3. three\n1. four",
          "1. one\n2. |\n3. two\n4. three\n1. four",
          false,
          true );
      ] );
    ( "insertNewlineContinueMarkup doesn't fire when the cursor is before the \
       markup depth",
      [ ("- a\n|bc", "- a\n|bc", false, false) ] );
    ( "insertNewlineContinueMarkup doesn't fire in lazily continued paragraphs",
      [ ("1. a\nb c|", "1. a\nb c|", false, false) ] );
    ( "insertNewlineContinueMarkup continues list items",
      [ ("- a\n  b|", "- a\n  b\n  |", false, true) ] );
    ( "insertNewlineContinueMarkup continues dedented list items",
      [ ("- hello\nhello|", "- hello\nhello\n|", false, true) ] );
    ( "insertNewlineContinueMarkup can lift out of one list level",
      [ ("1. a\n\n   1. b\n\n   2. |", "1. a\n\n   1. b\n\n2. |", false, true) ]
    );
    ( "insertNewlineContinueMarkup can lift out of one list level and renumber",
      [
        ( "1. a\n\n   1. b\n\n   2. |\n\n2. d",
          "1. a\n\n   1. b\n\n2. |\n\n3. d",
          false,
          true );
      ] );
    ( "insertNewlineContinueMarkup doesn't treat lines with content after the \
       cursor as empty",
      [
        ("1. |x\n2. y", "1.\n2. |x\n3. y", false, true);
        ("1. x\n2. |y", "1. x\n2.\n3. |y", false, true);
      ] );
    ( "insertNewlineContinueMarkup doesn't take effect in fenced code",
      [
        ("- ```foo|", "- ```foo|", false, false);
        ("> - ```foo|", "> - ```foo|", false, false);
      ] );
    ( "insertNewlineContinueMarkup continues nested task lists at the right \
       level",
      [
        ( "- [ ] item 1\n  - [ ] item 1.1|",
          "- [ ] item 1\n  - [ ] item 1.1\n  - [ ] |",
          false,
          true );
      ] );
    ( "insertNewlineContinueMarkup properly indents task lists nested 2 deep",
      [
        ( "- [ ] item 1\n  - [ ] item 1.1\n    - [ ] item 1.1.1|",
          "- [ ] item 1\n  - [ ] item 1.1\n    - [ ] item 1.1.1\n    - [ ] |",
          false,
          true );
      ] );
    ( "insertNewlineContinueMarkup handles tab-indentation",
      [ (" - one\n\t- two|", " - one\n\t- two\n\t- |", true, true) ] );
  ]

let delete_markup_backward_cases =
  [
    ( "deleteMarkupBackward does nothing in regular text",
      [ ("one|", "one|", false, false) ] );
    ( "deleteMarkupBackward does nothing at the top level",
      [ ("one\n|", "one\n|", false, false) ] );
    ( "deleteMarkupBackward can delete blockquote markers",
      [ ("> |", "|", false, true) ] );
    ( "deleteMarkupBackward only deletes one marker at a time",
      [ ("> > |", "> |", false, true) ] );
    ( "deleteMarkupBackward deletes trailing whitespace",
      [ (">   |", "> |", false, true) ] );
    ( "deleteMarkupBackward clears list markers",
      [ (" - one\n - |", " - one\n   |", false, true) ] );
    ( "deleteMarkupBackward removes extra indentation",
      [ ("> - one\n> -    |", "> - one\n> - |", false, true) ] );
    ( "deleteMarkupBackward clears triple-space indentation",
      [ (" - one\n   |", " - one\n|", false, true) ] );
    ( "deleteMarkupBackward clears one level of indentation",
      [ ("- one\n    - two\n      |", "- one\n    - two\n  |", false, true) ] );
    ( "deleteMarkupBackward deletes the first list marker immediately",
      [ (" - |", "|", false, true) ] );
    ( "deleteMarkupBackward clears number markers in one go",
      [ ("1. one\n2. |", "1. one\n   |", false, true) ] );
    ( "deleteMarkupBackward deletes nested list markers",
      [ (" > - |", " > |", false, true) ] );
    ( "deleteMarkupBackward can delete for multiple cursors",
      [ ("> |\n> |\n> |", "|\n|\n|", false, true) ] );
    ( "deleteMarkupBackward does noting in a continued list item",
      [ ("- Foo\n-\n  |Welcome", "- Foo\n-\n  |Welcome", false, false) ] );
    ( "deleteMarkupBackward doesn't delete normal text in continued list items",
      [ ("- \na |b", "- \na |b", false, false) ] );
    ( "deleteMarkupBackward normalizes whitespace on deleting",
      [ ("  - one\n  - |", "  - one\n\t|", true, true) ] );
    ( "deleteMarkupBackward doesn't kick in in a continued paragraph under a \
       quote",
      [ ("> q\nrs|t", "> q\nrs|t", false, false) ] );
  ]

let cursor_marker = Utf16.of_utf8 "|"

let input source =
  let text = Utf16.of_utf8 source in
  let finish = Utf16.length text in
  let rec scan index start chunks cursors count =
    if index = finish then
      let doc =
        Utf16.concat (List.rev (Utf16.sub text start (index - start) :: chunks))
      in
      (doc, Editor_selection.create (List.rev cursors))
    else if Utf16.get text index = 0x7c then
      let cursor = Selection_range.cursor (index - count) in
      let chunk = Utf16.sub text start (index - start) in
      scan (index + 1) (index + 1) (chunk :: chunks) (cursor :: cursors)
        (count + 1)
    else scan (index + 1) start chunks cursors count
  in
  scan 0 0 [] [] 0

let show doc selection =
  let rec chunks start = function
    | [] -> [ Text.slice_string doc ~from:start () ]
    | range :: rest ->
        Text.slice_string doc ~from:start ~to_:(Selection_range.from range) ()
        :: cursor_marker
        :: chunks (Selection_range.to_ range) rest
  in
  chunks 0 (Editor_selection.ranges selection) |> Utf16.concat |> Utf16.to_utf8

let state_with_selection ?(tabs = false) ?(extra = fun _ -> []) doc selection =
  let language = Oracle_syntax.language doc in
  let extensions =
    [
      Language.extension language;
      Facet.of_ Language.parse_clock (fun () -> 0.);
      Facet.of_ Editor_state.allow_multiple_selections true;
    ]
    @ (if tabs then
         [
           Facet.of_ Editor_state.tab_size_facet 4;
           Facet.of_ Indent.indent_unit (Utf16.of_utf8 "\t");
         ]
       else [])
    @ extra language
  in
  let state =
    Editor_state.create ~doc:(Change_set.String doc) ~selection
      ~extensions:(Extension.group extensions)
      ()
  in
  assert (Language.syntax_tree_available state);
  (state, language)

let state ?tabs ?extra text =
  let doc, selection = input text in
  state_with_selection ?tabs ?extra doc selection

let show_result state = function
  | None -> show (Editor_state.doc state) (Editor_state.selection state)
  | Some tr -> show (Transaction.new_doc tr) (Transaction.new_selection tr)

let expect title expected actual =
  if not (String.equal expected actual) then
    failwith (Printf.sprintf "%s: expected %S, got %S" title expected actual)

let run_cases command user_event =
  List.iter (fun (title, examples) ->
      List.iter
        (fun (source, expected, tabs, should_handle) ->
          let state, language = state ~tabs source in
          let transaction = ref None in
          let dispatch tr =
            if Option.is_some !transaction then
              failwith (title ^ ": dispatched twice");
            transaction := Some tr
          in
          let handled = command ~language ~state ~dispatch in
          if handled <> should_handle || handled <> Option.is_some !transaction
          then failwith (title ^ ": unexpected command outcome");
          Option.iter
            (fun tr ->
              if
                not
                  (Transaction.scroll_into_view tr
                  && Transaction.is_user_event tr user_event)
              then failwith (title ^ ": unexpected transaction metadata"))
            !transaction;
          expect title expected (show_result state !transaction))
        examples)

let test_markdown_keymap () =
  let run key source expected fallback_expected =
    let fallback_used = ref false in
    let extra language =
      let fallback ~state:_ ~dispatch:_ =
        fallback_used := true;
        true
      in
      let shortcut =
        Keymap.shortcut (Keymap.stroke (Keymap.key_of_name key)) []
      in
      let later_binding =
        Keymap.state_binding ~key:shortcut
          ~run:(Keymap.state_command fallback)
          ()
      in
      [
        Precedence.high
          (Facet.of_ Keymap.keymap (Commands.markdown_keymap ~language));
        Facet.of_ Keymap.keymap [ later_binding ];
      ]
    in
    let state, _ = state ~extra source in
    let map = Result.get_ok (Keymap.state_map ~platform:Keymap.Other state) in
    let transaction = ref None in
    let event =
      Keymap.
        {
          key = key_of_name key;
          modifiers = no_modifiers;
          base_key = None;
          shifted_key = None;
          is_modifier = false;
        }
    in
    let result =
      Keymap.dispatch_state map (Keymap.create_context ()) ~now_ms:0.
        ~editor:(Keymap.create_editor_id ())
        event
        ~state:(fun () -> state)
        ~dispatch_transaction:(fun tr -> transaction := Some tr)
    in
    assert (
      result.handled && result.prevent_default && not result.stop_propagation);
    assert (!fallback_used = fallback_expected);
    assert (Option.is_some !transaction <> fallback_expected);
    expect (key ^ " keymap") expected (show_result state !transaction)
  in
  run "Enter" "> one|" "> one\n> |" false;
  run "Backspace" "> |" "|" false;
  run "Enter" "one|" "one|" true;
  run "Backspace" "one|" "one|" true

let test_paste_policy () =
  (* Expected transactions verified against the pinned Markdown paste handler. *)
  let cases =
    [
      ( "links the selected text inside emphasis",
        ( "A **🧪word** tail",
          4,
          10,
          Some "www.example.org",
          Some ("A **[🧪word](https://www.example.org)** tail", 5, 11) ) );
      ( "does not link a selection crossing emphasis",
        ("A **🧪word** tail", 0, 6, Some "https://example.org", None) );
      ( "does not insert a link inside a link",
        ( "A [word](https://example.org) tail",
          3,
          7,
          Some "https://elsewhere.org",
          None ) );
      ( "does not link a selection inside embedded HTML",
        ("- <div>", 3, 6, Some "https://example.org", None) );
      ("ignores a URI-only payload", ("one", 0, 3, None, None));
    ]
  in
  List.iter
    (fun (title, (doc, from, to_, plain, expected)) ->
      let state, language =
        state_with_selection (Utf16.of_utf8 doc)
          (Editor_selection.single from ~head:to_)
      in
      let payload =
        Codemirror_ml_view.Clipboard.Clipboard_data
          {
            plain = Option.map Utf16.of_utf8 plain;
            uri_list = Some (Utf16.of_utf8 "https://uri-only.example");
          }
      in
      let actual =
        Codemirror_ml_lang_markdown.Paste.paste_url_as_link ~language ~state
          payload
      in
      match (expected, actual) with
      | None, None -> ()
      | Some (expected_doc, anchor, head), Some tr ->
          expect title expected_doc
            (Transaction.new_doc tr |> Text.to_string |> Utf16.to_utf8);
          let main = Editor_selection.main (Transaction.new_selection tr) in
          assert (
            Selection_range.anchor main = anchor
            && Selection_range.head main = head);
          assert (
            Transaction.scroll_into_view tr
            && Transaction.is_user_event tr "input.paste")
      | _ -> failwith (title ^ ": unexpected paste outcome"))
    cases

let test_paste_event () =
  let open Codemirror_ml_view in
  let doc = Utf16.of_utf8 "one" in
  let state, _ =
    state_with_selection doc (Editor_selection.single 0 ~head:3)
      ~extra:(fun language ->
        [ Codemirror_ml_lang_markdown.Paste.extension ~language ])
  in
  let dispatched = ref [] in
  let view =
    Editor_view.create ~state
      ~dispatch_transactions:(fun transactions _ ->
        dispatched := !dispatched @ transactions;
        Ok ())
      ()
  in
  let run plain =
    let event =
      View_event.create View_event.paste
        (Clipboard.Clipboard_data
           { plain = Some (Utf16.of_utf8 plain); uri_list = None })
    in
    let handled = Editor_view.handle_event view event in
    assert (View_event.default_prevented event = handled);
    handled
  in
  assert (not (run "plain text"));
  assert (!dispatched = []);
  assert (run "https://example.org/path");
  (match !dispatched with
  | [ tr ] ->
      expect "paste event" "[one](https://example.org/path)"
        (Transaction.new_doc tr |> Text.to_string |> Utf16.to_utf8)
  | _ -> failwith "Expected one Markdown paste transaction");
  ignore (Editor_view.destroy view)

let () =
  assert (List.length insert_newline_continue_markup_cases = 40);
  assert (List.length delete_markup_backward_cases = 17);
  run_cases Commands.insert_newline_continue_markup "input"
    insert_newline_continue_markup_cases;
  run_cases Commands.delete_markup_backward "delete"
    delete_markup_backward_cases;
  test_markdown_keymap ();
  test_paste_policy ();
  test_paste_event ();
  print_endline
    "Markdown: 57 upstream command registrations and 3 supplemental tests \
     passed"
