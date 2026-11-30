(* Ported from CodeMirror 5.65.18 mode/haskell-literate/haskell-literate.js.
   Copyright (c) by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream

type state = { mutable in_code : bool; base_state : Haskell.state }

let bird_marker = Mode.text ">"
let base = Haskell.haskell

let token stream state =
  let starts_code =
    if Stream.sol stream then (
      state.in_code <- Stream.match_string stream bird_marker;
      state.in_code)
    else false
  in
  if starts_code then Some "meta"
  else if state.in_code then base.token stream state.base_state
  else (
    Stream.skip_to_end stream;
    Some "comment")

let haskell_literate =
  Mode.Parser.create ~name:"haskell-literate"
    ~start_state:(fun unit_width ->
      { in_code = false; base_state = base.start_state unit_width })
    ~copy_state:(fun state ->
      { in_code = state.in_code; base_state = base.copy_state state.base_state })
    token
