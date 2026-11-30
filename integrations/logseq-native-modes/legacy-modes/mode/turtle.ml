(* Ported from @codemirror/legacy-modes 6.5.5, mode/turtle.js
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module S = Mode.Stream
module T = Mode.Text

type state = Sparql.state

let code = Char.code
let at text i = if i >= 0 && i < T.length text then T.get text i else -1

let is_operator ch =
  ch >= 0 && ch < 128 && String.contains "*+-<>=&|" (Char.chr ch)

let is_word ch =
  let lower = ch lor 0x20 in
  (lower >= 97 && lower <= 122) || (ch >= 48 && ch <= 57) || ch = 95

let eat_while stream test =
  let text = S.string stream in
  let rec loop i =
    let ch = at text i in
    if ch <> -1 && test ch then loop (i + 1) else i
  in
  S.set_pos stream (loop (S.pos stream))

let keywords = [ "@prefix"; "@base"; "a" ]
let lower ch = if ch >= 65 && ch <= 90 then ch + 32 else ch

let is_keyword stream =
  let text = S.string stream and first = S.start stream in
  let length = S.pos stream - first in
  List.exists
    (fun word ->
      let rec matches i =
        i = length
        || (lower (T.get text (first + i)) = code word.[i] && matches (i + 1))
      in
      String.length word = length && matches 0)
    keywords

let token_other stream ch =
  if is_operator ch then (
    eat_while stream is_operator;
    None)
  else if ch = code ':' then Some "operator"
  else (
    eat_while stream is_word;
    if at (S.string stream) (S.pos stream) = code ':' then
      Some "variableName.special"
    else if is_keyword stream then Some "meta"
    else if ch >= code 'A' && ch <= code 'Z' then Some "comment"
    else Some "keyword")

let turtle =
  Sparql.Internal.create ~name:"turtle" ~bracket_style:None
    ~close_outer_pattern:false token_other
