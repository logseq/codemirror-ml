(* Ported from @codemirror/lsp-client 6.3.1, src/client.ts.
   Copyright (C) 2025 by Marijn Haverbeke and others. *)

module Request_map = Map.Make (Int)
module Mapping_map = Map.Make (Int)
module Uri_map = Map.Make (String)

type transport = {
  send : Json_rpc.json -> (unit, string) result;
  subscribe : (Json_rpc.json -> unit) -> unit -> unit;
}

type scheduler = { after : ms:int -> (unit -> unit) -> unit -> unit }

type error =
  | Not_connected
  | Disconnected
  | Timed_out
  | Transport_error of string
  | Server_error of Json_rpc.error
  | Invalid_result of string

type event =
  | Malformed_message of string
  | Unexpected_response of Json_rpc.id option
  | Notification_send_failed of string
  | Unhandled_notification of Json_rpc.notification
  | Window_log of Protocol.window_message
  | Window_message of Protocol.window_message

type notification_handler = Json_rpc.notification -> bool

type extension = {
  client_capabilities : (string * Json_rpc.json) list;
  notification_handlers : (string * notification_handler) list;
}

type config = {
  root_uri : string option;
  initialization_options : Json_rpc.json option;
  timeout_ms : int;
  notification_handlers : (string * notification_handler) list;
  extensions : extension list;
  on_event : event -> unit;
}

let default_config =
  {
    root_uri = None;
    initialization_options = None;
    timeout_ms = 3000;
    notification_handlers = [];
    extensions = [];
    on_event = (fun _ -> ());
  }

type 'result request = { owner : unit ref; mutable id : int option }

type pending = {
  cancel_timer : unit -> unit;
  finish : (Json_rpc.json, error) result -> unit;
}

type command = { run : unit -> unit; fail : error -> unit }

type 'changes mapped_changes = {
  synced : 'changes;
  mutable combined : ('changes * 'changes) option;
}

type connection = {
  transport : transport;
  commands : command Queue.t;
  mutable draining : bool;
  mutable unsubscribe : unit -> unit;
}

type state =
  | No_connection
  | Connecting of connection
  | Ready of connection * Protocol.capabilities
  | Failed of connection * error

type status =
  | Offline
  | Initializing
  | Initialized
  | Initialization_failed of error

type ('doc, 'changes) t = {
  config : config;
  scheduler : scheduler;
  workspace : ('doc, 'changes) Workspace.t;
  owner : unit ref;
  mutable state : state;
  mutable next_id : int;
  mutable pending : pending Request_map.t;
  mutable next_mapping_id : int;
  mutable mappings : ('doc, 'changes) mapping Mapping_map.t;
}

and ('doc, 'changes) mapping = {
  client : ('doc, 'changes) t;
  mapping_id : int;
  start_docs : 'doc Workspace.snapshot;
  mutable changes : 'changes mapped_changes Uri_map.t;
}

let create ?(config = default_config) ~scheduler workspace =
  {
    config;
    scheduler;
    workspace;
    owner = ref ();
    state = No_connection;
    next_id = 0;
    pending = Request_map.empty;
    next_mapping_id = 0;
    mappings = Mapping_map.empty;
  }

let workspace t = t.workspace

let status t =
  match t.state with
  | No_connection -> Offline
  | Connecting _ -> Initializing
  | Ready _ -> Initialized
  | Failed (_, error) -> Initialization_failed error

let server_capabilities t =
  match t.state with Ready (_, capabilities) -> Some capabilities | _ -> None

let current_connection t =
  match t.state with
  | No_connection -> None
  | Connecting c | Ready (c, _) | Failed (c, _) -> Some c

let send connection message =
  let json = Json_rpc.encode message in
  match connection.transport.send json with
  | Ok () -> Ok ()
  | Error message | (exception Failure message) ->
      Error (Transport_error message)
  | exception exn -> Error (Transport_error (Printexc.to_string exn))

let send_notification t c message =
  match send c message with
  | Error (Transport_error message) ->
      t.config.on_event (Notification_send_failed message)
  | _ -> ()

let complete t id outcome =
  match Request_map.find_opt id t.pending with
  | None -> false
  | Some pending ->
      t.pending <- Request_map.remove id t.pending;
      pending.cancel_timer ();
      pending.finish outcome;
      true

let send_request t connection token method_ params finish =
  let id = t.next_id + 1 in
  let message = Protocol.request_message method_ (Json_rpc.Number id) params in
  t.next_id <- id;
  token.id <- Some id;
  let finish = function
    | Error error -> finish (Error error)
    | Ok json ->
        finish
          (Result.map_error
             (fun e -> Invalid_result e)
             (Protocol.decode_result method_ json))
  in
  let cancel_timer =
    t.scheduler.after ~ms:(max 0 t.config.timeout_ms) (fun () ->
        ignore (complete t id (Error Timed_out)))
  in
  t.pending <- Request_map.add id { cancel_timer; finish } t.pending;
  match send connection message with
  | Ok () -> ()
  | Error error -> ignore (complete t id (Error error))

let drain t c =
  if not c.draining then (
    c.draining <- true;
    Fun.protect
      ~finally:(fun () -> c.draining <- false)
      (fun () ->
        let rec loop () =
          match t.state with
          | Ready (current, _) when current == c -> (
              match Queue.take_opt c.commands with
              | None -> ()
              | Some command ->
                  command.run ();
                  loop ())
          | _ -> ()
        in
        loop ()))

let enqueue t make_command =
  match t.state with
  | No_connection -> Some Not_connected
  | Failed (_, error) -> Some error
  | Connecting c ->
      Queue.add (make_command c) c.commands;
      None
  | Ready (c, _) ->
      Queue.add (make_command c) c.commands;
      drain t c;
      None

let request t method_ params finish =
  let token = { owner = t.owner; id = None } in
  let refused =
    enqueue t (fun c ->
        {
          run = (fun () -> send_request t c token method_ params finish);
          fail = (fun error -> finish (Error error));
        })
  in
  Option.iter (fun error -> finish (Error error)) refused;
  token

let notify t method_ params =
  let message = Protocol.notification_message method_ params in
  ignore
    (enqueue t (fun c ->
         {
           run = (fun () -> send_notification t c message);
           fail = (fun _ -> ());
         }))

let cancel_request t (token : _ request) =
  if token.owner == t.owner then
    match token.id with
    | Some id when Request_map.mem id t.pending ->
        notify t Protocol.cancel_request (Json_rpc.Number id)
    | _ -> ()

let handle_notification t (notification : Json_rpc.notification) =
  let handled handlers =
    match List.assoc_opt notification.method_ handlers with
    | Some handle -> handle notification
    | None -> false
  in
  if
    not
      (handled t.config.notification_handlers
      || List.exists
           (fun (ext : extension) -> handled ext.notification_handlers)
           t.config.extensions)
  then
    match notification.method_ with
    | ("window/logMessage" | "window/showMessage") as method_ -> (
        match Protocol.window_message notification.params with
        | Error message -> t.config.on_event (Malformed_message message)
        | Ok message -> (
            match (method_, message.severity) with
            | "window/logMessage", (Error | Warning) ->
                t.config.on_event (Window_log message)
            | "window/logMessage", _ -> ()
            | _, (Error | Warning | Info) ->
                t.config.on_event (Window_message message)
            | _ -> ()))
    | _ -> t.config.on_event (Unhandled_notification notification)

let receive t c json =
  match current_connection t with
  | Some current when current == c -> (
      match Json_rpc.decode json with
      | Error message -> t.config.on_event (Malformed_message message)
      | Ok (Notification notification) -> handle_notification t notification
      | Ok (Request request) ->
          let error : Json_rpc.error =
            { code = -32601; message = "Method not implemented"; data = None }
          in
          send_notification t c
            (Response { id = Some request.id; result = Error error })
      | Ok (Response response) ->
          let finished =
            match response.id with
            | Some (Number id) ->
                complete t id
                  (Result.map_error
                     (fun error -> Server_error error)
                     response.result)
            | _ -> false
          in
          if not finished then
            t.config.on_event (Unexpected_response response.id))
  | _ -> ()

let did_open t (file : _ Workspace.file) =
  let docs = Workspace.document_ops t.workspace in
  let params : Protocol.document_item =
    {
      uri = file.uri;
      language_id = file.language_id;
      version = file.version;
      text = docs.text file.doc;
    }
  in
  notify t Protocol.did_open params

let open_file t ~uri ~language_id doc =
  Result.map
    (fun file ->
      match t.state with Connecting _ | Ready _ -> did_open t file | _ -> ())
    (Workspace.open_file t.workspace ~uri ~language_id doc)

let close_file t ~uri =
  if Workspace.close_file t.workspace ~uri then notify t Protocol.did_close uri

let disconnect t =
  match current_connection t with
  | None -> ()
  | Some c ->
      t.state <- No_connection;
      let pending = t.pending in
      t.pending <- Request_map.empty;
      c.unsubscribe ();
      Request_map.iter (fun _ request -> request.cancel_timer ()) pending;
      Queue.iter (fun command -> command.fail Disconnected) c.commands;
      Queue.clear c.commands;
      Request_map.iter
        (fun _ request -> request.finish (Error Disconnected))
        pending

let finish_initialize t c on_initialized outcome =
  match t.state with
  | Connecting current when current == c -> (
      let outcome =
        Result.bind outcome (fun capabilities ->
            let message =
              Protocol.notification_message Protocol.initialized ()
            in
            Result.map (fun () -> capabilities) (send c message))
      in
      match t.state with
      | Connecting current when current == c -> (
          match outcome with
          | Ok capabilities ->
              t.state <- Ready (c, capabilities);
              drain t c;
              on_initialized (Ok ())
          | Error error ->
              t.state <- Failed (c, error);
              Queue.iter (fun command -> command.fail error) c.commands;
              Queue.clear c.commands;
              on_initialized (Error error))
      | _ -> on_initialized (Error Disconnected))
  | _ -> on_initialized (Error Disconnected)

let connect t transport ~on_initialized =
  disconnect t;
  if Option.is_some (current_connection t) then
    on_initialized (Error Disconnected)
  else
    let c =
      {
        transport;
        commands = Queue.create ();
        draining = false;
        unsubscribe = (fun () -> ());
      }
    in
    t.state <- Connecting c;
    let finish = finish_initialize t c on_initialized in
    match transport.subscribe (receive t c) with
    | exception Failure message -> finish (Error (Transport_error message))
    | exception exn -> finish (Error (Transport_error (Printexc.to_string exn)))
    | unsubscribe ->
        if
          not
            (Option.fold ~none:false
               ~some:(fun current -> current == c)
               (current_connection t))
        then (
          unsubscribe ();
          on_initialized (Error Disconnected))
        else (
          c.unsubscribe <- unsubscribe;
          List.iter (did_open t) (Workspace.files t.workspace);
          let extensions =
            List.map (fun f -> f.client_capabilities) t.config.extensions
          in
          let params : Protocol.initialize_params =
            {
              root_uri = t.config.root_uri;
              initialization_options = t.config.initialization_options;
              client_capabilities = Protocol.client_capabilities ~extensions;
            }
          in
          let token = { owner = t.owner; id = None } in
          send_request t c token Protocol.initialize params finish)

let workspace_mapping t =
  let mapping_id = t.next_mapping_id in
  t.next_mapping_id <- mapping_id + 1;
  let start_docs = Workspace.snapshot t.workspace in
  let mapping =
    { client = t; mapping_id; start_docs; changes = Uri_map.empty }
  in
  t.mappings <- Mapping_map.add mapping_id mapping t.mappings;
  mapping

let destroy_mapping mapping =
  let t = mapping.client in
  t.mappings <- Mapping_map.remove mapping.mapping_id t.mappings

let mapping_document mapping ~uri =
  Option.map
    (fun (file : _ Workspace.file) -> file.doc)
    (Workspace.snapshot_file mapping.start_docs uri)

let mapping_changes mapping ~uri =
  if Option.is_none (Workspace.snapshot_file mapping.start_docs uri) then None
  else
    let workspace = mapping.client.workspace in
    match
      ( Uri_map.find_opt uri mapping.changes,
        Workspace.pending_changes workspace ~uri )
    with
    | Some tracked, Some pending -> (
        match tracked.combined with
        | Some (known, changes) when known == pending -> Some changes
        | _ ->
            let changes =
              (Workspace.change_ops workspace).compose tracked.synced pending
            in
            tracked.combined <- Some (pending, changes);
            Some changes)
    | Some tracked, None ->
        tracked.combined <- None;
        Some tracked.synced
    | None, changes -> changes

let map_pos mapping ~uri ?(assoc = -1) ?(mode = Workspace.Simple) pos =
  match mapping_changes mapping ~uri with
  | None -> Some pos
  | Some changes ->
      (Workspace.change_ops mapping.client.workspace).map_pos changes pos ~assoc
        mode

let map_position mapping ~uri ?assoc ?mode position =
  let ops = Workspace.document_ops mapping.client.workspace in
  let offset =
    Option.bind (mapping_document mapping ~uri) (fun doc ->
        Pos.from_position ops.positions doc position)
  in
  Option.bind offset (map_pos mapping ~uri ?assoc ?mode)

let track_changes t (update : (_, _) Workspace.update) =
  let uri = update.file.uri in
  let ops = Workspace.change_ops t.workspace in
  Mapping_map.iter
    (fun _ mapping ->
      if Option.is_some (Workspace.snapshot_file mapping.start_docs uri) then
        let synced =
          match Uri_map.find_opt uri mapping.changes with
          | None -> update.changes
          | Some previous -> ops.compose previous.synced update.changes
        in
        mapping.changes <-
          Uri_map.add uri { synced; combined = None } mapping.changes)
    t.mappings

let content_changes t sync_kind (update : (_, _) Workspace.update) =
  let docs = Workspace.document_ops t.workspace in
  if sync_kind <> Protocol.Incremental || docs.length update.file.doc < 1024
  then [ Protocol.Replace (docs.text update.file.doc) ]
  else
    let result = ref [] in
    let position offset =
      match Pos.to_position docs.positions update.prev_doc offset with
      | Some position -> position
      | None ->
          invalid_arg
            "LSP workspace change offset outside the previous document"
    in
    (Workspace.change_ops t.workspace).iter_changes update.changes
      (fun ~from ~to_ ~inserted ->
        let range : Protocol.range =
          { start = position from; end_ = position to_ }
        in
        result := Protocol.Edit (range, docs.text inserted) :: !result);
    !result

let sync t =
  let updates = Workspace.sync_files t.workspace in
  List.iter (track_changes t) updates;
  let sync_kind =
    match t.state with
    | Ready (_, caps) -> Protocol.text_document_sync caps
    | Connecting _ -> Protocol.Full
    | No_connection | Failed _ -> Protocol.No_sync
  in
  if sync_kind <> Protocol.No_sync then
    List.iter
      (fun (update : (_, _) Workspace.update) ->
        let params : Protocol.did_change_params =
          {
            uri = update.file.uri;
            version = update.file.version;
            changes = content_changes t sync_kind update;
          }
        in
        notify t Protocol.did_change params)
      updates
