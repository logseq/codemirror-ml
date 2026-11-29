(* Ported from CodeMirror's state/src/charcategory.ts (MIT, Marijn Haverbeke and contributors). *)

type t = Word | Space | Other
module Code_units = Set.Make (Int)

(* ECMAScript WhiteSpace and LineTerminator code points. *)
let is_space = function
  | 0x0020 | 0x00A0 | 0x1680 | 0x2028 | 0x2029 | 0x202F
  | 0x205F | 0x3000 | 0xFEFF -> true
  | code -> (0x0009 <= code && code <= 0x000D) || (0x2000 <= code && code <= 0x200A)

let is_word code =
  let boundaries = Word_character_data.boundaries in
  let rec first_after lo hi =
    if lo = hi then lo
    else
      let mid = (lo + hi) / 2 in
      if boundaries.(mid) <= code then first_after (mid + 1) hi else first_after lo mid
  in
  first_after 0 (Array.length boundaries) mod 2 = 1

let categorizer ~word_chars =
  let length = Utf16.length word_chars in
  let rec collect index units =
    if index = length then units
    else collect (index + 1) (Code_units.add (Utf16.get word_chars index) units)
  in
  let extra_units = collect 0 Code_units.empty in
  let is_extra_word_unit code = Code_units.mem code extra_units in
  fun text ->
    let rec classify index only_space contains_extra =
      match Utf16.code_point_at text index with
      | None -> if only_space then Space else if contains_extra then Word else Other
      | Some code ->
          if is_word code then Word
          else
            let step = Utf16.code_point_size code in
            let contains_extra =
              contains_extra || is_extra_word_unit (Utf16.get text index)
              || (step = 2 && is_extra_word_unit (Utf16.get text (index + 1)))
            in
            classify (index + step) (only_space && is_space code) contains_extra
    in
    classify 0 true false
