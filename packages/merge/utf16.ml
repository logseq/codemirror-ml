type t = { units : int array; start : int; length : int }

let of_units units =
  if Array.exists (fun unit -> unit < 0 || unit > 0xffff) units then
    invalid_arg "Utf16.of_units: invalid code unit";
  { units = Array.copy units; start = 0; length = Array.length units }

let of_utf8 text =
  let byte_length = String.length text in
  let units = Array.make byte_length 0 in
  let rec decode byte count =
    if byte = byte_length then { units; start = 0; length = count }
    else
      let decoded = String.get_utf_8_uchar text byte in
      if not (Uchar.utf_decode_is_valid decoded) then
        invalid_arg "Utf16.of_utf8: invalid UTF-8";
      let scalar = Uchar.to_int (Uchar.utf_decode_uchar decoded) in
      let next = byte + Uchar.utf_decode_length decoded in
      if scalar < 0x10000 then (
        units.(count) <- scalar;
        decode next (count + 1))
      else
        let supplementary = scalar - 0x10000 in
        units.(count) <- 0xd800 + (supplementary lsr 10);
        units.(count + 1) <- 0xdc00 + (supplementary land 0x3ff);
        decode next (count + 2)
  in
  decode 0 0

let length text = text.length

let get text index =
  if index < 0 || index >= text.length then
    invalid_arg "Utf16.get: invalid index";
  text.units.(text.start + index)

let sub text ~start ~length =
  if start < 0 || length < 0 || start > text.length - length then
    invalid_arg "Utf16.sub: invalid range";
  { text with start = text.start + start; length }

let to_units text = Array.sub text.units text.start text.length
