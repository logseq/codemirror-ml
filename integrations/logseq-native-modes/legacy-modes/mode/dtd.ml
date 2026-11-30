(* Ported from @codemirror/legacy-modes 6.5.5, mode/dtd.js
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type tokenizer = Base | Comment | Declaration | Quote of char
type state = { mutable tokenizer : tokenizer; mutable depth : int }
type token_kind = Untyped | Open | Close | Greater | Indent | Tag | Other

(* The reference keeps this slot outside startState and reads it in indent,
   even when the latest token belongs to another state. *)
let last_kind = ref Untyped
let start_state _ = { tokenizer = Base; depth = 0 }
let copy_state state = { tokenizer = state.tokenizer; depth = state.depth }

let ret kind style =
  last_kind := kind;
  style

let ascii_at line pos =
  if pos >= Text.length line then '\000'
  else
    let unit = Text.get line pos in
    if unit <= 0x7f then Char.chr unit else '\000'

let is_word = function
  | 'A' .. 'Z' | 'a' .. 'z' | '0' .. '9' | '_' -> true
  | _ -> false

let is_tag = function
  | 'A' .. 'Z' | 'a' .. 'z' | '0' .. '9' | '+' | '?' -> true
  | _ -> false

let is_fallback = function
  | '\\' | '-' | '%' | '.' | '{' | ',' -> true
  | ch -> is_word ch

let rec scan line check pos =
  if check (ascii_at line pos) then scan line check (pos + 1) else pos

let is_dash ch = ch = '-'

let comment stream state line pos =
  let length = Text.length line in
  let rec finish dashes pos =
    if pos >= length then pos
    else
      match ascii_at line pos with
      | '>' when dashes >= 2 ->
          state.tokenizer <- Base;
          pos + 1
      | '-' -> finish (dashes + 1) (pos + 1)
      | _ -> finish 0 (pos + 1)
  in
  Stream.set_pos stream (finish 0 pos);
  ret Other (Some "comment")

let quoted stream state line quote pos =
  let length = Text.length line in
  let rec finish escaped pos =
    if pos >= length then pos
    else
      let ch = ascii_at line pos in
      if ch = quote && not escaped then (
        state.tokenizer <- Base;
        pos + 1)
      else finish ((not escaped) && ch = '\\') (pos + 1)
  in
  Stream.set_pos stream (finish false pos);
  ret Tag (Some "string")

let declaration stream state line pos =
  let length = Text.length line in
  let rec finish pos =
    if pos >= length then pos
    else if ascii_at line pos = '?' && ascii_at line (pos + 1) = '>' then (
      state.tokenizer <- Base;
      pos + 2)
    else finish (pos + 1)
  in
  Stream.set_pos stream (finish pos);
  Some "meta"

let base stream state line first =
  let pos = first + 1 in
  Stream.set_pos stream pos;
  match ascii_at line first with
  | '<' when ascii_at line pos = '!' ->
      let body = pos + 1 in
      Stream.set_pos stream body;
      let after_dashes = scan line is_dash body in
      if after_dashes > body then (
        state.tokenizer <- Comment;
        comment stream state line after_dashes)
      else
        let stop = scan line is_word body in
        if stop = body then None
        else (
          Stream.set_pos stream stop;
          ret Indent (Some "keyword"))
  | '<' when ascii_at line pos = '?' ->
      Stream.set_pos stream (pos + 1);
      state.tokenizer <- Declaration;
      ret Other (Some "meta")
  | '#' when is_word (ascii_at line pos) ->
      Stream.set_pos stream (scan line is_word (pos + 1));
      ret Tag (Some "atom")
  | '|' -> ret Other (Some "keyword")
  | '[' -> ret Open None
  | ']' -> ret Close None
  | '>' -> ret Greater None
  | '(' | ')' | '-' | '.' | ',' | '+' | '?' -> ret Other None
  | ('"' | '\'') as quote ->
      state.tokenizer <- Quote quote;
      quoted stream state line quote pos
  | _ when is_tag (ascii_at line pos) ->
      let stop = scan line is_tag (pos + 1) in
      let stop =
        match ascii_at line (stop - 1) with '+' | '?' -> stop - 1 | _ -> stop
      in
      Stream.set_pos stream stop;
      ret Tag (Some "tag")
  | '%' | '*' -> ret Other (Some "number")
  | _ ->
      Stream.set_pos stream (scan line is_fallback pos);
      ret Untyped None

let token stream state =
  if Stream.eat_space stream || Stream.eol stream then None
  else
    let line = Stream.string stream in
    let pos = Stream.pos stream in
    let style =
      match state.tokenizer with
      | Base -> base stream state line pos
      | Comment -> comment stream state line pos
      | Declaration -> declaration stream state line pos
      | Quote quote -> quoted stream state line quote pos
    in
    let current =
      let start = Stream.start stream in
      if start >= 0 && Stream.pos stream - start = 1 then ascii_at line start
      else '\000'
    in
    if current = '[' || !last_kind = Indent || !last_kind = Open then
      state.depth <- state.depth + 1
    else if
      state.depth > 0
      && (current = ']' || !last_kind = Close || !last_kind = Greater)
    then state.depth <- state.depth - 1;
    style

let indent state text_after ~unit_width =
  let length = Text.length text_after in
  let first = ascii_at text_after 0 in
  let adjustment =
    if first = ']' then -1
    else if length = 0 || ascii_at text_after (length - 1) <> '>' then 0
    else
      let has_rule = state.depth > 0 in
      let closing =
        if first = '<' then 0
        else
          match !last_kind with
          | Indent -> if length > 1 then 0 else -1
          | Greater -> if length > 1 then 0 else -1
          | Tag -> if length > 1 then 0 else if has_rule then -1 else 1
          | _ -> if length = 1 && has_rule then 0 else -1
      in
      match !last_kind with Untyped | Close -> closing - 1 | _ -> closing
  in
  Some ((state.depth + adjustment) * unit_width)

let language_data =
  let indent_on_input = Mode.test (Mode.regexp {|^\s*[\]>]$|}) in
  Mode.data ~indent_on_input []

let dtd =
  Mode.Parser.create ~name:"dtd" ~indent ~language_data ~start_state ~copy_state
    token
