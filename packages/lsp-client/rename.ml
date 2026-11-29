(* Ported from @codemirror/lsp-client src/rename.ts (6.3.1).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view.Editor_view

type prompt = {
  label : string;
  name : string;
  value : string;
  focus : bool;
  submit_label : string;
  class_name : string;
}

type prompt_handle = { reset : string -> unit; close : unit -> unit }

type host =
  Plugin.editor -> prompt -> finish:(string option -> unit) -> prompt_handle

let request =
  let rec collect decode acc = function
    | [] -> Ok (List.rev acc)
    | json :: rest -> (
        match decode json with
        | Error _ as error -> error
        | Ok value -> collect decode (value :: acc) rest)
  in
  let decode_file = function
    | uri, Json_rpc.Array edits ->
        Result.map
          (fun edits -> (uri, edits))
          (collect Protocol.decode_text_edit [] edits)
    | _ -> Error "Expected a list of rename edits for a URI"
  in
  Protocol.request "textDocument/rename"
    ~encode:(fun (uri, position, new_name) ->
      Some
        (Json_rpc.Object
           [
             ("textDocument", Protocol.text_document uri);
             ("position", Protocol.encode_position position);
             ("newName", Json_rpc.String new_name);
           ]))
    ~decode:(function
      | Null -> Ok []
      | Object fields -> (
          match List.assoc_opt "changes" fields with
          | None | Some Null -> Ok []
          | Some (Object files) -> collect decode_file [] files
          | _ -> Error "Expected workspace edits grouped by URI")
      | _ -> Error "Expected a workspace edit")

let word_at_cursor view =
  let state = View.state view in
  let head =
    State.Editor_state.selection state
    |> State.Editor_selection.main |> State.Selection_range.head
  in
  State.Editor_state.word_at state head

let apply_rename plugin mapping files =
  let workspace = Client.workspace (Plugin.client plugin) in
  let apply_file (uri, edits) =
    match
      ( edits,
        Workspace.get_file workspace uri,
        Client.mapping_document mapping ~uri )
    with
    | (_ :: _ as edits), Some _, Some doc when Plugin.alive plugin ->
        let length = State.Text.length doc in
        let map pos =
          match Plugin.from_position ~doc plugin pos with
          | Some off when off >= 0 && off <= length ->
              Client.map_pos mapping ~uri off
          | _ -> None
        in
        let rec changes acc = function
          | [] ->
              let spec =
                State.Transaction.spec
                  ~changes:(State.Change_set.Specs (List.rev acc))
                  ~user_event:"rename" ()
              in
              Plugin.update_file plugin ~uri spec
          | (edit : Protocol.text_edit) :: rest -> (
              match
                ( map edit.range.start,
                  map edit.range.end_,
                  Text.decode edit.new_text )
              with
              | Some from, Some to_, Ok insert when from <= to_ ->
                  let change =
                    State.Change_set.Edit
                      { from; to_ = Some to_; insert = Some (String insert) }
                  in
                  changes (change :: acc) rest
              | _ -> ())
        in
        changes [] edits
    | _ -> ()
  in
  List.iter apply_file files

let do_rename plugin new_name =
  match word_at_cursor (Plugin.view plugin) with
  | None -> ()
  | Some word ->
      let client = Plugin.client plugin in
      Client.sync client;
      Option.iter
        (fun position ->
          let mapping = Client.workspace_mapping client in
          let release () = Client.destroy_mapping mapping in
          let unsubscribe = Plugin.on_destroy plugin release in
          ignore
            (Client.request client request
               (Plugin.uri plugin, position, new_name)
               (fun result ->
                 unsubscribe ();
                 Fun.protect ~finally:release (fun () ->
                     if Plugin.alive plugin then
                       match result with
                       | Ok files -> apply_rename plugin mapping files
                       | Error error ->
                           Plugin.report_error plugin "Rename request failed"
                             error))))
        (Plugin.to_position plugin (State.Selection_range.from word))

type interaction = {
  mutable handle : prompt_handle option;
  mutable unsubscribe : unit -> unit;
}

type prompts = { host : host; mutable current : interaction option }

let close_prompt prompts =
  match prompts.current with
  | None -> ()
  | Some interaction ->
      prompts.current <- None;
      interaction.unsubscribe ();
      Option.iter (fun handle -> handle.close ()) interaction.handle

let prompt_plugin =
  let spec =
    { Codemirror_ml_view.View_plugin.default_spec with destroy = close_prompt }
  in
  View.Plugin.define ~spec (fun _ host -> { host; current = None })

let extension host = View.Plugin.of_ prompt_plugin host

let is_current prompts interaction =
  match prompts.current with
  | Some current -> current == interaction
  | None -> false

let rename_symbol view =
  match
    (Plugin.get view, View.plugin view prompt_plugin, word_at_cursor view)
  with
  | Some plugin, Some prompts, Some word
    when Plugin.has_capability plugin "renameProvider" <> Some false ->
      let state = View.state view in
      let value =
        State.Editor_state.slice_doc state
          ~from:(State.Selection_range.from word)
          ~to_:(State.Selection_range.to_ word)
          ()
        |> Text.encode
      in
      (match prompts.current with
      | Some interaction ->
          Option.iter (fun handle -> handle.reset value) interaction.handle
      | None -> (
          let prompt =
            {
              label = State.Editor_state.phrase state "New name";
              name = "name";
              value;
              focus = true;
              submit_label = State.Editor_state.phrase state "rename";
              class_name = "cm-lsp-rename-panel";
            }
          in
          let interaction = { handle = None; unsubscribe = (fun () -> ()) } in
          prompts.current <- Some interaction;
          interaction.unsubscribe <-
            Plugin.on_destroy plugin (fun () -> close_prompt prompts);
          let finish name =
            if is_current prompts interaction then (
              close_prompt prompts;
              if Plugin.alive plugin then Option.iter (do_rename plugin) name)
          in
          match prompts.host view prompt ~finish with
          | handle ->
              if is_current prompts interaction then
                interaction.handle <- Some handle
              else handle.close ()
          | exception exn ->
              if is_current prompts interaction then close_prompt prompts;
              raise exn));
      true
  | _ -> false

let rename_keymap = [ ("F2", rename_symbol) ]
