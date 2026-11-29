type indicator_run = { first : int; last : int }

type t = {
  packed : string;
  start : int;
  length : int;
  indicator_run : indicator_run option Atomic.t;
}

let view packed ~start ~length =
  { packed; start; length; indicator_run = Atomic.make None }

let unit_at text index =
  (* Melange's String.get_uint16_le copies the source to bytes before reading. *)
  let offset = text.start + (index * 2) in
  String.get_uint8 text.packed offset
  lor (String.get_uint8 text.packed (offset + 1) lsl 8)

let is_high code = code >= 0xd800 && code < 0xdc00
let is_low code = code >= 0xdc00 && code < 0xe000

let point_at text index =
  let high = unit_at text index in
  if is_high high && index + 1 < text.length then
    let low = unit_at text (index + 1) in
    if is_low low then 0x10000 + ((high - 0xd800) lsl 10) + (low - 0xdc00)
    else high
  else high
