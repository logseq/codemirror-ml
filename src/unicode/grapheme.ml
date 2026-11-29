(* Ported from @marijn/find-cluster-break 1.0.4, src/index.js
   (098961685c964055851434a40cbffb815057cc06). See LICENSE.upstream. *)

let is_extending_char = Cluster_extend.mem
let is_regional_indicator code = code >= 0x1f1e6 && code <= 0x1f1ff
let zwj = 0x200d

let point_at text index =
  match Utf16.code_point_at text index with
  | Some code -> code
  (* An out-of-bounds JavaScript charCodeAt gives NaN, classified as neither an
     extender nor a joiner nor an indicator, and taking the two-unit branch. *)
  | None -> 0x110000

let next_cluster_break text ~include_extending pos =
  let length = Utf16.length text in
  let rec preceding_indicators index count =
    if index >= 0 && is_regional_indicator (point_at text index) then
      preceding_indicators (index - 2) (count + 1)
    else count
  in
  let rec advance prev pos =
    if pos >= length then pos
    else
      let next = point_at text pos in
      if
        prev = zwj || next = zwj || (include_extending && is_extending_char next)
      then advance next (pos + Utf16.code_point_size next)
      else if
        is_regional_indicator next && preceding_indicators (pos - 2) 0 mod 2 = 1
      then advance prev (pos + 2)
      else pos
  in
  if pos = length then pos
  else
    (* Beginning at a pair's low half still traverses the whole code point. *)
    let start =
      if pos > 0 && pos < length then
        let unit = Utf16.get text pos in
        if unit >= 0xdc00 && unit < 0xe000 then
          let preceding = Utf16.get text (pos - 1) in
          if preceding >= 0xd800 && preceding < 0xdc00 then pos - 1 else pos
        else pos
      else pos
    in
    let first = point_at text start in
    if start > max_int - Utf16.code_point_size first then
      invalid_arg "Grapheme.find_cluster_break: overflow";
    advance first (start + Utf16.code_point_size first)

let find_cluster_break ?(forward = true) ?(include_extending = true) text pos =
  if forward then next_cluster_break text ~include_extending pos
  else
    let length = Utf16.length text in
    let rec previous pos =
      if pos <= 1 then 0
      else
        let found = next_cluster_break text ~include_extending (pos - 2) in
        if found < pos then found else previous (pos - 1)
    in
    if pos > length then length else previous pos
