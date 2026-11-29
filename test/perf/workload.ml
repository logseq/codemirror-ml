let limit = 16_777_216

let generator seed =
  let state = ref (seed land (limit - 1)) in
  fun bound ->
    (* The intermediate fits a signed OCaml int even on a 32-bit runtime. *)
    state := ((!state * 61) + 1_048_573) land (limit - 1);
    int_of_float (float_of_int !state /. float_of_int limit *. float_of_int bound)

let document ~seed ~line_width ~units =
  if units < 0 || line_width <= 0 then invalid_arg "Workload.document";
  let next = generator seed in
  let marker = "let codemirror = " in
  let alphabet = "abcdefghijklmnopqrstuvwxyz0123456789 " in
  String.init units (fun index ->
      let column = index mod line_width in
      if column = line_width - 1 then '\n'
      else if column < String.length marker then marker.[column]
      else alphabet.[next (String.length alphabet)])

type span = { from : int; to_ : int }

let spans ~seed ~count ~length ~max_width =
  if count < 0 || length < 0 || length >= max_int || max_width < 0 then
    invalid_arg "Workload.spans";
  let next = generator seed in
  Array.init count (fun _ ->
      let from = next (length + 1) in
      let width = next (min max_width (length - from) + 1) in
      { from; to_ = from + width })
