let add buffer code =
  if code < 0x10000 then Buffer.add_uint16_le buffer code
  else
    let code = code - 0x10000 in
    Buffer.add_uint16_le buffer (0xd800 + (code lsr 10));
    Buffer.add_uint16_le buffer (0xdc00 + (code land 0x3ff))

let add_prefix buffer (text : Packed_utf16.t) ~length =
  for index = 0 to length - 1 do
    Buffer.add_uint16_le buffer (Packed_utf16.unit_at text index)
  done

let contents buffer =
  let packed = Buffer.contents buffer in
  Packed_utf16.view packed ~start:0 ~length:(String.length packed / 2)
