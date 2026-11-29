(* The rename and formatting cases follow @codemirror/lsp-client
   test/webtest-client.ts at dbb03b05afd3f7f356dc88c3dc5fbfe81a9a3eed.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Codemirror_ml_lsp_client
open Fixture
module State = Codemirror_ml_state
module View = Codemirror_ml_view

let uri = "file:///home/holly/src/test.js"
let second_uri = "file:///2"

let capabilities names =
  Json_rpc.Object
    (("textDocumentSync", Int 2)
    :: List.map (fun name -> (name, Json_rpc.Bool true)) names)

let position character = Protocol.encode_position { line = 0; character }

let range from to_ =
  Json_rpc.Object [ ("start", position from); ("end", position to_) ]

let text_edit from to_ value =
  Json_rpc.Object [ ("range", range from to_); ("newText", String value) ]

let location uri from to_ =
  Json_rpc.Object [ ("uri", String uri); ("range", range from to_) ]

let select view pos =
  let spec =
    State.Transaction.spec ~selection:(State.Editor_selection.single pos) ()
  in
  check
    (View.Editor_view.dispatch_specs view [ spec ] = Ok ())
    "Could not set cursor"

let cursor view =
  State.Editor_state.selection (View.Editor_view.state view)
  |> State.Editor_selection.main |> State.Selection_range.head

let destroy view =
  check (View.Editor_view.destroy view = Ok ()) "Could not destroy editor"

let rename_case ~during_request () =
  let submit = ref (fun _ -> failwith "No rename prompt") in
  let entered = ref None and closed = ref false in
  let host : Rename.host =
   fun _ prompt ~finish ->
    entered := Some prompt.value;
    submit := finish;
    {
      reset = (fun value -> entered := Some value);
      close = (fun () -> closed := true);
    }
  in
  let t = create ~capabilities:(capabilities [ "renameProvider" ]) () in
  let editor =
    editor t ~uri ~doc:"let foo = 1; console.log(foo)"
      ~extensions:(Rename.extension host) ()
  in
  let other =
    if during_request then None
    else Some (Fixture.editor t ~uri:second_uri ~doc:"foo?" ())
  in
  select editor 4;
  check (Rename.rename_symbol editor) "Rename command was not handled";
  check (!entered = Some "foo")
    "Rename prompt did not contain the selected word";
  !submit (Some "bar");
  check !closed "Rename prompt did not close after submission";
  let request = take_request t ~method_:"textDocument/rename" in
  check
    (request.params
    = Some
        (Object
           [
             ("textDocument", Protocol.text_document uri);
             ("position", position 4);
             ("newName", String "bar");
           ]))
    "Rename did not send the word's position and submitted name";
  let changes =
    [ (uri, Json_rpc.Array [ text_edit 4 7 "bar"; text_edit 25 28 "bar" ]) ]
  in
  let changes =
    if during_request then (
      edit editor ~from:0 ~to_:0 "  ";
      changes)
    else changes @ [ (second_uri, Json_rpc.Array [ text_edit 0 3 "bar" ]) ]
  in
  reply t request (Object [ ("changes", Object changes) ]);
  let expected =
    (if during_request then "  " else "") ^ "let bar = 1; console.log(bar)"
  in
  check (contents editor = expected) "Rename did not update the first editor";
  Option.iter
    (fun other ->
      check (contents other = "bar?") "Rename did not update the other editor";
      destroy other)
    other;
  destroy editor

let format_request () =
  let t =
    create ~capabilities:(capabilities [ "documentFormattingProvider" ]) ()
  in
  let editor = editor t ~uri ~doc:"hawthorn" () in
  check (Formatting.format_document editor) "Formatting command was not handled";
  let request = take_request t ~method_:"textDocument/formatting" in
  check
    (request.params
    = Some
        (Object
           [
             ("textDocument", Protocol.text_document uri);
             ( "options",
               Object [ ("tabSize", Int 2); ("insertSpaces", Bool true) ] );
           ]))
    "Formatting request options do not match the editor indentation";
  reply t request (Array [ text_edit 8 8 "\n// formatted!" ]);
  check
    (contents editor = "hawthorn\n// formatted!")
    "Formatting edit was not dispatched";
  destroy editor

let formatting_through_edits () =
  let t =
    create ~capabilities:(capabilities [ "documentFormattingProvider" ]) ()
  in
  let editor = editor t ~uri ~doc:"prefix xyz" () in
  let request () =
    check
      (Formatting.format_document editor)
      "Formatting command was not handled";
    take_request t ~method_:"textDocument/formatting"
  in
  let first = request () in
  edit editor ~from:0 ~to_:0 "!";
  reply t first (Array [ text_edit 7 10 "ok" ]);
  check
    (contents editor = "!prefix ok")
    "Formatting did not map the untouched range exactly once";
  let second = request () in
  edit editor ~from:9 ~to_:9 ".";
  reply t second (Array [ text_edit 1 3 "pre"; text_edit 8 10 "ok" ]);
  check
    (contents editor = "!prefix o.k")
    "Formatting applied part of a touched response";
  destroy editor

let definition_during_display () =
  let display = ref (fun _ -> failwith "No pending definition target") in
  let host =
    {
      Plugin.inert_host with
      display_file =
        Some
          (fun ~uri finish ->
            check (uri = second_uri) "Definition requested the wrong target";
            display := finish);
    }
  in
  let t =
    create ~host ~capabilities:(capabilities [ "definitionProvider" ]) ()
  in
  let source =
    editor t ~uri ~doc:"foo"
      ~extensions:
        (Plugin.keymap
           ~prevent_default:(fun _ -> true)
           Definition.jump_to_definition_keymap)
      ()
  in
  let target = editor t ~uri:second_uri ~doc:"let foo = 1" () in
  let key =
    View.Keymap.
      {
        key = key_of_name "F12";
        modifiers = no_modifiers;
        base_key = None;
        shifted_key = None;
        is_modifier = false;
      }
  in
  let event =
    View.View_event.create View.Keymap.keydown (View.Keymap.Other, key)
  in
  check
    (View.Editor_view.handle_event source event)
    "F12 did not handle the definition command";
  let request = take_request t ~method_:"textDocument/definition" in
  reply t request (Array [ location second_uri 4 7; location uri 0 3 ]);
  check
    (cursor target = 0)
    "Definition selected a target before the host displayed it";
  edit target ~from:0 ~to_:0 "  ";
  !display (Some target);
  check
    (cursor target = 6)
    "Definition did not retain mapping through host display";
  destroy target;
  destroy source

let references_panel () =
  let panel = ref None and selected = ref (-1) and closed = ref false in
  let host : References.host =
   fun _ description actions ->
    panel := Some (description, actions);
    {
      set_selection = (fun index -> selected := index);
      focus = (fun () -> ());
      close = (fun () -> closed := true);
    }
  in
  let t = create ~capabilities:(capabilities [ "referencesProvider" ]) () in
  let source_uri = "file:///workspace/main.js"
  and target_uri = "file:///workspace/other.js" in
  let source =
    editor t ~uri:source_uri ~doc:"foo()"
      ~extensions:(References.extension host)
      ()
  in
  let target = editor t ~uri:target_uri ~doc:"let foo = 1" () in
  let request () =
    check
      (References.find_references source)
      "References command was not handled";
    take_request t ~method_:"textDocument/references"
  in
  let result =
    Json_rpc.Array [ location source_uri 0 3; location target_uri 4 7 ]
  in
  reply t (request ()) result;
  let description, actions =
    match !panel with
    | Some panel -> panel
    | None -> failwith "References panel did not open"
  in
  check
    (List.map
       (fun (entry : References.entry) -> (entry.file_name, entry.matched))
       description.entries
    = [ ("main.js", "foo"); ("other.js", "foo") ])
    "References panel did not show the relative paths and matching text";
  check (!selected = 0) "References panel did not select its first option";
  check
    (actions.key References.Arrow_down && !selected = 1)
    "ArrowDown did not select the next reference";
  edit target ~from:0 ~to_:0 "  ";
  Client.sync (client t);
  edit target ~from:0 ~to_:0 "_";
  check
    (actions.key References.Space && cursor target = 7)
    "Reference did not map synced and unsynced edits";
  check
    (actions.key References.Escape && !closed)
    "Escape did not dispose the panel";
  check
    (not (actions.key References.Enter))
    "Disposed panel still accepted input";
  let pending = request () in
  panel := None;
  destroy source;
  reply t pending result;
  check (!panel = None)
    "An outstanding request opened a panel after editor destruction";
  destroy target

let cases =
  [
    ("renameSymbol can run a rename", rename_case ~during_request:false);
    ( "renameSymbol can handle changes during the request",
      rename_case ~during_request:true );
    ("formatDocument can make format requests", format_request);
    ( "formatDocument maps untouched ranges once and rejects touched responses",
      formatting_through_edits );
    ( "definition retains its mapping while the workspace displays the target",
      definition_during_display );
    ( "references maps navigation and disposes the panel and pending results",
      references_panel );
  ]
