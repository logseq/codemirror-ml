(** JSON-RPC 2.0 message envelopes for the CodeMirror LSP client. The transport
    adapter handles JSON text. *)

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

val encode : message -> json
(** Encode one message. A response with [id = None] has a null ID. Optional
    [params] and error [data] are omitted when absent. *)

val decode : json -> (message, string) result
(** Validate one envelope and report malformed messages as errors. IDs and error
    codes use [Int] for integers. Payloads are kept as supplied, including
    explicit null values. Duplicate protocol members are errors. Unrecognized
    envelope and error members are ignored. *)
