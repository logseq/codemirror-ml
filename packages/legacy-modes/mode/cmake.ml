(* Ported from @codemirror/legacy-modes 6.5.5, mode/cmake.js
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type rejected_word = { line : Text.t; first : int; stop : int }

type state = {
  mutable quote : char option;
  mutable rejected_word : rejected_word option;
}

let start_state _ = { quote = None; rejected_word = None }
let copy_state state = { quote = state.quote; rejected_word = None }

let ascii_at line pos =
  if pos >= Text.length line then '\000'
  else
    let unit = Text.get line pos in
    if unit <= 0x7f then Char.chr unit else '\000'

let is_word = function
  | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true
  | _ -> false

let is_digit = function '0' .. '9' -> true | _ -> false
let is_word_or_hyphen ch = ch = '-' || is_word ch

let rec scan_ascii line check pos =
  if check (ascii_at line pos) then scan_ascii line check (pos + 1) else pos

let rec scan_space line pos =
  if
    pos < Text.length line && Stream.is_whitespace_code_unit (Text.get line pos)
  then scan_space line (pos + 1)
  else pos

let variable stream line pos =
  let first = if ascii_at line pos = '{' then pos + 1 else pos in
  let stop = scan_ascii line is_word first in
  if stop = first then Some "variable"
  else (
    Stream.set_pos stream (if ascii_at line stop = '}' then stop + 1 else stop);
    Some "variableName.special")

let string_token stream state line quote pos =
  let length = Text.length line in
  let rec scan previous pos =
    if pos >= length then pos
    else
      match ascii_at line pos with
      | ch when ch = quote ->
          state.quote <- None;
          pos + 1
      | '$' when quote = '"' && previous <> '\\' -> pos
      | ch -> scan ch (pos + 1)
  in
  Stream.set_pos stream (scan '\000' pos);
  Some "string"

let command ~after_digit stream state line pos =
  (* Without this cache, each single-digit token in a long number would
     rescan the same suffix looking for an opening parenthesis. *)
  match state.rejected_word with
  | Some rejected
    when rejected.line == line && rejected.first <= pos && pos < rejected.stop
    ->
      false
  | _ -> (
      let first = scan_space line pos in
      let stop = scan_ascii line is_word first in
      if stop = first then false
      else
        match ascii_at line stop with
        | '(' ->
            Stream.set_pos stream stop;
            true
        | ' ' when ascii_at line (stop + 1) = '(' ->
            Stream.set_pos stream (stop + 1);
            true
        | _ ->
            if after_digit && first = pos && is_digit (ascii_at line first) then
              state.rejected_word <- Some { line; first; stop };
            false)

let token stream state =
  if Stream.eat_space stream || Stream.eol stream then None
  else
    let line = Stream.string stream in
    (* Drop the previous line's lookahead when crossing line boundaries. *)
    (match state.rejected_word with
    | Some rejected when rejected.line != line -> state.rejected_word <- None
    | _ -> ());
    let first = Stream.pos stream in
    let ch = ascii_at line first in
    let pos = first + 1 in
    Stream.set_pos stream pos;
    if ch = '$' then variable stream line pos
    else
      match state.quote with
      | Some quote -> string_token stream state line quote first
      | None when command ~after_digit:(is_digit ch) stream state line pos ->
          Some "def"
      | None -> (
          match ch with
          | '#' ->
              Stream.skip_to_end stream;
              Some "comment"
          | '\'' | '"' ->
              state.quote <- Some ch;
              string_token stream state line ch pos
          | '(' | ')' -> Some "bracket"
          | '0' .. '9' -> Some "number"
          | _ ->
              Stream.set_pos stream (scan_ascii line is_word_or_hyphen pos);
              None)

let cmake = Mode.Parser.create ~name:"cmake" ~start_state ~copy_state token
