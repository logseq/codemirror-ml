(* Ported from @lezer/lr 1.4.13, decode.ts. See LICENSE. *)
let decode width write encoded =
  let length = String.length encoded in
  let pos = ref 0 in
  let invalid () = invalid_arg "Invalid Lezer LR table encoding" in
  let rec read value =
    if !pos = length then invalid ();
    let code = String.get_uint8 encoded !pos in
    incr pos;
    if code = 126 then (
      if Int64.compare value 0L <> 0 then invalid ();
      65535L)
    else (
      if code < 32 || code > 125 || code = 34 || code = 92 then invalid ();
      let digit =
        code - 32 - (if code > 34 then 1 else 0) - if code > 92 then 1 else 0
      in
      let last = digit >= 46 in
      let digit = if last then digit - 46 else digit in
      if digit >= 46 then invalid ();
      let value = Int64.add value (Int64.of_int digit) in
      if Int64.compare value 0xffff_ffffL > 0 then invalid ();
      if last then value else read (Int64.mul value 46L))
  in
  let count = read 0L in
  (* Each value occupies at least one source byte. *)
  if count > Int64.of_int (length - !pos) then invalid ();
  let count = Int64.to_int count in
  let values = Bytes.create (width * count) in
  for i = 0 to count - 1 do
    write values (width * i) (read 0L)
  done;
  if !pos <> length then invalid ();
  values

let u16 =
  decode 2 (fun values offset word ->
      if word > 65535L then
        invalid_arg "Lezer LR 16-bit table value out of range";
      Bytes.set_uint16_le values offset (Int64.to_int word))

let u32 =
  decode 4 (fun values offset word ->
      Bytes.set_int32_le values offset (Int64.to_int32 word))
