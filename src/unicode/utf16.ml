(* Code point helpers follow @codemirror/state 6.7.6, src/char.ts
   (651084c8a322b3a19b2bb3e00eee7d4a61d641af). See LICENSE.upstream. *)

open Packed_utf16

type t = Packed_utf16.t
type code_unit_error = Invalid_code_unit of { index : int; value : int }
type utf8_error = Malformed_utf8 of { byte_offset : int }
type utf16_error = Unpaired_surrogate of { index : int; code_unit : int }

let empty = view "" ~start:0 ~length:0
let length text = text.length
let of_packed packed = view packed ~start:0 ~length:(String.length packed / 2)
let is_full text = text.length * 2 = String.length text.packed

let get text index =
  if index < 0 || index >= text.length then invalid_arg "Utf16.get";
  unit_at text index

(* From @codemirror/streamparser, src/stringstream.ts, at
   9419d08a7c8559151f73545425e1953fb1d2e0f8. Copyright (C) 2018-2021 by
   Marijn Haverbeke and others. See LICENSE.upstream. *)
let is_ecmascript_whitespace = function
  | 0x0009 | 0x000a | 0x000b | 0x000c | 0x000d | 0x0020 | 0x00a0 | 0x1680
  | 0x2028 | 0x2029 | 0x202f | 0x205f | 0x3000 | 0xfeff ->
      true
  | n -> n >= 0x2000 && n <= 0x200a

let sub text start len =
  if start < 0 || len < 0 || start > text.length - len then
    invalid_arg "Utf16.sub";
  if len = 0 then empty
  else if len = text.length then text
  else view text.packed ~start:(text.start + (start * 2)) ~length:len

let equal left right =
  let rec loop index =
    index = left.length
    || (unit_at left index = unit_at right index && loop (index + 1))
  in
  left == right
  || left.length = right.length
     &&
     if is_full left && is_full right then String.equal left.packed right.packed
     else loop 0

let index_of ?(from = 0) text ~needle =
  if from < 0 || from > text.length then invalid_arg "Utf16.index_of";
  let needle_length = needle.length in
  let last = text.length - needle_length in
  if from > last then None
  else if needle_length = 0 then Some from
  else if needle_length <= 16 then
    (* Avoid a scratch table for short searches. *)
    let rec matches start offset =
      offset = needle_length
      || (unit_at text (start + offset) = unit_at needle offset
          && matches start (offset + 1))
    in
    let rec search start =
      if start > last then None
      else if matches start 0 then Some start
      else search (start + 1)
    in
    search from
  else
    (* Knuth-Morris-Pratt keeps the longest matched prefix on a mismatch,
       so searches with long overlapping prefixes never rescan the input. *)
    let fallback = Array.make needle_length 0 in
    let rec advance matched unit =
      if unit_at needle matched = unit then matched + 1
      else if matched = 0 then 0
      else advance fallback.(matched - 1) unit
    in
    for index = 1 to needle_length - 1 do
      fallback.(index) <- advance fallback.(index - 1) (unit_at needle index)
    done;
    let rec find index matched =
      if index = text.length then None
      else
        let matched = advance matched (unit_at text index) in
        if matched = needle_length then Some (index + 1 - needle_length)
        else find (index + 1) matched
    in
    find from 0

let max_length = Sys.max_string_length / 2

let compact text =
  if is_full text then text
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
let code_point_size code = if code < 0x10000 then 1 else 2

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
  (* UTF-8 never expands beyond two UTF-16 bytes per input byte, and ASCII —
     the bulk of source text — exactly fills this allocation. Decoding directly
     into final packed storage avoids both the input copy and Buffer growth
     copies that dominate large-document startup. *)
  let length = String.length input in
  if length > max_length then invalid_arg "Utf16.of_utf8";
  let packed = Bytes.create (length * 2) in
  let write unit_index value = Bytes.set_uint16_le packed (unit_index * 2) value in
  let rec loop byte_offset unit_index =
    if byte_offset = length then Ok (byte_offset, unit_index)
    else
      let lead = Char.code (String.unsafe_get input byte_offset) in
      if lead < 0x80 then (
        write unit_index lead;
        loop (byte_offset + 1) (unit_index + 1))
      else
        let decoded = String.get_utf_8_uchar input byte_offset in
        if not (Uchar.utf_decode_is_valid decoded) then
          Error (Malformed_utf8 { byte_offset })
        else
          let code = Uchar.to_int (Uchar.utf_decode_uchar decoded) in
          if code <= 0xffff then (
            write unit_index code;
            loop (byte_offset + Uchar.utf_decode_length decoded) (unit_index + 1))
          else (
            let offset = Int32.(sub (of_int code) 0x10000l) in
            let high = Int32.(to_int (shift_right offset 10)) + 0xd800 in
            let low = Int32.(to_int (logand offset 0x3ffl)) + 0xdc00 in
            write unit_index high;
            write (unit_index + 1) low;
            loop (byte_offset + Uchar.utf_decode_length decoded) (unit_index + 2))
  in
  match loop 0 0 with
  | Error _ as error -> error
  | Ok (_, units) ->
      let bytes = units * 2 in
      if bytes = Bytes.length packed then Ok (of_packed (Bytes.unsafe_to_string packed))
      else
        let exact = Bytes.create bytes in
        Bytes.blit packed 0 exact 0 bytes;
        Ok (of_packed (Bytes.unsafe_to_string exact))


let of_utf8_lines input =
  (* Decode the complete input into one packed backing allocation and expose
     each physical line as a view. Lines exactly partition that backing, so no
     memory is retained beyond the decoded document itself; edit operations
     still compact partial slices when they create independently owned lines. *)
  let length = String.length input in
  if length > max_length then invalid_arg "Utf16.of_utf8_lines";
  let packed = Bytes.create (max 1 (length * 2)) in
  let write unit_index value = Bytes.set_uint16_le packed (unit_index * 2) value in
  let finish_line line_start unit_index spans =
    (line_start, unit_index - line_start) :: spans
  in
  let rec loop byte_offset unit_index line_start spans =
    if byte_offset = length then
      let spans =
        if byte_offset = 0 then [ (0, 0) ]
        else if line_start = unit_index then spans
        else finish_line line_start unit_index spans
      in
      Ok (unit_index, List.rev spans)
    else
      let lead = Char.code (String.unsafe_get input byte_offset) in
      if lead < 0x80 then
        if lead = 0x0a then
          let spans = finish_line line_start unit_index spans in
          if byte_offset + 1 = length then
            Ok (unit_index + 1, List.rev ((unit_index, 0) :: spans))
          else
            loop (byte_offset + 1) (unit_index + 1) (unit_index + 1) spans
        else if lead = 0x0d then
          let spans = finish_line line_start unit_index spans in
          let next =
            if byte_offset + 1 < length
               && Char.code (String.unsafe_get input (byte_offset + 1)) = 0x0a
            then byte_offset + 2
            else byte_offset + 1
          in
          let newline_units = if next = byte_offset + 2 then 2 else 1 in
          let unit_index = unit_index + newline_units in
          if next = length then
            Ok (unit_index, List.rev ((unit_index, 0) :: spans))
          else loop next unit_index unit_index spans
        else (
          let packed_offset = unit_index * 2 in
          Bytes.unsafe_set packed packed_offset (Char.unsafe_chr lead);
          Bytes.unsafe_set packed (packed_offset + 1) '\000';
          loop (byte_offset + 1) (unit_index + 1) line_start spans)
      else
        let decoded = String.get_utf_8_uchar input byte_offset in
        if not (Uchar.utf_decode_is_valid decoded) then
          Error (Malformed_utf8 { byte_offset })
        else
          let code = Uchar.to_int (Uchar.utf_decode_uchar decoded) in
          if code <= 0xffff then (
            write unit_index code;
            loop (byte_offset + Uchar.utf_decode_length decoded)
              (unit_index + 1) line_start spans)
          else (
            let offset = Int32.(sub (of_int code) 0x10000l) in
            let high = Int32.(to_int (shift_right offset 10)) + 0xd800 in
            let low = Int32.(to_int (logand offset 0x3ffl)) + 0xdc00 in
            write unit_index high;
            write (unit_index + 1) low;
            loop (byte_offset + Uchar.utf_decode_length decoded)
              (unit_index + 2) line_start spans)
  in
  match loop 0 0 0 [] with
  | Error _ as error -> error
  | Ok (units, spans) ->
      let backing_bytes = units * 2 in
      let backing =
        if backing_bytes = Bytes.length packed then Bytes.unsafe_to_string packed
        else Bytes.sub_string packed 0 backing_bytes
      in
      Ok
        (List.map
           (fun (start, count) ->
             view backing ~start:(start * 2) ~length:count)
           spans)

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
