(* Ported from @codemirror/lsp-client src/definition.ts (6.3.1).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view.Editor_view

let request method_ =
  Protocol.request method_
    ~encode:(fun (uri, position) ->
      Some
        (Json_rpc.Object
           [
             ("textDocument", Protocol.text_document uri);
             ("position", Protocol.encode_position position);
           ]))
    ~decode:(function
      | Null | Array [] -> Ok None
      | Array (first :: _) | first ->
          Result.map Option.some (Protocol.decode_location first))

let jump_to_origin method_ capability view =
  match Plugin.get view with
  | Some plugin when Plugin.has_capability plugin capability <> Some false -> (
      let client = Plugin.client plugin in
      let uri = Plugin.uri plugin in
      Client.sync client;
      let head =
        State.Editor_state.selection (View.state view)
        |> State.Editor_selection.main |> State.Selection_range.head
      in
      match Plugin.to_position plugin head with
      | None -> false
      | Some position ->
          let mapping = Client.workspace_mapping client in
          let release () = Client.destroy_mapping mapping in
          let unsubscribe = Plugin.on_destroy plugin release in
          let finish () =
            unsubscribe ();
            release ()
          in
          let select (location : Protocol.location) target =
            Fun.protect ~finally:finish (fun () ->
                match target with
                | Some target
                  when Plugin.alive plugin && not (View.destroyed target) ->
                    let doc = State.Editor_state.doc (View.state target) in
                    let pos = location.range.start in
                    let offset =
                      match
                        Client.mapping_document mapping ~uri:location.uri
                      with
                      | None -> Plugin.from_position ~doc plugin pos
                      | Some start_doc -> (
                          match
                            Plugin.from_position ~doc:start_doc plugin pos
                          with
                          | Some off
                            when off >= 0 && off <= State.Text.length start_doc
                            ->
                              Client.map_pos mapping ~uri:location.uri off
                          | _ -> None)
                    in
                    Option.iter
                      (fun pos ->
                        if pos >= 0 && pos <= State.Text.length doc then
                          let spec =
                            State.Transaction.spec
                              ~selection:(State.Editor_selection.single pos)
                              ~scroll_into_view:true
                              ~user_event:"select.definition" ()
                          in
                          ignore (View.dispatch_specs target [ spec ]))
                      offset
                | _ -> ())
          in
          ignore
            (Client.request client (request method_) (uri, position) (function
              | Ok (Some location) when Plugin.alive plugin -> (
                  if location.uri = uri then select location (Some view)
                  else
                    match
                      Plugin.display_file plugin ~uri:location.uri
                        (select location)
                    with
                    | () -> ()
                    | exception exn ->
                        finish ();
                        raise exn)
              | Ok _ -> finish ()
              | Error error ->
                  finish ();
                  Plugin.report_error plugin "Find definition failed" error));
          true)
  | _ -> false

let jump_to_definition =
  jump_to_origin "textDocument/definition" "definitionProvider"

let jump_to_declaration =
  jump_to_origin "textDocument/declaration" "declarationProvider"

let jump_to_type_definition =
  jump_to_origin "textDocument/typeDefinition" "typeDefinitionProvider"

let jump_to_implementation =
  jump_to_origin "textDocument/implementation" "implementationProvider"

let jump_to_definition_keymap = [ ("F12", jump_to_definition) ]
