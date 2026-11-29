type t = { read : int -> int; offset : int; length : int }
type span = { from : int; to_ : int }

let of_view ~length ~get =
  if length < 0 then invalid_arg "Search_text.of_view";
  { read = get; offset = 0; length }

let of_array units = of_view ~length:(Array.length units) ~get:(Array.get units)
let empty = of_array [||]
let length text = text.length

let get text index =
  if index < 0 || index >= text.length then invalid_arg "Search_text.get";
  text.read (text.offset + index)

let slice text ~from ~to_ =
  if from < 0 || to_ < from || to_ > text.length then
    invalid_arg "Search_text.slice";
  { text with offset = text.offset + from; length = to_ - from }

let of_code_units units =
  Array.iter
    (fun unit ->
      if unit < 0 || unit > 0xFFFF then invalid_arg "Search_text.of_code_units")
    units;
  of_array (Array.copy units)

let to_code_units text = Array.init text.length (get text)

let concat = function
  | [] -> empty
  | [ text ] -> text
  | texts -> of_array (Array.concat (List.map to_code_units texts))

let equal left right =
  let rec loop index =
    index = left.length || (get left index = get right index && loop (index + 1))
  in
  left == right || (left.length = right.length && loop 0)
