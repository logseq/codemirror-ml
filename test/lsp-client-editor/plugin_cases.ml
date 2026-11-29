open Codemirror_ml_lsp_client
open Fixture
module Lint = Codemirror_ml_lint.Lint

let uri = "file:///test.ts"

let with_messages run =
  let messages = ref [] in
  let host =
    {
      Plugin.inert_host with
      show_message =
        (fun view message -> messages := (view, message) :: !messages);
    }
  in
  let fixture = create ~host () in
  let view = editor fixture () in
  let plugin = Option.get (Plugin.get view) in
  run fixture plugin;
  match !messages with
  | [ (actual, message) ] when actual == view && message.top -> message
  | _ -> failwith "Expected one message in the attached editor"

let display_messages () =
  let message =
    with_messages (fun fixture _ ->
        notify fixture ~method_:"window/showMessage"
          (Object [ ("type", Int 2); ("message", String "WARNING") ]);
        notify fixture ~method_:"window/showMessage"
          (Object [ ("type", Int 4); ("message", String "LOG") ]))
  in
  check (message.label = "WARNING") "Warning label";
  check
    (Plugin.message_class message = "cm-lsp-message cm-lsp-message-warning")
    "Warning wrapper class"

let display_errors () =
  let message =
    with_messages (fun _ plugin ->
        Plugin.report_error plugin "E"
          (Server_error { code = -32603; message = "Oh no"; data = None }))
  in
  check (message.label = "E: Oh no") "Error label";
  check
    (Plugin.message_class message = "cm-lsp-message cm-lsp-message-error")
    "Error wrapper class"

let render_doc_strings () =
  let render_markdown ~highlight:_ = function
    | "# xx" -> "<h1>xx</h1>\n"
    | _ -> failwith "Unexpected fake Markdown input"
  in
  let sanitize_html = String.map (function 'x' -> 'y' | c -> c) in
  let host =
    {
      Plugin.inert_host with
      render_markdown = Some render_markdown;
      sanitize_html;
    }
  in
  let view = editor (create ~host ()) () in
  let plugin = Option.get (Plugin.get view) in
  check
    (Plugin.doc_to_html plugin (Markup (Markdown, "# xx")) = "<h1>yy</h1>\n")
    "Sanitizer runs after Markdown renderer"

let highlight_doc_strings () =
  let module Language = Codemirror_ml_language in
  let module Stream = Codemirror_ml_streamparser in
  let module Highlight = Codemirror_ml_lezer_highlight.Highlight in
  let language =
    Stream.Stream_parser.create ~name:"javascript"
      ~start_state:(fun _ -> ())
      ~copy_state:Fun.id
      (fun stream () ->
        Stream.String_stream.skip_to_end stream;
        Some "keyword")
    |> Language.Stream_parser.define
  in
  let render_markdown ~highlight = function
    | "```javascript\nreturn\n```" ->
        let code = Option.get (highlight ~language:"javascript" "return") in
        "<pre><code class=\"language-javascript\">" ^ code ^ "\n</code></pre>\n"
    | _ -> failwith "Unexpected fake Markdown input"
  in
  let host =
    {
      Plugin.inert_host with
      render_markdown = Some render_markdown;
      highlight_style = (fun _ -> Highlight.class_highlighter);
    }
  in
  let view =
    editor (create ~host ())
      ~extensions:(Language.Language.extension language)
      ()
  in
  let plugin = Option.get (Plugin.get view) in
  let html =
    Plugin.doc_to_html plugin (Markup (Markdown, "```javascript\nreturn\n```"))
  in
  check
    (html
   = "<pre><code class=\"language-javascript\"><span \
      class=\"tok-keyword\">return</span>\n\
      </code></pre>\n")
    "Fenced code flows through the configured editor language and Lezer \
     highlighter"

let has_notification method_ =
  List.exists (function
    | Json_rpc.Notification n -> n.method_ = method_
    | _ -> false)

let lifecycle () =
  let mounted = ref None in
  let host =
    {
      Plugin.inert_host with
      mount_theme = (fun _ style -> mounted := Some style);
    }
  in
  let fixture = create ~host () in
  let view = editor fixture ~doc:("a😀\n" ^ String.make 1024 'x') () in
  let plugin = Option.get (Plugin.get view) in
  check (!mounted = Some (Lazy.force Theme.style)) "LSP style passed to host";
  check (has_notification "textDocument/didOpen" (take_sent fixture)) "didOpen";
  let to_pos = Plugin.to_position plugin 3
  and from_pos = Plugin.from_position plugin { line = 1; character = 0 } in
  check
    (to_pos = Some { line = 0; character = 3 } && from_pos = Some 4)
    "Positions count UTF-16, including supplementary code points";
  let workspace = Client.workspace (client fixture) in
  let synced = (Option.get (Workspace.get_file workspace uri)).doc in
  edit view ~from:3 ~to_:3 "z";
  check
    ((Option.get (Workspace.get_file workspace uri)).doc == synced)
    "Workspace retains the synchronized persistent snapshot";
  check (take_sent fixture = []) "Editor changed locally before sync";
  Client.sync (client fixture);
  (match take_sent fixture with
  | [
   Notification
     { method_ = "textDocument/didChange"; params = Some (Object fields) };
  ] ->
      check
        (List.assoc "contentChanges" fields
        = Array
            [
              Object
                [
                  ( "range",
                    Object
                      [
                        ( "start",
                          Protocol.encode_position { line = 0; character = 3 }
                        );
                        ( "end",
                          Protocol.encode_position { line = 0; character = 3 }
                        );
                      ] );
                  ("text", String "z");
                ];
            ])
        "Incremental wire edit is one character at the old UTF-16 position"
  | _ -> failwith "Expected one didChange");
  check (View.Editor_view.destroy view = Ok ()) "Destroy editor";
  check
    ((not (Plugin.alive plugin))
    && Plugin.open_view (connection fixture) ~uri = None)
    "Plugin teardown";
  check
    (has_notification "textDocument/didClose" (take_sent fixture))
    "didClose"

let diagnostics () =
  let fixture = create ~support:true () in
  let field key = function
    | Json_rpc.Object fields -> List.assoc key fields
    | _ -> failwith ("Missing object for " ^ key)
  in
  let version_support =
    Option.get (initialization fixture)
    |> field "capabilities" |> field "textDocument"
    |> field "publishDiagnostics" |> field "versionSupport"
  in
  check (version_support = Bool true) "Configured support advertises versioning";
  let view = editor fixture ~doc:"abc" () in
  ignore (take_sent fixture);
  let position character = Protocol.encode_position { line = 0; character } in
  let item =
    Json_rpc.Object
      [
        ("range", Object [ ("start", position 1); ("end", position 2) ]);
        ("message", String "warning");
        ("severity", Int 2);
      ]
  in
  let publish version items =
    notify fixture ~method_:"textDocument/publishDiagnostics"
      (Object
         [
           ("uri", String uri);
           ("version", Int version);
           ("diagnostics", Array items);
         ])
  in
  let current () = Diagnostics.get (View.Editor_view.state view) in
  edit view ~from:0 ~to_:0 "y";
  publish 0 [ item ];
  (match Lint.find (current ()) with
  | Some
      {
        current = { from = 2; to_ = 3 };
        diagnostic = { severity = Warning; _ };
      } ->
      ()
  | _ -> failwith "Diagnostics must map from the synchronized document");
  advance fixture 499;
  check (take_sent fixture = []) "Sync has not fired at 499 ms";
  advance fixture 1;
  check
    (has_notification "textDocument/didChange" (take_sent fixture))
    "Idle diagnostics sync";
  publish 0 [];
  check (Lint.diagnostic_count (current ()) = 1) "Stale version ignored";
  publish 1 [];
  check
    (Lint.diagnostic_count (current ()) = 0)
    "Fresh version replaces diagnostics";
  check (View.Editor_view.destroy view = Ok ()) "Destroy editor"

let cases =
  [
    ("can display messages in the editor", display_messages);
    ("can render doc strings", render_doc_strings);
    ("can render doc strings with highlighting", highlight_doc_strings);
    ("can display errors", display_errors);
    ("synchronizes real editor transactions and closes on destroy", lifecycle);
    ("maps diagnostics and ignores stale versions", diagnostics);
  ]
