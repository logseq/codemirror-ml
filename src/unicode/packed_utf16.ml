type indicator_run = { first : int; last : int }

type backing =
  | Utf16 of string
  | Ascii of string

type t = {
  backing : backing;
  start : int;
  length : int;
  indicator_run : indicator_run option Atomic.t;
}

let make backing ~start ~length =
  { backing; start; length; indicator_run = Atomic.make None }

let ascii_indicator_run = Atomic.make None

let make_ascii backing ~start ~length =
  (* ASCII storage cannot contain regional indicators, so the grapheme cache
     is never populated and can be shared across all zero-copy line views. *)
  { backing; start; length; indicator_run = ascii_indicator_run }

let view packed ~start ~length = make (Utf16 packed) ~start ~length
let view_ascii packed ~start ~length = make_ascii (Ascii packed) ~start ~length
let view_ascii_backing backing ~start ~length = make_ascii backing ~start ~length

let unit_at text index =
  match text.backing with
  | Utf16 packed ->
      let offset = (text.start + index) * 2 in
      String.get_uint8 packed offset
      lor (String.get_uint8 packed (offset + 1) lsl 8)
  | Ascii packed -> String.get_uint8 packed (text.start + index)

let is_high code = code >= 0xd800 && code < 0xdc00
let is_low code = code >= 0xdc00 && code < 0xe000

let point_at text index =
  let high = unit_at text index in
  if is_high high && index + 1 < text.length then
    let low = unit_at text (index + 1) in
    if is_low low then 0x10000 + ((high - 0xd800) lsl 10) + (low - 0xdc00)
    else high
  else high
