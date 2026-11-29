(** Typed method descriptors and the LSP payloads used by [Client]. *)

type ('params, 'result) request
type 'params notification

val request :
  string ->
  encode:('params -> Json_rpc.json option) ->
  decode:(Json_rpc.json -> ('result, string) result) ->
  ('params, 'result) request

val notification :
  string -> encode:('params -> Json_rpc.json option) -> 'params notification

val request_message :
  ('params, 'result) request -> Json_rpc.id -> 'params -> Json_rpc.message

val decode_result :
  ('params, 'result) request -> Json_rpc.json -> ('result, string) result

val notification_message : 'params notification -> 'params -> Json_rpc.message

type sync_kind = No_sync | Full | Incremental
type position_encoding = Utf8 | Utf16 | Utf32 | Other_encoding of string
type capabilities

val capabilities : Json_rpc.json -> (capabilities, string) result
val text_document_sync : capabilities -> sync_kind

val position_encoding : capabilities -> position_encoding
(** Reports the server's advertised encoding, defaulting to UTF-16. As in
    upstream, this client uses UTF-16 coordinates on the wire. *)

val has_capability : capabilities -> string -> bool
val capability_fields : capabilities -> (string * Json_rpc.json) list

val client_capabilities :
  extensions:(string * Json_rpc.json) list list -> (string * Json_rpc.json) list
(** The upstream defaults merged with each extension in configuration order. *)

type initialize_params = {
  root_uri : string option;
  initialization_options : Json_rpc.json option;
  client_capabilities : (string * Json_rpc.json) list;
}

val initialize : (initialize_params, capabilities) request
val initialized : unit notification
val cancel_request : Json_rpc.id notification

type document_item = {
  uri : string;
  language_id : string;
  version : int;
  text : string;
}

type range = { start : Pos.t; end_ : Pos.t }
type text_edit = { range : range; new_text : string }
type location = { uri : string; range : range }

val encode_position : Pos.t -> Json_rpc.json
val decode_position : Json_rpc.json -> (Pos.t, string) result
val decode_range : Json_rpc.json -> (range, string) result
val decode_text_edit : Json_rpc.json -> (text_edit, string) result
val decode_location : Json_rpc.json -> (location, string) result
val text_document : string -> Json_rpc.json

type content_change = Replace of string | Edit of range * string

type did_change_params = {
  uri : string;
  version : int;
  changes : content_change list;
}

val did_open : document_item notification
val did_change : did_change_params notification
val did_close : string notification

type message_severity = Error | Warning | Info | Log | Other of int
type window_message = { severity : message_severity; message : string }

val window_message : Json_rpc.json option -> (window_message, string) result
