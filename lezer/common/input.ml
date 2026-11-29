module Text = struct
  module Utf16 = Codemirror_unicode.Utf16

  type t = Utf16.t

  let empty = Utf16.empty
  let length = Utf16.length
  let get = Utf16.get

  let slice text ~from ~to_ =
    let length = length text in
    let clamp pos = if pos < 0 then max (length + pos) 0 else min pos length in
    let from = clamp from and to_ = clamp to_ in
    if from >= to_ then empty else Utf16.sub text from (to_ - from)

  let of_code_units units =
    match Utf16.of_code_units units with
    | Ok text -> text
    | Error _ -> invalid_arg "Input.Text.of_code_units: invalid code unit"

  let to_code_units = Utf16.to_code_units
  let is_high_surrogate code = code >= 0xd800 && code <= 0xdbff
  let is_low_surrogate code = code >= 0xdc00 && code <= 0xdfff

  let of_wtf8 bytes =
    let invalid () = invalid_arg "Input.Text.of_wtf8: invalid byte sequence" in
    let length = String.length bytes in
    let units = Buffer.create length in
    let add unit =
      Buffer.add_char units (Char.chr (unit land 0xff));
      Buffer.add_char units (Char.chr (unit lsr 8))
    in
    let continuation pos =
      if pos >= length then invalid ();
      let byte = Char.code bytes.[pos] in
      if byte land 0xc0 <> 0x80 then invalid ();
      byte land 0x3f
    in
    let rec loop pos =
      if pos < length then (
        let byte = Char.code bytes.[pos] in
        if byte < 0x80 then (
          add byte;
          loop (pos + 1))
        else
          let count, first, minimum =
            if byte >= 0xc2 && byte <= 0xdf then (2, byte land 0x1f, 0x80)
            else if byte >= 0xe0 && byte <= 0xef then (3, byte land 0xf, 0x800)
            else if byte >= 0xf0 && byte <= 0xf4 then (4, byte land 0x7, 0x10000)
            else invalid ()
          in
          let code = ref first in
          for i = 1 to count - 1 do
            code := (!code lsl 6) lor continuation (pos + i)
          done;
          let code = !code in
          if code < minimum || code > 0x10ffff then invalid ();
          (if code < 0x10000 then add code
           else
             let scalar = code - 0x10000 in
             add (0xd800 lor (scalar lsr 10));
             add (0xdc00 lor (scalar land 0x3ff)));
          loop (pos + count))
    in
    loop 0;
    match
      Utf16.init
        (Buffer.length units / 2)
        (fun index ->
          let index = index * 2 in
          Char.code (Buffer.nth units index)
          lor (Char.code (Buffer.nth units (index + 1)) lsl 8))
    with
    | Ok text -> text
    | Error _ -> invalid ()

  let of_utf8 bytes =
    match Utf16.of_utf8 bytes with
    | Ok text -> text
    | Error _ -> invalid_arg "Input.Text.of_utf8: invalid byte sequence"

  let to_wtf8 text =
    let length = length text in
    let bytes = Buffer.create length in
    let add byte = Buffer.add_char bytes (Char.chr byte) in
    let continuation code shift = add (0x80 lor ((code lsr shift) land 0x3f)) in
    let encode code =
      if code < 0x80 then add code
      else if code < 0x800 then (
        add (0xc0 lor (code lsr 6));
        continuation code 0)
      else if code < 0x10000 then (
        add (0xe0 lor (code lsr 12));
        continuation code 6;
        continuation code 0)
      else (
        add (0xf0 lor (code lsr 18));
        continuation code 12;
        continuation code 6;
        continuation code 0)
    in
    let rec loop pos =
      if pos < length then
        let unit = get text pos in
        let next = pos + 1 in
        if is_high_surrogate unit && next < length then
          let low = get text next in
          if is_low_surrogate low then (
            encode (0x10000 + ((unit - 0xd800) lsl 10) + (low - 0xdc00));
            loop (next + 1))
          else (
            encode unit;
            loop next)
        else (
          encode unit;
          loop next)
    in
    loop 0;
    Buffer.contents bytes
end

type t = {
  length : int;
  line_chunks : bool;
  chunk : from:int -> Text.t;
  read : from:int -> to_:int -> Text.t;
}

let create ~length ~line_chunks ~chunk ~read =
  { length; line_chunks; chunk; read }

let of_text text =
  let length = Text.length text in
  let read = Text.slice text in
  create ~length ~line_chunks:false
    ~chunk:(fun ~from -> read ~from ~to_:length)
    ~read

let length input = input.length
let line_chunks input = input.line_chunks
let chunk input ~from = input.chunk ~from
let read input ~from ~to_ = input.read ~from ~to_
