(* Port of src/filter.ts from CodeMirror autocomplete 6.20.4, commit
   5e4c57ab8d0bfd0a8428c6c129741f4a47faa8fc.
   MIT License

   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others

   Permission is hereby granted, free of charge, to any person obtaining a copy
   of this software and associated documentation files (the "Software"), to deal
   in the Software without restriction, including without limitation the rights
   to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
   copies of the Software, and to permit persons to whom the Software is
   furnished to do so, subject to the following conditions:

   The above copyright notice and this permission notice shall be included in
   all copies or substantial portions of the Software.

   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
   FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
   THE SOFTWARE. *)

type span = int * int
type matched = { score : int; spans : span list }

type unicode = {
  lowercase : int array -> int array;
  uppercase : int array -> int array;
}

type fuzzy_pattern = {
  unicode : unicode;
  pattern : int array;
  chars : int array;
  folded_points : int array;
  astral : bool;
  prefix_links : int array;
  any : int array;
  by_word : int array;
  mutable has_by_word_positions : bool;
}

type t =
  | Strict of { unicode : unicode; pattern : int array; folded : int array }
  | Fuzzy of fuzzy_pattern

let gap = -1100
let not_start = -700
let case_fold = -200
let by_word_penalty = -100
let not_full = -100

let equal_units left right =
  let length = Array.length left in
  let rec equal_from i =
    i = length || (Int.equal left.(i) right.(i) && equal_from (i + 1))
  in
  length = Array.length right && equal_from 0

let code_point_at units i =
  let high = units.(i) in
  if high >= 0xd800 && high < 0xdc00 && i + 1 < Array.length units then
    let low = units.(i + 1) in
    if low >= 0xdc00 && low < 0xe000 then
      0x10000 + ((high - 0xd800) lsl 10) + (low - 0xdc00)
    else high
  else high

let code_point_size code = if code < 0x10000 then 1 else 2

(* Search the original units, as JS indexOf can start within a surrogate
   pair and can find literal substrings beyond the fuzzy scan limit. *)
let rec extend_prefix pattern links matched unit =
  if Int.equal pattern.(matched) unit then matched + 1
  else if matched = 0 then 0
  else extend_prefix pattern links links.(matched - 1) unit

let prefix_links pattern =
  let links = Array.make (Array.length pattern) 0 in
  for i = 1 to Array.length pattern - 1 do
    links.(i) <- extend_prefix pattern links links.(i - 1) pattern.(i)
  done;
  links

let index_of pattern links word =
  let pattern_length = Array.length pattern in
  let word_length = Array.length word in
  let rec search i matched =
    if i = word_length then -1
    else
      let matched = extend_prefix pattern links matched word.(i) in
      if matched = pattern_length then i + 1 - pattern_length
      else search (i + 1) matched
  in
  search 0 0

let strict ~unicode pattern =
  let pattern = Array.copy pattern in
  Strict { unicode; pattern; folded = unicode.lowercase pattern }

let fuzzy ~unicode pattern =
  let pattern = Array.copy pattern in
  let rec read i chars folded =
    if i = Array.length pattern then
      Array.of_list (List.rev chars), Array.of_list (List.rev folded)
    else
      let char = code_point_at pattern i in
      let size = code_point_size char in
      let part = Array.sub pattern i size in
      let upper = unicode.uppercase part in
      let folded_part =
        if equal_units upper part then unicode.lowercase part else upper
      in
      read (i + size) (char :: chars) (code_point_at folded_part 0 :: folded)
  in
  let chars, folded_points = read 0 [] [] in
  let count = Array.length chars in
  Fuzzy {
    unicode; pattern; chars; folded_points;
    astral = Array.length pattern <> count;
    prefix_links = prefix_links pattern;
    any = Array.make count 0;
    by_word = Array.make count 0;
    has_by_word_positions = false;
  }

let hit score spans = Some { score; spans }
let length_penalty word_length matched_length =
  if Int.equal word_length matched_length then 0 else not_full

let run_strict unicode pattern folded word =
  let length = Array.length pattern in
  let word_length = Array.length word in
  if word_length < length then None
  else
    let start = Array.sub word 0 length in
    let penalty = length_penalty word_length length in
    if equal_units start pattern then hit penalty [0, length]
    else if equal_units (unicode.lowercase start) folded then
      hit (penalty + case_fold) [0, length]
    else None

type word_type = Non_word | Upper | Lower

let ascii_lower code = code >= 97 && code <= 122

let word_type unicode word i code size =
  if code < 0xff then
    if (code >= 48 && code <= 57) || ascii_lower code then Lower
    else if code >= 65 && code <= 90 then Upper
    else Non_word
  else
    let units = Array.sub word i size in
    if not (equal_units (unicode.lowercase units) units) then Upper
    else if not (equal_units (unicode.uppercase units) units) then Lower
    else Non_word

let matches query char at =
  char = query.chars.(at) || char = query.folded_points.(at)

let scan_any query word limit =
  let count = Array.length query.chars in
  let rec scan i to_index =
    if to_index = count then true
    else if i >= limit then false
    else
      let char = code_point_at word i in
      let next = i + code_point_size char in
      if matches query char to_index then (
        query.any.(to_index) <- i;
        scan next (to_index + 1))
      else scan next to_index
  in
  scan 0 0

let result query score positions word =
  let spans =
    Array.fold_left
      (fun spans pos ->
        let size = if query.astral then code_point_size (code_point_at word pos) else 1 in
        let to_ = pos + size in
        match spans with
        | (from, previous_to) :: rest when previous_to = pos -> (from, to_) :: rest
        | _ -> (pos, to_) :: spans)
      [] positions
  in
  hit (score - Array.length word) (List.rev spans)

let scan_matches query word direct limit =
  let word_length = Array.length word in
  let count = Array.length query.chars in
  let by_word_to = ref 0 and by_word_folded = ref false in
  let adjacent_to = ref 0 and adjacent_start = ref (-1) and adjacent_end = ref (-1) in
  let has_lower = Array.exists ascii_lower word and word_adjacent = ref true in
  let i = ref 0 and prev_type = ref Non_word in
  while !i < limit && !by_word_to < count do
    let char = code_point_at word !i in
    let size = code_point_size char in
    if direct < 0 && !adjacent_to < count then (
      if matches query char !adjacent_to then (
        if !adjacent_to = 0 then adjacent_start := !i;
        (* The pinned scanner advances this endpoint by one unit, even
           when the final matched code point spans two units. *)
        adjacent_end := !i + 1;
        incr adjacent_to)
      else adjacent_to := 0);
    let kind = word_type query.unicode word !i char size in
    if !i = 0 || (kind = Upper && has_lower) || (!prev_type = Non_word && kind <> Non_word) then (
      if matches query char !by_word_to then (
        if char <> query.chars.(!by_word_to) then by_word_folded := true;
        query.by_word.(!by_word_to) <- !i;
        query.has_by_word_positions <- true;
        incr by_word_to)
      (* Upstream tests the reused array's length, which also reflects
         writes by previous candidates, including some rejected ones. *)
      else if query.has_by_word_positions then word_adjacent := false);
    prev_type := kind;
    i := !i + size
  done;
  let by_word_score = by_word_penalty + (if !by_word_folded then case_fold else 0) in
  if !by_word_to = count && query.by_word.(0) = 0 && !word_adjacent then
    result query by_word_score query.by_word word
  else if !adjacent_to = count && !adjacent_start = 0 then
    hit (case_fold - word_length + length_penalty word_length !adjacent_end) [0, !adjacent_end]
  else if direct >= 0 then
    hit (not_start - word_length) [direct, direct + Array.length query.pattern]
  else if !adjacent_to = count then
    hit (case_fold + not_start - word_length) [!adjacent_start, !adjacent_end]
  else if !by_word_to = count then
    let gap_penalty = if !word_adjacent then 0 else gap in
    result query (by_word_score + not_start + gap_penalty) query.by_word word
  else if count = 2 then None
  else
    let start_penalty = if query.any.(0) = 0 then 0 else not_start in
    result query (start_penalty + case_fold + gap) query.any word

let run_fuzzy query word =
  let length = Array.length query.pattern in
  let word_length = Array.length word in
  if length = 0 then hit not_full []
  else if word_length < length then None
  else if Array.length query.chars = 1 then
    let first = code_point_at word 0 in
    let size = code_point_size first in
    let penalty = length_penalty word_length size in
    if first = query.chars.(0) then hit penalty [0, size]
    else if first = query.folded_points.(0) then hit (penalty + case_fold) [0, size]
    else None
  else
    let direct = index_of query.pattern query.prefix_links word in
    if direct = 0 then hit (length_penalty word_length length) [0, length]
    else
      let limit = min word_length 200 in
      if direct < 0 && not (scan_any query word limit) then None
      else scan_matches query word direct limit

let run matcher word =
  match matcher with
  | Strict { unicode; pattern; folded } -> run_strict unicode pattern folded word
  | Fuzzy query -> run_fuzzy query word
