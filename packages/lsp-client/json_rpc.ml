(* Based on src/client.ts from @codemirror/lsp-client 6.3.1
   (dbb03b05afd3f7f356dc88c3dc5fbfe81a9a3eed).
   Copyright (C) 2025 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   Distributed under the MIT license. See LICENSE. *)

type json =
  | Null
  | Bool of bool
  | Int of int
  | Float of float
  | String of string
  | Array of json list
  | Object of (string * json) list

type id = Number of int | Text of string
type error = { code : int; message : string; data : json option }
type request = { id : id; method_ : string; params : json option }
type notification = { method_ : string; params : json option }
type response = { id : id option; result : (json, error) result }

type message =
  | Request of request
  | Notification of notification
  | Response of response

let version = String "2.0"

let encode_id = function
  | Number value -> Int value
  | Text value -> String value

let optional_field name = function
  | None -> []
  | Some value -> [ (name, value) ]

let encode_error { code; message; data } =
  Object
    ([ ("code", Int code); ("message", String message) ]
    @ optional_field "data" data)

let encode message =
  let fields =
    match message with
    | Request { id; method_; params } ->
        [ ("id", encode_id id); ("method", String method_) ]
        @ optional_field "params" params
    | Notification { method_; params } ->
        ("method", String method_) :: optional_field "params" params
    | Response { id; result } ->
        let id = match id with None -> Null | Some id -> encode_id id in
        let outcome =
          match result with
          | Ok value -> ("result", value)
          | Error error -> ("error", encode_error error)
        in
        [ ("id", id); outcome ]
  in
  Object (("jsonrpc", version) :: fields)

let ( let* ) = Result.bind

let field name fields =
  let rec find found = function
    | [] -> Ok found
    | (key, value) :: rest when String.equal key name -> (
        match found with
        | None -> find (Some value) rest
        | Some _ -> Error ("Duplicate member: " ^ name))
    | _ :: rest -> find found rest
  in
  find None fields

let decode_id = function
  | Int value -> Ok (Number value)
  | String value -> Ok (Text value)
  | _ -> Error "Expected an integer or string ID"

let decode_error = function
  | Object fields ->
      let* code = field "code" fields in
      let* code =
        match code with
        | Some (Int code) -> Ok code
        | _ -> Error "Expected an integer error code"
      in
      let* message = field "message" fields in
      let* message =
        match message with
        | Some (String message) -> Ok message
        | _ -> Error "Expected an error message string"
      in
      let* data = field "data" fields in
      Ok { code; message; data }
  | _ -> Error "Expected an error object"

let decode_response_id = function
  | None -> Error "Missing response ID"
  | Some Null -> Ok None
  | Some value -> Result.map Option.some (decode_id value)

let decode_fields fields =
  let* method_ = field "method" fields in
  let* id = field "id" fields in
  let* params = field "params" fields in
  let* result = field "result" fields in
  let* error = field "error" fields in
  match (method_, params, result, error) with
  | Some (String method_), _, None, None -> (
      match id with
      | None -> Ok (Notification { method_; params })
      | Some value ->
          let* id = decode_id value in
          Ok (Request { id; method_; params }))
  | Some (String _), _, _, _ ->
      Error "Request or notification cannot have a result or error"
  | Some _, _, _, _ -> Error "Expected a method string"
  | None, Some _, _, _ -> Error "Response cannot have params"
  | None, None, Some value, None ->
      let* id = decode_response_id id in
      Ok (Response { id; result = Ok value })
  | None, None, None, Some value ->
      let* id = decode_response_id id in
      let* error = decode_error value in
      Ok (Response { id; result = Error error })
  | None, None, _, _ -> Error "Response must have either a result or an error"

let decode = function
  | Object fields ->
      let* actual_version = field "jsonrpc" fields in
      if actual_version = Some version then decode_fields fields
      else Error "Expected JSON-RPC version 2.0"
  | _ -> Error "Expected a JSON-RPC message object"
