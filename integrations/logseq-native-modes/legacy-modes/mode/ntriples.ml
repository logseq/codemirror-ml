(* Ported from @codemirror/legacy-modes 6.5.5, mode/ntriples.js
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type location =
  | Before_subject
  | Subject_uri
  | Subject_blank
  | Before_predicate
  | Predicate_uri
  | Before_object
  | Object_uri
  | Object_blank
  | Object_literal
  | Literal_language
  | Literal_type
  | After_object
  | Error

type state = { mutable location : location }

let start_state _ = { location = Before_subject }
let copy_state state = { location = state.location }

let transit state ch =
  state.location <-
    (match (state.location, ch) with
    | Before_subject, '<' -> Subject_uri
    | Before_subject, '_' -> Subject_blank
    | Before_predicate, '<' -> Predicate_uri
    | Before_object, '<' -> Object_uri
    | Before_object, '_' -> Object_blank
    | Before_object, '"' -> Object_literal
    | Subject_uri, '>' | Subject_blank, ' ' -> Before_predicate
    | Predicate_uri, '>' -> Before_object
    | Object_uri, '>'
    | Object_blank, ' '
    | Object_literal, '"'
    | Literal_language, ' '
    | Literal_type, '>' ->
        After_object
    | Object_literal, '@' -> Literal_language
    | Object_literal, '^' -> Literal_type
    | (Before_subject | Before_predicate | Before_object | After_object), ' ' ->
        state.location
    | After_object, '.' -> Before_subject
    | _ -> Error)

let ascii_at line pos =
  if pos >= Text.length line then '\000'
  else
    let unit = Text.get line pos in
    if unit <= 0x7f then Char.chr unit else '\000'

let advance stream =
  if not (Stream.eol stream) then Stream.set_pos stream (Stream.pos stream + 1)

let consume_until stream line first second =
  let length = Text.length line in
  let rec find pos =
    if pos >= length then pos
    else
      let ch = ascii_at line pos in
      if ch = first || ch = second then pos else find (pos + 1)
  in
  Stream.set_pos stream (find (Stream.pos stream))

let token stream state =
  if Stream.eol stream then None
  else
    let line = Stream.string stream in
    let ch = ascii_at line (Stream.pos stream) in
    advance stream;
    match ch with
    | '<' ->
        transit state ch;
        consume_until stream line '#' '>';
        if ascii_at line (Stream.pos stream) <> '#' then (
          advance stream;
          transit state '>');
        Some "variable"
    | '#' ->
        consume_until stream line '>' ' ';
        Some "url"
    | '>' ->
        transit state ch;
        Some "variable"
    | '_' ->
        transit state ch;
        consume_until stream line ' ' ' ';
        advance stream;
        transit state ' ';
        Some "builtin"
    | '"' ->
        transit state ch;
        consume_until stream line '"' '"';
        advance stream;
        (match ascii_at line (Stream.pos stream) with
        | '@' | '^' -> ()
        | _ -> transit state '"');
        Some "string"
    | '@' ->
        transit state ch;
        consume_until stream line ' ' ' ';
        advance stream;
        transit state ' ';
        Some "string.special"
    | '^' ->
        advance stream;
        transit state ch;
        consume_until stream line '>' '>';
        advance stream;
        transit state '>';
        Some "variable"
    | ' ' | '.' ->
        transit state ch;
        None
    | _ -> None

let ntriples =
  Mode.Parser.create ~name:"ntriples" ~start_state ~copy_state token
