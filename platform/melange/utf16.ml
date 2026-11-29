type t = Js.String.t
type error = Invalid_code_unit of { index : int; value : int }

let of_js_string text = text
let to_js_string text = text
let empty = ""
let length = Js.String.length

external code_unit_at : t -> int -> int = "charCodeAt" [@@mel.send]
external join : t array -> (_ [@mel.as ""]) -> t = "join" [@@mel.send]

let get text index =
  if index < 0 || index >= length text then invalid_arg "Utf16.get";
  code_unit_at text index

let sub text start count =
  if start < 0 || count < 0 || start > length text - count then
    invalid_arg "Utf16.sub";
  Js.String.slice ~start ~end_:(start + count) text

let of_code_units units =
  let size = Array.length units in
  let rec validate index =
    if index = size then Ok ()
    else
      let value = units.(index) in
      if value < 0 || value > 0xffff then Error (Invalid_code_unit { index; value })
      else validate (index + 1)
  in
  match validate 0 with
  | Error _ as error -> error
  | Ok () ->
      (* Bound the number of arguments passed to the JavaScript call. *)
      let chunk_size = 4096 in
      let chunks =
        Array.init ((size + chunk_size - 1) / chunk_size) (fun index ->
          let start = index * chunk_size in
          Js.String.fromCharCodeMany (Array.sub units start (min chunk_size (size - start))))
      in
      Ok (join chunks)

let to_code_units text = Array.init (length text) (code_unit_at text)

type decoder
type decoder_options

module Bytes_array = Js.Typed_array.Uint8Array

external decoder_options : ignoreBOM:bool -> decoder_options = "" [@@mel.obj]
external text_decoder : string -> decoder_options -> decoder = "TextDecoder"
[@@mel.new]

external decode : decoder -> Bytes_array.t -> Js.String.t = "decode" [@@mel.send]
external allocate_bytes : int -> Bytes_array.t = "Uint8Array" [@@mel.new]

let decoder = lazy (text_decoder "utf-8" (decoder_options ~ignoreBOM:true))

let decode_utf8 input =
  (* Melange strings store OCaml bytes. ASCII already has the browser representation. *)
  let length = String.length input in
  let rec ascii index =
    index = length || (Char.code input.[index] < 128 && ascii (index + 1))
  in
  if ascii 0 then input
  else (
    let bytes = allocate_bytes length in
    for index = 0 to length - 1 do
      Bytes_array.unsafe_set bytes index (Char.code input.[index])
    done;
    decode (Lazy.force decoder) bytes)
