(* Adapted from CodeMirror LSP Client 6.3.1 test/webtest-client.ts (MIT).
   Copyright (C) 2025 by Marijn Haverbeke <marijn@haverbeke.berlin> and others. *)

open Codemirror_ml_lsp_client
open Json_rpc
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Editor = View.Editor_view

let method_ = "textDocument/completion"
let check = Fixture.check

let position line character =
  Object [ ("line", Int line); ("character", Int character) ]

let range start end_ = Object [ ("start", start); ("end", end_) ]

let text_edit range new_text =
  Object [ ("range", range); ("newText", String new_text) ]

let result line character =
  let active_range =
    range (position line (character - 1)) (position line character)
  in
  let additional line text =
    let at = position line 0 in
    Array [ text_edit (range at at) text ]
  in
  Object
    [
      ("isIncomplete", Bool true);
      ("itemDefaults", Object [ ("editRange", active_range) ]);
      ( "items",
        Array
          [
            Object
              [
                ("label", String "one");
                ("kind", Int 14);
                ("commitCharacters", Array [ String "." ]);
                ("textEdit", text_edit active_range "one!");
              ];
            Object
              [
                ("label", String "ookay");
                ("kind", Int 7);
                ("documentation", String "`code` stuff");
                ("insertText", String "okay");
              ];
            Object
              [
                ("label", String "fn");
                ("kind", Int 3);
                ("insertText", String "fn(${1:\\$arg})$0");
                ("insertTextFormat", Int 2);
              ];
            Object
              [
                ("label", String "Bar");
                ("kind", Int 7);
                ("insertText", String "Bar");
                ("additionalTextEdits", additional 0 "use Bar;\n");
              ];
            Object
              [
                ("label", String "Zap");
                ("kind", Int 7);
                ("insertText", String "Zap");
                ("additionalTextEdits", additional 2 "MID\n");
              ];
          ] );
    ]

let editor ?(host = Completion.default_host) fixture ~doc ~cursor =
  let extensions =
    Completion.server_completion ~host ~interaction_delay:0
      ~activate_on_typing_delay:10 ()
  in
  let view = Fixture.editor fixture ~doc ~extensions () in
  let selection = State.Editor_selection.single cursor in
  check
    (Editor.dispatch_specs view [ State.Transaction.spec ~selection () ] = Ok ())
    "Could not place cursor";
  view

let setup () =
  let capabilities =
    Object
      [
        ("textDocumentSync", Int 2);
        ( "completionProvider",
          Object [ ("triggerCharacters", Array [ String "," ]) ] );
      ]
  in
  Fixture.create ~capabilities ()

let answer fixture ~line ~character =
  let request = Fixture.take_request fixture ~method_ in
  let expected_position = position line character in
  (match request.params with
  | Some (Object fields) ->
      check
        (List.assoc_opt "position" fields = Some expected_position)
        "Wrong request position";
      let expected_context = Object [ ("triggerKind", Int 1) ] in
      check
        (List.assoc_opt "context" fields = Some expected_context)
        "Wrong completion trigger kind"
  | _ -> failwith "Missing completion request parameters");
  Fixture.reply fixture request (result line character)

let start fixture view ~line ~character =
  check (Completion.start_completion view) "Could not start completion";
  Fixture.advance fixture 50;
  answer fixture ~line ~character

let labels view =
  Completion.current_completions view
  |> List.map (fun (item : Completion.item) ->
      Text.encode (State.Utf16.of_code_units item.label))

let accept view expected =
  check (Completion.accept_completion view) "Could not accept completion";
  check
    (Fixture.contents view = expected)
    "Unexpected editor text after accepting completion"

let keydown view name =
  let event =
    View.Keymap.
      {
        key = key_of_name name;
        modifiers = no_modifiers;
        base_key = None;
        shifted_key = None;
        is_modifier = false;
      }
  in
  Editor.handle_event view
    (View.View_event.create View.Keymap.keydown (View.Keymap.Other, event))

let server_completions () =
  let fixture = setup () in
  let popup = ref None in
  let host =
    { Completion.default_host with show = (fun _ data -> popup := data) }
  in
  let view = editor ~host fixture ~doc:"..o" ~cursor:3 in
  start fixture view ~line:0 ~character:3;
  check (labels view = [ "one"; "ookay" ]) "Expected ranked server completions";
  accept view "..one!";
  let changes =
    State.Change_set.Edit
      {
        from = 6;
        to_ = None;
        insert = Some (String (State.Utf16.of_utf8 "\no"));
      }
  in
  let selection = State.Editor_selection.single 8 in
  check
    (Editor.dispatch_specs view
       [
         State.Transaction.spec ~changes ~selection ~user_event:"input.type" ();
       ]
    = Ok ())
    "Could not type a new prefix";
  Fixture.advance fixture 9;
  check
    (not
       (List.exists
          (function Request req -> req.method_ = method_ | _ -> false)
          (Fixture.take_sent fixture)))
    "Implicit completion should wait for the typing debounce";
  Fixture.advance fixture 1;
  answer fixture ~line:1 ~character:1;
  check
    (List.length (labels view) = 2)
    "Typing did not populate the completion popup";
  check (keydown view "ArrowDown") "Could not move the completion selection";
  (match !popup with
  | Some { selected = 1; documentation = Some info; _ } ->
      check
        (List.mem "cm-lsp-completion-documentation" info.classes)
        "Missing completion documentation class";
      check (info.html = "`code` stuff") "Unexpected completion documentation"
  | _ -> failwith "Missing documentation for the selected completion");
  check (keydown view "Enter")
    "Could not accept completion through the view keymap";
  check
    (Fixture.contents view = "..one!\nokay")
    "The displayed label replaced the item's insertion text"

let snippet_completions () =
  let fixture = setup () in
  let view = editor fixture ~doc:"..f" ~cursor:3 in
  start fixture view ~line:0 ~character:3;
  check (labels view = [ "fn" ]) "Missing snippet completion";
  accept view "..fn($arg)"

let additional_text_edits () =
  let fixture = setup () in
  let view = editor fixture ~doc:"..b" ~cursor:3 in
  start fixture view ~line:0 ~character:3;
  check (labels view = [ "Bar" ]) "Missing auto-import completion";
  accept view "use Bar;\n..Bar"

let mapped_additional_text_edits () =
  let fixture = setup () in
  let view = editor fixture ~doc:"L0\nL1\nL2\n..z" ~cursor:12 in
  start fixture view ~line:3 ~character:3;
  check (labels view = [ "Zap" ]) "Missing completion with a second edit";
  Fixture.edit view ~from:0 ~to_:0 "HEADER\n";
  accept view "HEADER\nL0\nL1\nMID\nL2\n..Zap"

let cases =
  [
    ("can get completions from the server", server_completions);
    ( "expands snippet completions and unescapes LSP escapes",
      snippet_completions );
    ("applies additionalTextEdits (e.g. an auto-import)", additional_text_edits);
    ( "maps additionalTextEdit positions through changes that arrive while the \
       completion is active",
      mapped_additional_text_edits );
  ]
