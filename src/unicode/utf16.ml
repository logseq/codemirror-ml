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
let is_full text =
  match text.backing with
  | Utf16 packed -> text.length * 2 = String.length packed
  | Ascii packed -> text.length = String.length packed

let sub_view text start length =
  match text.backing with
  | Utf16 packed -> view packed ~start:(text.start + start) ~length
  | Ascii packed -> view_ascii packed ~start:(text.start + start) ~length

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
  else sub_view text start len

let equal left right =
  let rec loop index =
    index = left.length
    || (unit_at left index = unit_at right index && loop (index + 1))
  in
  left == right
  || left.length = right.length
     &&
     if is_full left && is_full right then
       match left.backing, right.backing with
       | Utf16 left, Utf16 right | Ascii left, Ascii right -> String.equal left right
       | _ -> loop 0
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

let write_unit packed index value = Bytes.set_uint16_le packed (index * 2) value

let copy_to_utf16 packed offset text =
  match text.backing with
  | Utf16 source ->
      Bytes.blit_string source (text.start * 2) packed offset (text.length * 2)
  | Ascii source ->
      for index = 0 to text.length - 1 do
        write_unit packed ((offset / 2) + index)
          (Char.code (String.unsafe_get source (text.start + index)))
      done

let compact text =
  match text.backing with
  | (Utf16 _ | Ascii _) when is_full text -> text
  | _ ->
      let length = text.length * 2 in
      let packed = Bytes.create length in
      copy_to_utf16 packed 0 text;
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
        copy_to_utf16 packed offset text;
        offset + (text.length * 2)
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
  (* ASCII lines are immutable views into the original UTF-8 input: one byte
     is exactly one UTF-16 code unit for ASCII. Only lines containing multibyte
     scalar values pay for packed UTF-16 decoding. This keeps large source
     documents proportional to their original storage rather than expanding
     them wholesale on open. *)
  let length = String.length input in
  if length > max_length then invalid_arg "Utf16.of_utf8_lines";
  let decode_mixed_line start stop =
    let byte_count = stop - start in
    let packed = Bytes.create (byte_count * 2) in
    let write unit_index value = Bytes.set_uint16_le packed (unit_index * 2) value in
    let rec loop byte_offset unit_index =
      if byte_offset = stop then Ok unit_index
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
              loop (byte_offset + Uchar.utf_decode_length decoded)
                (unit_index + 1))
            else (
              let offset = Int32.(sub (of_int code) 0x10000l) in
              let high = Int32.(to_int (shift_right offset 10)) + 0xd800 in
              let low = Int32.(to_int (logand offset 0x3ffl)) + 0xdc00 in
              write unit_index high;
              write (unit_index + 1) low;
              loop (byte_offset + Uchar.utf_decode_length decoded)
                (unit_index + 2))
    in
    match loop start 0 with
    | Error _ as error -> error
    | Ok units ->
        let bytes = units * 2 in
        if bytes = Bytes.length packed then
          Ok (of_packed (Bytes.unsafe_to_string packed))
        else
          let exact = Bytes.create bytes in
          Bytes.blit packed 0 exact 0 bytes;
          Ok (of_packed (Bytes.unsafe_to_string exact))
  in
  let scan_line start =
    let rec scan index nonascii =
      if index = length then (index, nonascii)
      else
        let code = Char.code (String.unsafe_get input index) in
        if code = 0x0a || code = 0x0d then (index, nonascii)
        else scan (index + 1) (nonascii || code >= 0x80)
    in
    scan start false
  in
  let ascii_backing = Ascii input in
  let decode_line start stop nonascii =
    if stop = start then Ok empty
    else if nonascii then decode_mixed_line start stop
    else Ok (view_ascii_backing ascii_backing ~start ~length:(stop - start))
  in
  let rec lines start acc =
    if start = length then
      if acc = [] then Ok [ empty ] else Ok (List.rev acc)
    else
      let stop, nonascii = scan_line start in
      match decode_line start stop nonascii with
      | Error _ as error -> error
      | Ok line ->
          let terminated = stop < length in
          let next =
            if terminated && input.[stop] = '\r'
               && stop + 1 < length && input.[stop + 1] = '\n'
            then stop + 2
            else min length (stop + 1)
          in
          let acc = line :: acc in
          if next = length then
            if terminated then Ok (List.rev (empty :: acc)) else Ok (List.rev acc)
          else lines next acc
  in
  lines 0 []

let utf8_size code =
  if code < 0x80 then 1
  else if code < 0x800 then 2
  else if code < 0x10000 then 3
  else 4

let utf8_length text =
  match text.backing with
  | Ascii _ -> Ok text.length
  | Utf16 _ ->
      let rec loop index total =
        if index = text.length then Ok total
        else
          let code = point_at text index in
          if is_high code || is_low code then
            Error (Unpaired_surrogate { index; code_unit = code })
          else loop (index + code_point_size code) (total + utf8_size code)
      in
      loop 0 0

let write_utf8 bytes offset text =
  match text.backing with
  | Ascii packed ->
      Bytes.blit_string packed text.start bytes offset text.length;
      Ok (offset + text.length)
  | Utf16 _ ->
      let write pos byte = Bytes.unsafe_set bytes pos (Char.unsafe_chr byte) in
      let rec loop index offset =
        if index = text.length then Ok offset
        else
          let code = point_at text index in
          if is_high code || is_low code then
            Error (Unpaired_surrogate { index; code_unit = code })
          else
            let offset =
              if code < 0x80 then (
                write offset code;
                offset + 1)
              else if code < 0x800 then (
                write offset (0xc0 lor (code lsr 6));
                write (offset + 1) (0x80 lor (code land 0x3f));
                offset + 2)
              else if code < 0x10000 then (
                write offset (0xe0 lor (code lsr 12));
                write (offset + 1) (0x80 lor ((code lsr 6) land 0x3f));
                write (offset + 2) (0x80 lor (code land 0x3f));
                offset + 3)
              else (
                write offset (0xf0 lor (code lsr 18));
                write (offset + 1) (0x80 lor ((code lsr 12) land 0x3f));
                write (offset + 2) (0x80 lor ((code lsr 6) land 0x3f));
                write (offset + 3) (0x80 lor (code land 0x3f));
                offset + 4)
            in
            loop (index + code_point_size code) offset
      in
      loop 0 offset

let to_utf8 text =
  match text.backing with
  | Ascii packed ->
      if text.length = String.length packed then Ok packed
      else Ok (String.sub packed text.start text.length)
  | Utf16 _ ->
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
