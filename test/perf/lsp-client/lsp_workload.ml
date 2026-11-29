open Codemirror_ml_lsp_client
open Json_rpc

type doc = { prefix : string; tail : string }
type edit = { document_length : int; inserted : doc }

let length doc = String.length doc.prefix + String.length doc.tail
let fragment tail = { prefix = ""; tail }

let positions : doc Pos.document =
  {
    lines = (fun _ -> 1);
    line_at =
      (fun doc pos ->
        if pos >= 0 && pos <= length doc then Some (0, 0) else None);
    line = (fun doc line -> if line = 0 then Some (0, length doc) else None);
  }

let change_ops : (doc, edit) Workspace.change_ops =
  {
    empty = (fun _ -> false);
    lengths = (fun edit -> (edit.document_length, edit.document_length));
    compose = (fun _ second -> second);
    iter_changes =
      (fun edit visit ->
        visit ~from:(edit.document_length - 1) ~to_:edit.document_length
          ~inserted:edit.inserted);
    map_pos = (fun _ pos ~assoc:_ _ -> Some pos);
  }

let read_field key = function
  | Object fields -> List.assoc key fields
  | _ -> failwith "Expected object"

let sizes = [ (4096, 1); (1_048_576, 1); (1_048_576, 1024) ]
let iterations = 20_000
let scheduler : Client.scheduler = { after = (fun ~ms:_ _ -> fun () -> ()) }

let connect client =
  let payload_bytes = ref 0 in
  let receive = ref (fun _ -> ()) in
  let transport : Client.transport =
    {
      subscribe =
        (fun callback ->
          receive := callback;
          fun () -> receive := fun _ -> ());
      send =
        (fun json ->
          (match read_field "method" json with
          | String "initialize" ->
              let reply =
                Response
                  {
                    id = Some (Number 1);
                    result =
                      Ok
                        (Object
                           [
                             ( "capabilities",
                               Object [ ("textDocumentSync", Int 2) ] );
                           ]);
                  }
              in
              !receive (encode reply)
          | String "textDocument/didChange" -> (
              match read_field "contentChanges" (read_field "params" json) with
              | Array [ change ] -> (
                  match
                    (read_field "range" change, read_field "text" change)
                  with
                  | Object _, String text when String.length text = 1 ->
                      incr payload_bytes
                  | _ -> failwith "Expected a one-byte incremental edit")
              | _ -> failwith "Expected one content change")
          | _ -> ());
          Ok ());
    }
  in
  Client.connect client transport ~on_initialized:(function
    | Ok () -> ()
    | Error _ -> failwith "Initialize");
  payload_bytes

let setup ~size ~files =
  let uri = "file:///bench" in
  let made_full_text = ref 0 in
  let docs : doc Workspace.document_ops =
    {
      positions;
      length;
      text =
        (fun doc ->
          if doc.prefix <> "" then incr made_full_text;
          doc.prefix ^ doc.tail);
    }
  in
  let workspace = Workspace.create docs change_ops in
  let client = Client.create ~scheduler workspace in
  let payload_bytes = connect client in
  let prefix = String.make (size - 1) 'x' in
  let before = { prefix; tail = "a" } and after = { prefix; tail = "b" } in
  let open_file uri doc =
    match Client.open_file client ~uri ~language_id:"text" doc with
    | Ok () -> ()
    | Error _ -> failwith "Open file"
  in
  open_file uri before;
  let other_doc = fragment "x" in
  for n = 1 to files - 1 do
    open_file ("file:///other/" ^ string_of_int n) other_doc
  done;
  let edit_a = { document_length = size; inserted = fragment "a" }
  and edit_b = { document_length = size; inserted = fragment "b" } in
  fun iterations ->
    made_full_text := 0;
    payload_bytes := 0;
    for n = 1 to iterations do
      let mapping = Client.workspace_mapping client in
      let doc, edit =
        if n mod 2 = 0 then (before, edit_a) else (after, edit_b)
      in
      (match Workspace.record_change workspace ~uri ~doc edit with
      | Ok () -> ()
      | Error _ -> failwith "Record change");
      Client.sync client;
      (match
         Client.map_position mapping ~uri { line = 0; character = size }
       with
      | Some pos when pos = size -> ()
      | _ -> failwith "Map position");
      Client.destroy_mapping mapping
    done;
    if !made_full_text <> 0 || !payload_bytes <> iterations then
      failwith "Non-local sync";
    !payload_bytes

let setup_editor ~size ~files =
  let module State = Codemirror_ml_state in
  let module View = Codemirror_ml_view.Editor_view in
  let uri = "file:///bench" in
  let connection = Plugin.create ~scheduler () in
  let client = Plugin.protocol_client connection in
  let payload_bytes = connect client in
  let doc =
    (* Vary the number of lines while keeping each line bounded. *)
    let line = State.Utf16.of_utf8 (String.make 127 'x') in
    State.Text.of_lines
      (List.init (size / 128) (fun _ -> line) @ [ State.Utf16.empty ])
  in
  let view =
    View.create ~doc:(State.Change_set.Text doc)
      ~extensions:(Plugin.extension connection ~uri ())
      ~report_exception:(fun context exn ->
        failwith (context ^ ": " ^ Printexc.to_string exn))
      ()
  in
  for n = 1 to files - 1 do
    match
      Client.open_file client
        ~uri:("file:///other/" ^ string_of_int n)
        ~language_id:"text" State.Text.empty
    with
    | Ok () -> ()
    | Error _ -> failwith "Open file"
  done;
  let edit ch =
    let module Change = State.Change_set in
    let changes =
      Change.Edit
        {
          from = 0;
          to_ = Some 1;
          insert = Some (String (State.Utf16.of_utf8 ch));
        }
    in
    [ State.Transaction.spec ~changes () ]
  in
  let a = edit "a" and b = edit "b" in
  fun iterations ->
    payload_bytes := 0;
    for n = 1 to iterations do
      let mapping = Client.workspace_mapping client in
      (match View.dispatch_specs view (if n mod 2 = 0 then a else b) with
      | Ok () -> ()
      | Error _ -> failwith "Dispatch edit");
      Client.sync client;
      (match Client.map_pos mapping ~uri size with
      | Some pos when pos = size -> ()
      | _ -> failwith "Map position");
      Client.destroy_mapping mapping
    done;
    if !payload_bytes <> iterations then failwith "Non-local editor sync";
    !payload_bytes
