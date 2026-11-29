(* Ported from CodeMirror legacy-modes 6.5.5 (cee55a6909d5497a48960d19ed7d53ce8e5d59a7).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Mode

type state = { mutable missing_color_end : (Text.t * int) option }

let literals = List.map text [ "fB"; "fR"; "fI"; "u"; "d"; "%"; "&" ]
let color_prefix = text "m["
let closing_bracket = text "]"
let sizes = List.map text [ "s+"; "s-" ]
let names = List.map text [ "("; "*(" ]
let font_requests = List.map text [ "B "; "I "; "R " ]
let heading_requests = List.map text [ "TH "; "SH "; "SS "; "HP " ]
let eat_one_of stream words = List.exists (Stream.match_string stream) words
let upper unit = unit >= 0x41 && unit <= 0x5a
let lower unit = unit >= 0x61 && unit <= 0x7a
let size_part unit = unit = 0x2d || (unit >= 0x30 && unit <= 0x39)
let name_part unit = size_part unit || upper unit || lower unit || unit = 0x5f

let eat stream test =
  if Stream.eol stream then false
  else
    let pos = Stream.pos stream in
    if test (Text.get (Stream.string stream) pos) then (
      Stream.set_pos stream (pos + 1);
      true)
    else false

let eat_while stream test =
  let line = Stream.string stream in
  let length = Text.length line in
  let rec scan pos =
    if pos < length && test (Text.get line pos) then scan (pos + 1) else pos
  in
  Stream.set_pos stream (scan (Stream.pos stream))

let backslash unit = unit = 0x5c
let double_quote unit = unit = 0x22

let skip_color stream state =
  let line = Stream.string stream and start = Stream.pos stream in
  match state.missing_color_end with
  | Some (previous_line, previous_start)
    when previous_line == line && previous_start <= start ->
      if not (Stream.eol stream) then Stream.set_pos stream (start + 1)
  | _ ->
      (* A missing bracket leaves the cursor unchanged before the extra next().
         Remember the failed suffix so several malformed escapes scan it once. *)
      if not (Stream.skip_to stream closing_bracket) then
        state.missing_color_end <- Some (line, start);
      if not (Stream.eol stream) then
        Stream.set_pos stream (Stream.pos stream + 1)

let escape stream state =
  if eat_one_of stream literals then ()
  else if Stream.match_string stream color_prefix then skip_color stream state
  else if eat_one_of stream sizes then eat_while stream size_part
  else if eat_one_of stream names then eat_while stream name_part

let token stream state =
  if Stream.sol stream then state.missing_color_end <- None;
  if Stream.eat_space stream || Stream.eol stream then None
  else
    let sol = Stream.sol stream in
    let pos = Stream.pos stream in
    let unit = Text.get (Stream.string stream) pos in
    Stream.set_pos stream (pos + 1);
    if unit = 0x5c then (
      escape stream state;
      Some "string")
    else if
      sol
      && (unit = 0x2e || unit = 0x27)
      && eat stream backslash && eat stream double_quote
    then (
      Stream.skip_to_end stream;
      Some "comment")
    else if sol && unit = 0x2e && eat_one_of stream font_requests then
      Some "attribute"
    else if sol && unit = 0x2e && eat_one_of stream heading_requests then (
      Stream.skip_to_end stream;
      Some "quote")
    else if
      sol && unit = 0x2e
      && ((eat stream upper && eat stream upper)
         || (eat stream lower && eat stream lower))
    then Some "attribute"
    else (
      eat_while stream name_part;
      None)

let troff =
  let fresh _ = { missing_color_end = None } in
  Parser.create ~name:"troff" ~start_state:fresh ~copy_state:fresh token
