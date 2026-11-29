(* Tables from CodeMirror view 6.44.2, src/bidi.ts (MIT, Marijn Haverbeke
   and contributors). Input values are UTF-16 code units. *)

type char_type = L | R | AL | EN | AN | ET | CS | NI | NSM

let decode =
  let types = [| L; R; AL; EN; AN; NI; ET; CS; NI; NSM |] in
  fun encoded ->
    Array.init (String.length encoded) (fun i ->
        types.(Char.code encoded.[i] - Char.code '0'))

let low_types =
  decode
    "88888888888888888888888888888888888666888888787833333333337888888000000000000000000000000008888880000000000000000000000000088888888888888888888888888888888888887866668888088888663380888308888800000000000000000000000800000000000000000000000000000008"

let arabic_types =
  decode
    "4444448826627288999999999992222222222222222222222222222222222222222222222229999999999999999999994444444444644222822222222222222222222222222222222222222222222222222222222222222222222222222222222222222222222222222222999999949999999229989999223333333333"

let classify unit =
  if unit <= 0xf7 then low_types.(unit)
  else if 0x590 <= unit && unit <= 0x5f4 then R
  else if 0x600 <= unit && unit <= 0x6f9 then arabic_types.(unit - 0x600)
  else if 0x6ee <= unit && unit <= 0x8ac then AL
  else if 0x2000 <= unit && unit <= 0x200c then NI
  else if 0xfb50 <= unit && unit <= 0xfdff then AL
  else L

let may_be_bidi unit =
  (0x590 <= unit && unit <= 0x5f4)
  || (0x600 <= unit && unit <= 0x8ac)
  || (0xfb50 <= unit && unit <= 0xfdff)
