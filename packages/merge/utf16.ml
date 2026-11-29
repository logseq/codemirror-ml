module State_utf16 = Codemirror_ml_state.Utf16

type t = State_utf16.t

let of_units units =
  match State_utf16.of_code_units_result units with
  | Ok text -> text
  | Error _ -> invalid_arg "Utf16.of_units: invalid code unit"

let of_utf8 text =
  match State_utf16.of_utf8_result text with
  | Ok text -> text
  | Error _ -> invalid_arg "Utf16.of_utf8: invalid UTF-8"

let length = State_utf16.length
let get = State_utf16.get
let sub text ~start ~length = State_utf16.sub text start length
let to_units = State_utf16.to_code_units
