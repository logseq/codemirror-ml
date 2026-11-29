(* Port of @codemirror/lsp-client 6.3.1, test/webtest-client.ts.
   Copyright (C) 2025 by Marijn Haverbeke and others. MIT license. *)

open Codemirror_ml_lsp_client
open Json_rpc
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Language = Codemirror_ml_language
module Lezer = Codemirror_ml_lezer_highlight.Highlight
module Stream = Codemirror_ml_streamparser

let javascript_strings =
  let single_quote = State.Utf16.of_utf8 "'" in
  Stream.Stream_parser.create ~name:"javascript"
    ~start_state:(fun _ -> ())
    ~copy_state:Fun.id
    (fun stream () ->
      if Stream.String_stream.match_string stream single_quote then (
        ignore (Stream.String_stream.skip_to stream single_quote);
        ignore (Stream.String_stream.match_string stream single_quote);
        Some "string")
      else (
        ignore (Stream.String_stream.next stream);
        None))
  |> Language.Stream_parser.define

let hover_info () =
  let tooltip : Plugin.tooltip option ref = ref None in
  let host =
    {
      Plugin.inert_host with
      show_tooltip = (fun _ shown -> tooltip := Some shown);
      highlight_style = (fun _ -> Lezer.class_highlighter);
    }
  in
  let fixture =
    Fixture.create
      ~capabilities:(Object [ ("hoverProvider", Bool true) ])
      ~host ()
  in
  let view =
    Fixture.editor fixture ~doc:"speedwell"
      ~extensions:
        (State.Extension.group
           [
             Hover.hover_tooltips ~hover_time_ms:10 ();
             Language.Language.extension javascript_strings;
           ])
      ()
  in
  ignore
    (View.Editor_view.handle_event view
       (View.View_event.create Hover.pointer_event (Hover.Document 1)));
  Fixture.advance fixture 15;
  let request = Fixture.take_request fixture ~method_:"textDocument/hover" in
  let params = Option.get request.params in
  let position = Protocol.encode_position { line = 0; character = 1 } in
  Fixture.check
    (match params with
    | Object fields -> List.assoc_opt "position" fields = Some position
    | _ -> false)
    "hover uses the supplied UTF-16 hit";
  Fixture.reply fixture request
    (Object
       [
         ("range", Object [ ("start", position); ("end", position) ]);
         ( "contents",
           Object
             [ ("language", String "javascript"); ("value", String "'hover'") ]
         );
       ]);
  (match !tooltip with
  | Some { kind = Hover; from = 1; to_ = Some 1; above = true; html; _ } ->
      Fixture.check
        (html = "<span class=\"tok-string\">'hover'</span>")
        "hover highlights the marked string with the editor's highlighter"
  | _ -> failwith "expected a hover tooltip anchored at UTF-16 offset 1");
  ignore (View.Editor_view.destroy view)

let signature_info () =
  let tooltip : Plugin.tooltip option ref = ref None in
  let host =
    {
      Plugin.inert_host with
      show_tooltip = (fun _ shown -> tooltip := Some shown);
    }
  in
  let fixture =
    Fixture.create
      ~capabilities:(Object [ ("signatureHelpProvider", Object []) ])
      ~host ()
  in
  let view = Fixture.editor fixture ~doc:"bugloss" () in
  Fixture.check
    (Signature.show_signature_help view)
    "signature command installs its extension on demand";
  let request =
    Fixture.take_request fixture ~method_:"textDocument/signatureHelp"
  in
  let parameter from to_ = Object [ ("label", Array [ Int from; Int to_ ]) ] in
  let signature label =
    Object
      [
        ("label", String label);
        ("activeParameter", Int 1);
        ("parameters", Array [ parameter 1 2; parameter 4 5 ]);
      ]
  in
  Fixture.reply fixture request
    (Object
       [
         ( "signatures",
           Array [ signature "(a, b) => c"; signature "(x, y) => c" ] );
         ("activeSignature", Int 0);
       ]);
  let check tooltip_label label start finish =
    match !tooltip with
    | Some { kind = Signature; from = 0; to_ = None; above = true; html; _ } ->
        let expected =
          Printf.sprintf
            "<div class=\"cm-lsp-signature-num\">%s</div><div \
             class=\"cm-lsp-signature\">%s<span \
             class=\"cm-lsp-active-parameter\">%s</span>%s</div>"
            tooltip_label start label finish
        in
        Fixture.check (html = expected) ("expected active parameter " ^ label)
    | _ -> failwith "expected a signature tooltip anchored to the cursor"
  in
  check "1/2" "b" "(a, " ") => c";
  Fixture.check (Signature.next_signature view) "next signature is handled";
  check "2/2" "y" "(x, " ") => c";
  ignore (View.Editor_view.destroy view)

let cases =
  [
    ("343 can retrieve hover info", hover_info);
    ("363 can display a signature", signature_info);
  ]
