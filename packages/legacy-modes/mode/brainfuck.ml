(* Ported from CodeMirror legacy-modes 6.5.5 (cee55a6909d5497a48960d19ed7d53ce8e5d59a7).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Mode

type state = { mutable comment_line : bool }

let token stream state =
  if Stream.eat_space stream then None
  else (
    if Stream.sol stream then state.comment_line <- false;
    if Stream.eol stream then invalid_arg "Brainfuck.token: end of line";
    let pos = Stream.pos stream in
    let unit = Text.get (Stream.string stream) pos in
    Stream.set_pos stream (pos + 1);
    let style =
      if state.comment_line then "comment"
      else
        match unit with
        | 0x5b | 0x5d -> "bracket"
        | 0x2b | 0x2d -> "keyword"
        | 0x3c | 0x3e -> "atom"
        | 0x2e | 0x2c -> "def"
        | _ -> "comment"
    in
    (* Upstream only clears this state when the comment token itself reaches EOL. *)
    state.comment_line <-
      String.equal style "comment" && not (Stream.eol stream);
    Some style)

let brainfuck =
  Parser.create ~name:"brainfuck"
    ~start_state:(fun _ -> { comment_line = false })
    ~copy_state:(fun state -> { comment_line = state.comment_line })
    token
