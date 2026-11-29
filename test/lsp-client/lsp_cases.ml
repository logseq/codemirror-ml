(* Ported cases from @codemirror/lsp-client 6.3.1, test/webtest-client.ts and
   test/server.ts. Copyright (C) 2025 by Marijn Haverbeke and others. *)

open Codemirror_ml_lsp_client
open Json_rpc

let equal expected observed =
  if expected <> observed then failwith "Unexpected value"

let ok = function Ok value -> value | Error _ -> failwith "Expected Ok"
let some = function Some value -> value | None -> failwith "Expected Some"

let field name = function
  | Object fields -> some (List.assoc_opt name fields)
  | _ -> failwith ("Expected object with " ^ name)

let string = function String value -> value | _ -> failwith "Expected string"
let int = function Int value -> value | _ -> failwith "Expected int"
let list = function Array values -> values | _ -> failwith "Expected array"
let uri = "file:///home/holly/src/test.js"
let language_id = "javascript"

(* The fake editor handles ASCII edits only, with independent position tests
   for UTF-16. This lets the fake server apply sequential ranges to raw text. *)
type doc = { text : string; index : Pos.Snapshot.t }
type edit = { from : int; to_ : int; insert : string }
type edits = { before : string; after : string; stages : edit list list }

let doc text = { text; index = ok (Pos.Snapshot.of_utf8 text) }

let docs : doc Workspace.document_ops =
  let p = Pos.Snapshot.document in
  {
    length = (fun doc -> Pos.Snapshot.length doc.index);
    text = (fun doc -> doc.text);
    positions =
      {
        lines = (fun doc -> p.lines doc.index);
        line = (fun doc -> p.line doc.index);
        line_at = (fun doc -> p.line_at doc.index);
      };
  }

let apply text { from; to_; insert } =
  String.sub text 0 from ^ insert
  ^ String.sub text to_ (String.length text - to_)

let edit from to_ insert = { from; to_; insert }

let map_stage edits pos assoc =
  let rec scan moved = function
    | [] -> pos + moved
    | edit :: rest ->
        let inserted = String.length edit.insert in
        if pos < edit.from then pos + moved
        else if pos <= edit.to_ then
          edit.from + moved + if assoc < 0 then 0 else inserted
        else scan (moved + inserted - (edit.to_ - edit.from)) rest
  in
  scan 0 edits

let change_ops : (doc, edits) Workspace.change_ops =
  {
    empty = (fun set -> set.stages = []);
    lengths = (fun set -> (String.length set.before, String.length set.after));
    compose =
      (fun a b ->
        { before = a.before; after = b.after; stages = a.stages @ b.stages });
    iter_changes =
      (fun set visit ->
        let edits =
          match set.stages with
          | [ edits ] -> edits
          | _ -> [ edit 0 (String.length set.before) set.after ]
        in
        List.iter
          (fun { from; to_; insert } -> visit ~from ~to_ ~inserted:(doc insert))
          edits);
    map_pos =
      (fun set pos ~assoc mode ->
        equal Workspace.Simple mode;
        Some
          (List.fold_left
             (fun pos stage -> map_stage stage pos assoc)
             pos set.stages));
  }

module Clock = struct
  type t = {
    mutable now : int;
    mutable jobs : (int * (unit -> unit) option ref) list;
  }

  let make () = { now = 0; jobs = [] }

  let scheduler clock : Client.scheduler =
    {
      after =
        (fun ~ms f ->
          let job = ref (Some f) in
          clock.jobs <- clock.jobs @ [ (clock.now + ms, job) ];
          fun () -> job := None);
    }

  let advance clock ms =
    clock.now <- clock.now + ms;
    let due, rest =
      List.partition (fun (at, _) -> at <= clock.now) clock.jobs
    in
    clock.jobs <- rest;
    List.iter
      (fun (_, job) ->
        let run = !job in
        job := None;
        Option.iter (fun f -> f ()) run)
      due
end

module Server = struct
  type t = {
    sync : json;
    wire : message Queue.t;
    replies : message Queue.t;
    files : (string, string) Hashtbl.t;
    mutable receive : (json -> unit) option;
    mutable broken : bool;
    mutable sent : message list;
    mutable initialized : bool;
  }

  let create sync =
    {
      sync;
      wire = Queue.create ();
      replies = Queue.create ();
      files = Hashtbl.create 5;
      receive = None;
      broken = false;
      sent = [];
      initialized = false;
    }

  let transport server : Client.transport =
    {
      subscribe =
        (fun receive ->
          server.receive <- Some receive;
          fun () -> server.receive <- None);
      send =
        (fun json ->
          if server.broken then failwith "Broken Pipe";
          let message = ok (decode json) in
          server.sent <- message :: server.sent;
          Queue.add message server.wire;
          Ok ());
    }

  let broadcast server message = (some server.receive) (encode message)

  let eof text =
    let line = ref 0 and start = ref 0 in
    String.iteri
      (fun index c ->
        if c = '\n' then (
          incr line;
          start := index + 1))
      text;
    (!line, String.length text - !start)

  let offset text pos =
    let rec skip start = function
      | 0 -> start + int (field "character" pos)
      | n -> skip (String.index_from text start '\n' + 1) (n - 1)
    in
    skip 0 (int (field "line" pos))

  let text_document params = field "textDocument" params
  let document_uri params = string (field "uri" (text_document params))

  let request server (request : request) =
    let reply result =
      Queue.add (Response { id = Some request.id; result }) server.replies
    in
    match request.method_ with
    | "initialize" ->
        reply
          (Ok
             (Object
                [
                  ("capabilities", Object [ ("textDocumentSync", server.sync) ]);
                ]))
    | "textDocument/formatting" ->
        let text =
          Hashtbl.find server.files (document_uri (some request.params))
        in
        let line, character = eof text in
        let pos = Object [ ("line", Int line); ("character", Int character) ] in
        let range = Object [ ("start", pos); ("end", pos) ] in
        reply
          (Ok
             (Array
                [
                  Object
                    [ ("range", range); ("newText", String "\n// formatted!") ];
                ]))
    | "custom/sendNotification" ->
        let params = some request.params in
        let method_ = string (field "method" params) in
        let params = Some (field "params" params) in
        Queue.add (Notification { method_; params }) server.replies;
        reply (Ok Null)
    | "test/pending" -> ()
    | _ ->
        reply
          (Error
             { code = -32601; message = "Method not implemented"; data = None })

  let notification server (notification : notification) =
    let params = some notification.params in
    match notification.method_ with
    | "initialized" -> server.initialized <- true
    | "textDocument/didOpen" ->
        Hashtbl.replace server.files (document_uri params)
          (string (field "text" (text_document params)))
    | "textDocument/didClose" ->
        Hashtbl.remove server.files (document_uri params)
    | "textDocument/didChange" ->
        let uri = document_uri params in
        let after =
          List.fold_left
            (fun old payload ->
              let insert = string (field "text" payload) in
              match payload with
              | Object fields -> (
                  match List.assoc_opt "range" fields with
                  | None -> insert
                  | Some range ->
                      apply old
                        (edit
                           (offset old (field "start" range))
                           (offset old (field "end" range))
                           insert))
              | _ -> failwith "Expected change")
            (Hashtbl.find server.files uri)
            (list (field "contentChanges" params))
        in
        Hashtbl.replace server.files uri after
    | _ -> ()

  let process server =
    while not (Queue.is_empty server.wire) do
      match Queue.take server.wire with
      | Request req -> request server req
      | Notification note -> notification server note
      | Response _ -> ()
    done

  let rec flush server =
    process server;
    match Queue.take_opt server.replies with
    | None -> ()
    | Some message ->
        broadcast server message;
        flush server

  let latest_notification server method_ =
    List.find_map
      (function
        | Notification n when n.method_ = method_ -> n.params | _ -> None)
      server.sent
    |> some
end

type fixture = {
  server : Server.t;
  client : (doc, edits) Client.t;
  clock : Clock.t;
  initialization : (unit, Client.error) result option ref;
}

let setup ?config
    ?(sync = Object [ ("openClose", Bool true); ("change", Int 2) ]) () =
  let server = Server.create sync in
  let clock = Clock.make () in
  let workspace = Workspace.create docs change_ops in
  let client =
    Client.create ?config ~scheduler:(Clock.scheduler clock) workspace
  in
  let initialization = ref None in
  Client.connect client (Server.transport server) ~on_initialized:(fun result ->
      initialization := Some result);
  { server; client; clock; initialization }

let open_doc fixture ?(uri = uri) text =
  ok (Client.open_file fixture.client ~uri ~language_id (doc text))

let modify fixture ?(uri = uri) ?before edits =
  let workspace = Client.workspace fixture.client in
  let before =
    match before with
    | Some text -> text
    | None -> (some (Workspace.get_file workspace uri)).doc.text
  in
  let after = List.fold_right (fun edit text -> apply text edit) edits before in
  ok
    (Workspace.record_change workspace ~uri ~doc:(doc after)
       { before; after; stages = [ edits ] })

let server_text fixture ?(uri = uri) () = Hashtbl.find fixture.server.files uri
let method_ name = Protocol.request name ~encode:Option.some ~decode:Result.ok

let request client name params =
  let outcome = ref None in
  let token =
    Client.request client (method_ name) params (fun result ->
        outcome := Some result)
  in
  (token, outcome)

let run name test =
  match test () with
  | () -> Printf.printf "ok - %s\n" name
  | exception exn -> failwith (name ^ ": " ^ Printexc.to_string exn)

let upstream_cases =
  [
    (43, "can connect to a server");
    (48, "can open a file");
    (55, "can update a file");
    (64, "can update a file with multiple changes");
    (74, "can close a file");
    (83, "can open multiple files");
    (94, "can provide mapping");
    (109, "can provide mapping across syncs");
    (126, "reports invalid methods");
    (136, "can receive custom notifications");
    (146, "can report unknown notifications");
    (164, "routes exceptions from Transport.send to the request promise");
    (195, "can convert to LSP positions");
    (203, "can convert from positions");
  ]

let run_upstream line = run (List.assoc line upstream_cases)

let () =
  run_upstream 43 (fun () ->
      let f = setup () in
      equal Client.Initializing (Client.status f.client);
      (match f.server.sent with
      | [
       Request { id = Number 1; method_ = "initialize"; params = Some params };
      ] ->
          equal Null (field "processId" params);
          equal Null (field "rootUri" params)
      | _ -> failwith "Expected initialize request");
      Server.flush f.server;
      equal (Some (Ok ())) !(f.initialization);
      equal true f.server.initialized;
      equal Protocol.Incremental
        (Protocol.text_document_sync
           (some (Client.server_capabilities f.client))));

  run_upstream 48 (fun () ->
      let f = setup () in
      open_doc f "stitchwort";
      equal false (Hashtbl.mem f.server.files uri);
      Server.flush f.server;
      equal "stitchwort" (server_text f ()));

  run_upstream 55 (fun () ->
      let f = setup () in
      open_doc f "goldenrod";
      modify f [ edit 1 1 "-" ];
      Client.sync f.client;
      Server.flush f.server;
      equal "g-oldenrod" (server_text f ()));

  run_upstream 64 (fun () ->
      let f = setup () in
      let text = String.concat "" (List.init 1000 (fun _ -> "hawkweed\n")) in
      open_doc f text;
      Server.flush f.server;
      modify f
        [ edit 0 0 "<"; edit (String.length text) (String.length text) ">" ];
      Client.sync f.client;
      Server.flush f.server;
      let params =
        Server.latest_notification f.server "textDocument/didChange"
      in
      let changes = list (field "contentChanges" params) in
      equal [ ">"; "<" ]
        (List.map (fun item -> string (field "text" item)) changes);
      equal ("<" ^ text ^ ">") (server_text f ()));

  run_upstream 74 (fun () ->
      let f = setup () in
      open_doc f "cowleek";
      Server.flush f.server;
      Client.close_file f.client ~uri;
      Server.flush f.server;
      equal false (Hashtbl.mem f.server.files uri);
      open_doc f "cowleek";
      let file = Workspace.get_file (Client.workspace f.client) uri |> some in
      equal 1 file.version);

  run_upstream 83 (fun () ->
      let f = setup () and other = "file:///x" in
      open_doc f "elder";
      open_doc f ~uri:other "alfalfa";
      modify f [ edit 5 5 "?" ];
      modify f ~uri:other [ edit 7 7 "!" ];
      Client.sync f.client;
      Server.flush f.server;
      equal "elder?" (server_text f ());
      equal "alfalfa!" (server_text f ~uri:other ()));

  let check_mapping sync_between expected =
    let f = setup () in
    open_doc f "1\n2\n3";
    Server.flush f.server;
    let mapping = Client.workspace_mapping f.client in
    let params = Object [ ("textDocument", Object [ ("uri", String uri) ]) ] in
    let _, result = request f.client "textDocument/formatting" params in
    Server.process f.server;
    modify f [ edit 1 3 "" ];
    if sync_between then (
      Client.sync f.client;
      modify f [ edit 0 0 "#" ]);
    Server.flush f.server;
    let pos =
      match list (ok (some !result)) with
      | [ edit ] -> field "start" (field "range" edit)
      | _ -> failwith "Expected one formatting edit"
    in
    let position : Pos.t =
      { line = int (field "line" pos); character = int (field "character" pos) }
    in
    equal 2 position.line;
    equal (Some expected) (Client.map_pos mapping ~uri 5);
    equal (Some expected) (Client.map_position mapping ~uri position);
    Client.destroy_mapping mapping
  in
  run_upstream 94 (fun () -> check_mapping false 3);
  run_upstream 109 (fun () -> check_mapping true 4);

  run_upstream 126 (fun () ->
      let f = setup () in
      let _, result = request f.client "none/such" (Object []) in
      Server.flush f.server;
      match !result with
      | Some (Error (Client.Server_error error)) -> equal (-32601) error.code
      | _ -> failwith "Expected MethodNotFound");

  let note_params = Object [ ("verify", Bool true) ] in
  let trigger_note f =
    let params =
      Object
        [ ("method", String "custom/notification"); ("params", note_params) ]
    in
    ignore (request f.client "custom/sendNotification" params);
    Server.flush f.server
  in
  run_upstream 136 (fun () ->
      let received = ref None in
      let config =
        {
          Client.default_config with
          notification_handlers =
            [
              ( "custom/notification",
                fun (note : notification) ->
                  received := note.params;
                  true );
            ];
        }
      in
      trigger_note (setup ~config ());
      equal (Some note_params) !received);

  run_upstream 146 (fun () ->
      let received = ref None in
      let on_event = function
        | Client.Unhandled_notification note -> received := note.params
        | _ -> ()
      in
      trigger_note (setup ~config:{ Client.default_config with on_event } ());
      equal (Some note_params) !received);

  run_upstream 164 (fun () ->
      let f = setup () in
      Server.flush f.server;
      f.server.broken <- true;
      let _, result = request f.client "test" (Object []) in
      equal (Some (Error (Client.Transport_error "Broken Pipe"))) !result);

  run_upstream 195 (fun () ->
      let snapshot = ok (Pos.Snapshot.of_utf8 "one\ntwo\nthree") in
      let expected : Pos.t = { line = 1; character = 2 } in
      equal (Some expected) (Pos.to_position Pos.Snapshot.document snapshot 6));

  run_upstream 203 (fun () ->
      let snapshot = ok (Pos.Snapshot.of_utf8 "one\ntwo\nthree") in
      let convert = Pos.from_position Pos.Snapshot.document snapshot in
      equal (Some 3) (convert { line = 0; character = 3 });
      equal (Some 9) (convert { line = 2; character = 1 }));

  run "keeps UTF-16 coordinates inside surrogate pairs and on empty lines"
    (fun () ->
      let snapshot =
        ok (Pos.Snapshot.of_utf16 [| 0xD83D; 0xDE00; 0xD800; 10 |])
      in
      let ops = Pos.Snapshot.document in
      let pos line character : Pos.t = { line; character } in
      equal (Some (pos 0 1)) (Pos.to_position ops snapshot 1);
      equal (Some (pos 1 0)) (Pos.to_position ops snapshot 4);
      equal (Some 4) (Pos.from_position ops snapshot (pos 0 4));
      equal None (Pos.from_position_checked ops snapshot (pos 0 4));
      let utf8 = ok (Pos.Snapshot.of_utf8 "\xF0\x9F\x98\x80") in
      equal 2 (Pos.Snapshot.length utf8));

  run "cancellation, timeout and disconnect settle each request at most once"
    (fun () ->
      let events = ref [] in
      let config =
        {
          Client.default_config with
          on_event = (fun event -> events := event :: !events);
        }
      in
      let f = setup ~config () in
      let schedule () =
        let results = ref [] in
        let token =
          Client.request f.client (method_ "test/pending") (Object [])
            (fun result -> results := result :: !results)
        in
        (token, results)
      in
      let token, first = schedule () in
      Client.cancel_request f.client token;
      Clock.advance f.clock 2999;
      equal [] !first;
      Server.flush f.server;
      Client.cancel_request f.client token;
      let cancel = Server.latest_notification f.server "$/cancelRequest" in
      equal (Int 2) (field "id" cancel);
      equal [] !first;
      Clock.advance f.clock 2999;
      equal [] !first;
      Clock.advance f.clock 1;
      let response n = Response { id = Some (Number n); result = Ok Null } in
      Server.broadcast f.server (response 2);
      equal [ Error Client.Timed_out ] !first;
      equal [ Client.Unexpected_response (Some (Number 2)) ] !events;
      let token, second = schedule () in
      Client.cancel_request f.client token;
      Server.broadcast f.server (response 3);
      Clock.advance f.clock 3000;
      equal [ Ok Null ] !second;
      let _, third = schedule () in
      Client.disconnect f.client;
      Clock.advance f.clock 3000;
      equal [ Error Client.Disconnected ] !third;
      equal Client.Offline (Client.status f.client));

  run "preserves JSON-RPC null result, error data and string request IDs"
    (fun () ->
      let messages =
        [
          Response { id = Some (Number 1); result = Ok Null };
          Response
            {
              id = None;
              result =
                Error { code = -32600; message = "Invalid"; data = Some Null };
            };
          Request
            {
              id = Text "server-1";
              method_ = "workspace/configuration";
              params = None;
            };
        ]
      in
      List.iter
        (fun message -> equal (Ok message) (decode (encode message)))
        messages);

  run "negotiates sync format at the 1024-unit cutoff" (fun () ->
      let check sync length expected =
        let f = setup ~sync () in
        open_doc f (String.make length 'x');
        Server.flush f.server;
        modify f [ edit 0 1 "y" ];
        Client.sync f.client;
        Server.flush f.server;
        let sent =
          List.find_map
            (function
              | Notification { method_ = "textDocument/didChange"; params } ->
                  params
              | _ -> None)
            f.server.sent
        in
        let format =
          Option.map
            (fun params ->
              match list (field "contentChanges" params) with
              | [ Object fields ] -> List.mem_assoc "range" fields
              | _ -> failwith "Expected one content change")
            sent
        in
        equal expected format;
        let workspace = Client.workspace f.client in
        equal 1 (some (Workspace.get_file workspace uri)).version
      in
      check (Int 2) 1023 (Some false);
      check (Int 2) 1024 (Some true);
      check (Int 1) 1024 (Some false);
      check (Object [ ("openClose", Bool true) ]) 1024 None);

  run "reports and recovers from failed initialized delivery" (fun () ->
      let f = setup () in
      let _, queued = request f.client "test/pending" (Object []) in
      open_doc f "persisted";
      let stale_receiver = some f.server.receive in
      Server.process f.server;
      f.server.broken <- true;
      Server.flush f.server;
      let error = Client.Transport_error "Broken Pipe" in
      equal (Some (Error error)) !(f.initialization);
      equal (Some (Error error)) !queued;
      equal (Client.Initialization_failed error) (Client.status f.client);
      let replacement = Server.create (Int 2) in
      let connected = ref None in
      Client.connect f.client (Server.transport replacement)
        ~on_initialized:(fun result -> connected := Some result);
      equal None f.server.receive;
      stale_receiver
        (encode (Response { id = Some (Number 2); result = Ok Null }));
      equal None !connected;
      Server.flush replacement;
      equal (Some (Ok ())) !connected;
      equal "persisted" (Hashtbl.find replacement.files uri));
  ()
