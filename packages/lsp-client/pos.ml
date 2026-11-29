(* Port of @codemirror/lsp-client 6.3.1, src/pos.ts, at
   dbb03b05afd3f7f356dc88c3dc5fbfe81a9a3eed in
   https://code.haverbeke.berlin/codemirror/lsp-client.git.
   Copyright (C) 2025 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   Released under the MIT license. See LICENSE. *)

type t = { line : int; character : int }

type 'doc document = {
  lines : 'doc -> int;
  line_at : 'doc -> int -> (int * int) option;
  line : 'doc -> int -> (int * int) option;
}

let to_position index doc offset =
  match index.line_at doc offset with
  | None -> None
  | Some (line, start) -> Some { line; character = offset - start }

let from_position index doc (pos : t) =
  match index.line doc pos.line with
  | Some (start, _) when pos.character <= max_int - start ->
      Some (start + pos.character)
  | _ -> None

let from_position_checked index doc (pos : t) =
  if pos.line < 0 || pos.line >= index.lines doc then None
  else
    match index.line doc pos.line with
    | Some (start, length) when pos.character >= 0 && pos.character <= length ->
        Some (start + pos.character)
    | _ -> None

module Snapshot = struct
  type t = { units : int array; line_starts : int array }

  let lf = 0x0a
  let length snapshot = Array.length snapshot.units
  let lines snapshot = Array.length snapshot.line_starts

  let index_units units =
    let count =
      Array.fold_left
        (fun count unit -> if unit = lf then count + 1 else count)
        1 units
    in
    let line_starts = Array.make count 0 in
    let line = ref 0 in
    Array.iteri
      (fun offset unit ->
        if unit = lf then (
          incr line;
          line_starts.(!line) <- offset + 1))
      units;
    { units; line_starts }

  let of_utf16 units =
    let units = Array.copy units in
    match Array.find_index (fun unit -> unit < 0 || unit > 0xffff) units with
    | Some i -> Error (Printf.sprintf "Invalid UTF-16 code unit at index %d" i)
    | None -> Ok (index_units units)

  let of_utf8 text =
    (* Convert the byte string once, including on Melange. *)
    let bytes = Bytes.of_string text in
    let byte_count = Bytes.length bytes in
    let units = Array.make byte_count 0 in
    let rec decode byte unit_offset =
      if byte = byte_count then
        let units =
          if unit_offset = byte_count then units
          else Array.sub units 0 unit_offset
        in
        Ok (index_units units)
      else
        let decoded = Bytes.get_utf_8_uchar bytes byte in
        if not (Uchar.utf_decode_is_valid decoded) then
          Error (Printf.sprintf "Invalid UTF-8 at byte %d" byte)
        else
          let scalar = Uchar.to_int (Uchar.utf_decode_uchar decoded) in
          let next = byte + Uchar.utf_decode_length decoded in
          if scalar <= 0xffff then (
            units.(unit_offset) <- scalar;
            decode next (unit_offset + 1))
          else
            let scalar = scalar - 0x10000 in
            units.(unit_offset) <- 0xd800 lor (scalar lsr 10);
            units.(unit_offset + 1) <- 0xdc00 lor (scalar land 0x3ff);
            decode next (unit_offset + 2)
    in
    decode 0 0

  (* Find the last line start at or before the offset. *)
  let rec find_line starts offset low high =
    if high - low = 1 then low
    else
      let mid = low + ((high - low) / 2) in
      if starts.(mid) <= offset then find_line starts offset mid high
      else find_line starts offset low mid

  let line_at snapshot offset =
    if offset < 0 || offset > length snapshot then None
    else
      let number = find_line snapshot.line_starts offset 0 (lines snapshot) in
      Some (number, snapshot.line_starts.(number))

  let line snapshot number =
    if number < 0 || number >= lines snapshot then None
    else
      let start = snapshot.line_starts.(number) in
      let stop =
        if number + 1 = lines snapshot then length snapshot
        else snapshot.line_starts.(number + 1) - 1
      in
      Some (start, stop - start)

  let document = { lines; line_at; line }
end
