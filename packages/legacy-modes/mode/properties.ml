(* From @codemirror/legacy-modes 6.5.5, mode/properties.js.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type position = Definition | Value | Comment

type state = {
  mutable position : position;
  mutable next_multiline : bool;
  mutable after_section : bool;
}

let close_section = Mode.text "]"

let token stream state =
  let sol = Stream.sol stream || state.after_section in
  state.after_section <- false;
  if sol then
    if state.next_multiline then state.next_multiline <- false
    else state.position <- Definition;
  if Stream.eol stream && not state.next_multiline then
    state.position <- Definition;
  if sol then ignore (Stream.eat_space stream);
  let unit =
    match Stream.next stream with Some text -> Text.get text 0 | None -> -1
  in
  match unit with
  | (35 | 33 | 59) when sol ->
      state.position <- Comment;
      Stream.skip_to_end stream;
      Some "comment"
  | 91 when sol ->
      state.after_section <- true;
      if Stream.skip_to stream close_section then
        Stream.set_pos stream (Stream.pos stream + 1);
      Some "header"
  | 61 | 58 ->
      state.position <- Value;
      None
  | _ -> (
      match state.position with
      | Definition -> Some "def"
      | Comment -> Some "comment"
      | Value ->
          if unit = 92 && Stream.eol stream then state.next_multiline <- true;
          Some "quote")

let properties =
  Mode.Parser.create ~name:"properties"
    ~start_state:(fun _ ->
      { position = Definition; next_multiline = false; after_section = false })
    ~copy_state:(fun state -> { state with position = state.position })
    token
