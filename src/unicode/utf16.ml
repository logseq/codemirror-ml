(* Code point helpers follow @codemirror/state 6.7.6, src/char.ts
   (651084c8a322b3a19b2bb3e00eee7d4a61d641af). See LICENSE.upstream. *)

type t = { packed : string; start : int; length : int }
type code_unit_error = Invalid_code_unit of { index : int; value : int }
type utf8_error = Malformed_utf8 of { byte_offset : int }
type utf16_error = Unpaired_surrogate of { index : int; code_unit : int }

let empty = { packed = ""; start = 0; length = 0 }
let length text = text.length
let of_packed packed = { packed; start = 0; length = String.length packed / 2 }

let unit_at text index =
  (* Melange's String.get_uint16_le copies the source to bytes before reading. *)
  let offset = text.start + (index * 2) in
  String.get_uint8 text.packed offset
  lor (String.get_uint8 text.packed (offset + 1) lsl 8)

let get text index =
  if index < 0 || index >= text.length then invalid_arg "Utf16.get";
  unit_at text index

let sub text start len =
  if start < 0 || len < 0 || start > text.length - len then
    invalid_arg "Utf16.sub";
  if len = 0 then empty
  else if len = text.length then text
  else { text with start = text.start + (start * 2); length = len }

let equal left right =
  let rec loop index =
    index = left.length
    || (unit_at left index = unit_at right index && loop (index + 1))
  in
  let is_full text = text.length * 2 = String.length text.packed in
  left == right
  || left.length = right.length
     &&
     if is_full left && is_full right then String.equal left.packed right.packed
     else loop 0

let max_length = Sys.max_string_length / 2

let compact text =
  if text.length * 2 = String.length text.packed then text
  else
    let length = text.length * 2 in
    let packed = Bytes.create length in
    Bytes.blit_string text.packed text.start packed 0 length;
    of_packed (Bytes.unsafe_to_string packed)

let concat = function
  | [] -> empty
  | [ text ] -> text
  | texts ->
      let total =
        List.fold_left
          (fun total text ->
            if text.length > max_length - total then invalid_arg "Utf16.concat";
            total + text.length)
          0 texts
      in
      let packed = Bytes.create (total * 2) in
      let copy offset text =
        let byte_count = text.length * 2 in
        Bytes.blit_string text.packed text.start packed offset byte_count;
        offset + byte_count
      in
      ignore (List.fold_left copy 0 texts);
      of_packed (Bytes.unsafe_to_string packed)

let append left right =
  if left.length = 0 then right
  else if right.length = 0 then left
  else concat [ left; right ]

let init length f =
  if length < 0 || length > max_length then invalid_arg "Utf16.init";
  let packed = Bytes.create (length * 2) in
  let rec loop index =
    if index = length then Ok (of_packed (Bytes.unsafe_to_string packed))
    else
      let value = f index in
      if value < 0 || value > 0xffff then
        Error (Invalid_code_unit { index; value })
      else (
        Bytes.set_uint16_le packed (index * 2) value;
        loop (index + 1))
  in
  loop 0

let of_code_units units = init (Array.length units) (Array.get units)
let to_code_units text = Array.init text.length (unit_at text)
let is_high code = code >= 0xd800 && code < 0xdc00
let is_low code = code >= 0xdc00 && code < 0xe000
let code_point_size code = if code < 0x10000 then 1 else 2

let point_at text index =
  let high = unit_at text index in
  if is_high high && index + 1 < text.length then
    let low = unit_at text (index + 1) in
    if is_low low then 0x10000 + ((high - 0xd800) lsl 10) + (low - 0xdc00)
    else high
  else high

let code_point_at text index =
  if index < 0 || index >= text.length then None else Some (point_at text index)

let add_code_point buffer code =
  if code <= 0xffff then Buffer.add_uint16_le buffer (code land 0xffff)
  else
    let offset = Int32.(sub (of_int code) 0x10000l) in
    let high = Int32.(to_int (shift_right offset 10)) + 0xd800 in
    let low = Int32.(to_int (logand offset 0x3ffl)) + 0xdc00 in
    Buffer.add_uint16_le buffer (high land 0xffff);
    Buffer.add_uint16_le buffer low

let from_code_point code =
  let buffer = Buffer.create 4 in
  add_code_point buffer code;
  of_packed (Buffer.contents buffer)

let of_utf8 input =
  (* Decode the byte array directly, since Melange's String decoder would copy
     the whole input at every offset. *)
  let bytes = Bytes.of_string input in
  let length = Bytes.length bytes in
  let buffer = Buffer.create length in
  let rec loop byte_offset =
    if byte_offset = length then Ok (of_packed (Buffer.contents buffer))
    else
      let decoded = Bytes.get_utf_8_uchar bytes byte_offset in
      if not (Uchar.utf_decode_is_valid decoded) then
        Error (Malformed_utf8 { byte_offset })
      else
        let code = Uchar.to_int (Uchar.utf_decode_uchar decoded) in
        add_code_point buffer code;
        loop (byte_offset + Uchar.utf_decode_length decoded)
  in
  loop 0

let to_utf8 text =
  let buffer = Buffer.create text.length in
  let rec loop index =
    if index = text.length then Ok (Buffer.contents buffer)
    else
      let code = point_at text index in
      if is_high code || is_low code then
        Error (Unpaired_surrogate { index; code_unit = code })
      else (
        Buffer.add_utf_8_uchar buffer (Uchar.of_int code);
        loop (index + code_point_size code))
  in
  loop 0
