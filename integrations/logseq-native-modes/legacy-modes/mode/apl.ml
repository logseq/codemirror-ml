(* Ported from CodeMirror legacy-modes 6.5.5 (cee55a6909d5497a48960d19ed7d53ce8e5d59a7).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Mode

(* The pinned mode's prev/func flags never affect its callback results. *)
type state = unit

module Glyphs = Set.Make (Int)

let functions =
  let units =
    Text.to_code_units
      (text "+−×÷⌈⌊∣⍳?⋆⍟○!⌹<≤=>≥≠≡≢∈⍷∪∩∼∨∧⍱⍲⍴,⍪⌽⊖⍉↑↓⊂⊃⌷⍋⍒⊤⊥⍕⍎⊣⊢")
  in
  Array.fold_left (fun glyphs unit -> Glyphs.add unit glyphs) Glyphs.empty units

let single_quote = text "'"
let double_quote = text "\""

let ascii_word unit =
  (unit >= 0x30 && unit <= 0x39)
  || (unit >= 0x41 && unit <= 0x5a)
  || (unit >= 0x61 && unit <= 0x7a)
  || unit = 0x5f

let eat_while stream line test =
  let length = Text.length line in
  let rec scan index =
    if index < length && test (Text.get line index) then scan (index + 1)
    else index
  in
  Stream.set_pos stream (scan (Stream.pos stream))

let number_part unit = ascii_word unit || unit = 0x2e
let identifier_part unit = ascii_word unit || unit = 0x24

let token stream () =
  if Stream.eat_space stream then None
  else if Stream.eol stream then Some "keyword"
  else
    let line = Stream.string stream and pos = Stream.pos stream in
    let unit = Text.get line pos in
    Stream.set_pos stream (pos + 1);
    match unit with
    | (0x22 | 0x27) as quote ->
        let quote = if quote = 0x22 then double_quote else single_quote in
        (* The pinned string eater stops at the next quote even after a backslash. *)
        if Stream.skip_to stream quote then
          Stream.set_pos stream (Stream.pos stream + 1)
        else Stream.skip_to_end stream;
        Some "string"
    | 0x5b | 0x7b | 0x28 | 0x5d | 0x7d | 0x29 -> None
    | 0x236c -> Some "atom"
    | unit when unit = 0x00af || (unit >= 0x30 && unit <= 0x39) ->
        eat_while stream line number_part;
        Some "number"
    | 0x2e | 0x2f | 0x233f | 0x2340 | 0x00a8 | 0x2363 | 0x2190 ->
        Some "operator"
    | unit when Glyphs.mem unit functions ->
        Some "variableName.function.standard"
    | 0x235d | 0x23 ->
        Stream.skip_to_end stream;
        Some "comment"
    | 0x2218 when pos + 1 < Text.length line && Text.get line (pos + 1) = 0x2e
      ->
        Stream.set_pos stream (pos + 2);
        Some "variableName.function"
    | _ ->
        eat_while stream line identifier_part;
        Some "keyword"

let apl =
  Parser.create ~name:"apl" ~start_state:(fun _ -> ()) ~copy_state:Fun.id token
