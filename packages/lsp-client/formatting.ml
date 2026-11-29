(* Ported from @codemirror/lsp-client src/formatting.ts (6.3.1).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view.Editor_view
module Indent = Codemirror_ml_language.Indent

let request =
  Protocol.request "textDocument/formatting"
    ~encode:(fun (uri, tab_size, insert_spaces) ->
      Some
        (Json_rpc.Object
           [
             ("textDocument", Protocol.text_document uri);
             ( "options",
               Json_rpc.Object
                 [
                   ("tabSize", Json_rpc.Int tab_size);
                   ("insertSpaces", Json_rpc.Bool insert_spaces);
                 ] );
           ]))
    ~decode:(function
      | Null -> Ok None
      | Array edits ->
          let rec decode acc = function
            | [] -> Ok (Some (List.rev acc))
            | json :: rest -> (
                match Protocol.decode_text_edit json with
                | Error _ as error -> error
                | Ok edit -> decode (edit :: acc) rest)
          in
          decode [] edits
      | _ -> Error "Expected a list of formatting edits")

let changes plugin mapping (edits : Protocol.text_edit list) =
  let uri = Plugin.uri plugin in
  let changed = Client.mapping_changes mapping ~uri in
  Option.bind (Client.mapping_document mapping ~uri) (fun doc ->
      let length = State.Text.length doc in
      (* Upstream maps the offsets before checking touches and then maps them
         again. Both touches_range and map_pos consume snapshot coordinates.
         Check the original edit ranges and map each endpoint exactly once. *)
      let map (edit : Protocol.text_edit) =
        match
          ( Plugin.from_position ~doc plugin edit.range.start,
            Plugin.from_position ~doc plugin edit.range.end_,
            Text.decode edit.new_text )
        with
        | Some from, Some to_, Ok insert
          when 0 <= from && from <= to_ && to_ <= length -> (
            let make from to_ =
              Some
                (State.Change_set.Edit
                   { from; to_ = Some to_; insert = Some (String insert) })
            in
            match changed with
            | None -> make from to_
            | Some changed -> (
                match State.Change_set.touches_range changed ~from ~to_ () with
                | Untouched ->
                    make
                      (State.Change_set.map_pos changed ~assoc:1 from)
                      (State.Change_set.map_pos changed ~assoc:(-1) to_)
                | Touched | Covered -> None))
        | _ -> None
      in
      let rec collect acc = function
        | [] -> Some (State.Change_set.Specs (List.rev acc))
        | edit :: rest -> (
            match map edit with
            | None -> None
            | Some change -> collect (change :: acc) rest)
      in
      collect [] edits)

let format_document view =
  match Plugin.get view with
  | None -> false
  | Some plugin ->
      let client = Plugin.client plugin in
      Client.sync client;
      let mapping = Client.workspace_mapping client in
      let release () = Client.destroy_mapping mapping in
      let unsubscribe = Plugin.on_destroy plugin release in
      let state = View.state view in
      let tab_size = Indent.get_state_indent_unit state in
      let unit = State.Editor_state.facet state Indent.indent_unit in
      let indentation = Indent.indent_string ~tab_size:1 unit ~columns:1 in
      let insert_spaces = State.Utf16.get indentation 0 <> 0x09 in
      ignore
        (Client.request client request
           (Plugin.uri plugin, tab_size, insert_spaces)
           (fun result ->
             unsubscribe ();
             Fun.protect ~finally:release (fun () ->
                 if Plugin.alive plugin then
                   match result with
                   | Ok (Some edits) ->
                       Option.iter
                         (fun changes ->
                           let spec =
                             State.Transaction.spec ~changes
                               ~user_event:"format" ()
                           in
                           ignore (View.dispatch_specs view [ spec ]))
                         (changes plugin mapping edits)
                   | Ok None -> ()
                   | Error error ->
                       Plugin.report_error plugin "Formatting request failed"
                         error)));
      true

let format_keymap = [ ("Shift-Alt-f", format_document) ]
