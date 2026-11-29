(* LSP payloads and capability negotiation from @codemirror/lsp-client 6.3.1,
   src/client.ts. Copyright (C) 2025 by Marijn Haverbeke and others. *)

open Json_rpc
module Fields = Map.Make (String)

type ('params, 'result) request = {
  request_method : string;
  encode_request : 'params -> json option;
  decode_result : json -> ('result, string) result;
}

type 'params notification = {
  notification_method : string;
  encode_notification : 'params -> json option;
}

let request request_method ~encode ~decode =
  { request_method; encode_request = encode; decode_result = decode }

let notification notification_method ~encode =
  { notification_method; encode_notification = encode }

let request_message request id params =
  Request
    {
      id;
      method_ = request.request_method;
      params = request.encode_request params;
    }

let decode_result request result = request.decode_result result

let notification_message notification params =
  Notification
    {
      method_ = notification.notification_method;
      params = notification.encode_notification params;
    }

type sync_kind = No_sync | Full | Incremental
type position_encoding = Utf8 | Utf16 | Utf32 | Other_encoding of string
type capabilities = { fields : (string * json) list; sync : sync_kind }

let rec sync_kind = function
  | Some (Object fields) -> sync_kind (List.assoc_opt "change" fields)
  | Some (Int 2 | Float 2.) -> Incremental
  | Some (Int 0 | Float 0. | Bool false | String "" | Null) | None -> No_sync
  | Some _ -> Full

let capabilities = function
  | Object fields ->
      Ok { fields; sync = sync_kind (List.assoc_opt "textDocumentSync" fields) }
  | _ -> Error "Expected server capabilities object"

let text_document_sync capabilities = capabilities.sync
let capability_fields capabilities = capabilities.fields

let position_encoding capabilities =
  match List.assoc_opt "positionEncoding" capabilities.fields with
  | Some (String "utf-8") -> Utf8
  | Some (String "utf-32") -> Utf32
  | Some (String encoding) when encoding <> "utf-16" -> Other_encoding encoding
  | _ -> Utf16

let has_capability capabilities name =
  match List.assoc_opt name capabilities.fields with
  | None | Some (Null | Bool false | Int 0 | Float 0. | String "") -> false
  | Some _ -> true

let defaults =
  let formats = Array [ String "markdown"; String "plaintext" ] in
  let enabled = Object [] in
  [
    ("general", Object [ ("markdown", Object [ ("parser", String "marked") ]) ]);
    ( "textDocument",
      Object
        [
          ( "completion",
            Object
              [
                ( "completionItem",
                  Object
                    [
                      ("snippetSupport", Bool true);
                      ("documentationFormat", formats);
                      ("insertReplaceSupport", Bool false);
                    ] );
                ( "completionList",
                  Object
                    [
                      ( "itemDefaults",
                        Array
                          [
                            String "commitCharacters";
                            String "editRange";
                            String "insertTextFormat";
                          ] );
                    ] );
                ("completionItemKind", Object [ ("valueSet", Array []) ]);
                ("contextSupport", Bool true);
              ] );
          ("hover", Object [ ("contentFormat", formats) ]);
          ("formatting", enabled);
          ("rename", enabled);
          ( "signatureHelp",
            Object
              [
                ("contextSupport", Bool true);
                ( "signatureInformation",
                  Object
                    [
                      ("documentationFormat", formats);
                      ( "parameterInformation",
                        Object [ ("labelOffsetSupport", Bool true) ] );
                      ("activeParameterSupport", Bool true);
                    ] );
              ] );
          ("definition", enabled);
          ("declaration", enabled);
          ("implementation", enabled);
          ("typeDefinition", enabled);
          ("references", enabled);
        ] );
    ("window", Object [ ("showMessage", enabled) ]);
  ]

(* Upstream merges overlapping objects by their enumerable own properties,
   including array indices. A null override keeps the original value. *)
let object_fields = function
  | Object fields -> Some fields
  | Array items ->
      Some (List.mapi (fun i item -> (string_of_int i, item)) items)
  | Null -> Some []
  | _ -> None

let rec merge base add =
  let index fields =
    List.fold_left
      (fun acc (key, value) -> Fields.add key value acc)
      Fields.empty fields
  in
  let base_fields = index base and add_fields = index add in
  let merge_field (key, value) =
    match Fields.find_opt key add_fields with
    | None | Some Null -> (key, value)
    | Some added -> (
        match (object_fields value, object_fields added) with
        | Some base, Some add -> (key, Object (merge base add))
        | _ -> (key, added))
  in
  List.map merge_field base
  @ List.filter (fun (key, _) -> not (Fields.mem key base_fields)) add

let client_capabilities ~extensions = List.fold_left merge defaults extensions

type initialize_params = {
  root_uri : string option;
  initialization_options : json option;
  client_capabilities : (string * json) list;
}

let initialize =
  let encode { root_uri; initialization_options; client_capabilities } =
    let root =
      match root_uri with None | Some "" -> Null | Some uri -> String uri
    in
    Some
      (Object
         ([
            ("processId", Null);
            ("clientInfo", Object [ ("name", String "@codemirror/lsp-client") ]);
            ("rootUri", root);
            ("capabilities", Object client_capabilities);
          ]
         @
         match initialization_options with
         | None -> []
         | Some value -> [ ("initializationOptions", value) ]))
  in
  let decode = function
    | Object fields -> (
        match List.assoc_opt "capabilities" fields with
        | Some value -> capabilities value
        | None -> Error "Missing server capabilities")
    | _ -> Error "Expected initialize result object"
  in
  request "initialize" ~encode ~decode

let initialized =
  notification "initialized" ~encode:(fun () -> Some (Object []))

let cancel_request =
  notification "$/cancelRequest" ~encode:(fun id ->
      let value =
        match id with Number n -> Int n | Text text -> String text
      in
      Some (Object [ ("id", value) ]))

type document_item = {
  uri : string;
  language_id : string;
  version : int;
  text : string;
}

type range = { start : Pos.t; end_ : Pos.t }
type text_edit = { range : range; new_text : string }
type location = { uri : string; range : range }
type content_change = Replace of string | Edit of range * string

type did_change_params = {
  uri : string;
  version : int;
  changes : content_change list;
}

let encode_position (pos : Pos.t) =
  Object [ ("line", Int pos.line); ("character", Int pos.character) ]

let decode_position = function
  | Object fields -> (
      match
        (List.assoc_opt "line" fields, List.assoc_opt "character" fields)
      with
      | Some (Int line), Some (Int character) -> Ok { Pos.line; character }
      | _ -> Error "Expected integer position line and character")
  | _ -> Error "Expected position object"

let decode_range = function
  | Object fields -> (
      match (List.assoc_opt "start" fields, List.assoc_opt "end" fields) with
      | Some start, Some end_ ->
          Result.bind (decode_position start) (fun start ->
              Result.map (fun end_ -> { start; end_ }) (decode_position end_))
      | _ -> Error "Missing range endpoints")
  | _ -> Error "Expected range object"

let decode_text_edit = function
  | Object fields -> (
      match
        (List.assoc_opt "range" fields, List.assoc_opt "newText" fields)
      with
      | Some range, Some (String new_text) ->
          Result.map (fun range -> { range; new_text }) (decode_range range)
      | _ -> Error "Expected edit range and newText")
  | _ -> Error "Expected text edit object"

let decode_location = function
  | Object fields -> (
      match (List.assoc_opt "uri" fields, List.assoc_opt "range" fields) with
      | Some (String uri), Some range ->
          Result.map (fun range -> { uri; range }) (decode_range range)
      | _ -> Error "Expected location URI and range")
  | _ -> Error "Expected location object"

let text_document uri = Object [ ("uri", String uri) ]

let change = function
  | Replace text -> Object [ ("text", String text) ]
  | Edit ({ start; end_ }, text) ->
      Object
        [
          ( "range",
            Object
              [
                ("start", encode_position start); ("end", encode_position end_);
              ] );
          ("text", String text);
        ]

let did_open =
  notification "textDocument/didOpen"
    ~encode:(fun ({ uri; language_id; version; text } : document_item) ->
      Some
        (Object
           [
             ( "textDocument",
               Object
                 [
                   ("uri", String uri);
                   ("languageId", String language_id);
                   ("version", Int version);
                   ("text", String text);
                 ] );
           ]))

let did_change =
  notification "textDocument/didChange"
    ~encode:(fun { uri; version; changes } ->
      Some
        (Object
           [
             ( "textDocument",
               Object [ ("uri", String uri); ("version", Int version) ] );
             ("contentChanges", Array (List.map change changes));
           ]))

let did_close =
  notification "textDocument/didClose" ~encode:(fun uri ->
      Some (Object [ ("textDocument", text_document uri) ]))

type message_severity = Error | Warning | Info | Log | Other of int
type window_message = { severity : message_severity; message : string }

let window_message = function
  | Some (Object fields) -> (
      match (List.assoc_opt "type" fields, List.assoc_opt "message" fields) with
      | Some (Int kind), Some (String message) ->
          let severity =
            match kind with
            | 1 -> Error
            | 2 -> Warning
            | 3 -> Info
            | 4 -> Log
            | kind -> Other kind
          in
          Ok { severity; message }
      | _ -> Result.Error "Expected window message type and text")
  | _ -> Result.Error "Expected window message params object"
