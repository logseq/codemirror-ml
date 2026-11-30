module Shared = Codemirror_unicode.Utf16

type t = Shared.t

let empty = Shared.empty
let of_utf8_result = Shared.of_utf8
let of_utf8_lines_result = Shared.of_utf8_lines
let to_utf8_result = Shared.to_utf8
let utf8_length_result = Shared.utf8_length
let write_utf8_result = Shared.write_utf8
let of_code_units_result = Shared.of_code_units

let get_or_raise operation = function
  | Ok value -> value
  | Error _ -> invalid_arg ("Utf16." ^ operation)

let of_utf8 input = get_or_raise "of_utf8" (Shared.of_utf8 input)
let to_utf8 input = get_or_raise "to_utf8" (Shared.to_utf8 input)
let of_code_units input = get_or_raise "of_code_units" (Shared.of_code_units input)
let to_code_units = Shared.to_code_units
let get = Shared.get
let length = Shared.length
let sub = Shared.sub
let compact = Shared.compact
let append = Shared.append
let concat = Shared.concat
let equal = Shared.equal
let code_point_at = Shared.code_point_at
let from_code_point = Shared.from_code_point
let code_point_size = Shared.code_point_size
