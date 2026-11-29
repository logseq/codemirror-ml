(** The backend-neutral LSP client from upstream [client.ts]. *)

type transport = {
  send : Json_rpc.json -> (unit, string) result;
  subscribe : (Json_rpc.json -> unit) -> unit -> unit;
}
(** The adapter serializes JSON and handles any transport framing. [subscribe]
    installs a receiver and returns its unsubscribe function. *)

type scheduler = { after : ms:int -> (unit -> unit) -> unit -> unit }
(** Schedule a callback and return its cancellation function. The scheduler must
    not call the callback inline. Deliver transport and timer callbacks on the
    same event loop as client calls. *)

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

val default_config : config

type status =
  | Offline
  | Initializing
  | Initialized
  | Initialization_failed of error

type ('doc, 'changes) t
type 'result request
type ('doc, 'changes) mapping

val create :
  ?config:config ->
  scheduler:scheduler ->
  ('doc, 'changes) Workspace.t ->
  ('doc, 'changes) t

val workspace : ('doc, 'changes) t -> ('doc, 'changes) Workspace.t
val status : ('doc, 'changes) t -> status
val server_capabilities : ('doc, 'changes) t -> Protocol.capabilities option

val connect :
  ('doc, 'changes) t ->
  transport ->
  on_initialized:((unit, error) result -> unit) ->
  unit

val disconnect : ('doc, 'changes) t -> unit
(** Releases the transport and settles queued and pending requests. *)

val request :
  ('doc, 'changes) t ->
  ('params, 'result) Protocol.request ->
  'params ->
  (('result, error) result -> unit) ->
  'result request
(** Queues during initialization. The timeout starts when the request is sent.
    Completion callbacks can run inline and are called at most once. *)

val notify :
  ('doc, 'changes) t -> 'params Protocol.notification -> 'params -> unit

val cancel_request : ('doc, 'changes) t -> 'result request -> unit
(** Sends the cancellation notification for a pending request on this client.
    The request remains pending for a response or timeout. *)

val open_file :
  ('doc, 'changes) t ->
  uri:string ->
  language_id:string ->
  'doc ->
  (unit, [ `Already_open ]) result

val close_file : ('doc, 'changes) t -> uri:string -> unit
val sync : ('doc, 'changes) t -> unit
val workspace_mapping : ('doc, 'changes) t -> ('doc, 'changes) mapping
val destroy_mapping : ('doc, 'changes) mapping -> unit
val mapping_document : ('doc, 'changes) mapping -> uri:string -> 'doc option

val mapping_changes : ('doc, 'changes) mapping -> uri:string -> 'changes option
(** Composed synchronized and staged changes relative to [mapping_document].
    [None] indicates no applicable changes. *)

val map_pos :
  ('doc, 'changes) mapping ->
  uri:string ->
  ?assoc:int ->
  ?mode:Workspace.map_mode ->
  int ->
  int option

val map_position :
  ('doc, 'changes) mapping ->
  uri:string ->
  ?assoc:int ->
  ?mode:Workspace.map_mode ->
  Pos.t ->
  int option
(** Returns [None] when the starting document or line is unknown, or when the
    requested map mode drops the position. *)
