(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type quote = Single | Double
type context = Formula | Quoted of quote | Character_class
type state = { mutable context : context }

let ascii code_unit = if code_unit < 0x80 then Char.chr code_unit else '\xff'

let ascii_at line length pos =
  if pos < length then ascii (Text.get line pos) else '\xff'

let is_digit = function '0' .. '9' -> true | _ -> false
let is_lowercase = function 'a' .. 'z' -> true | _ -> false

let is_word = function
  | '0' .. '9' | 'a' .. 'z' | 'A' .. 'Z' | '_' -> true
  | _ -> false

let rec scan_while line length predicate pos =
  if pos < length && predicate (ascii (Text.get line pos)) then
    scan_while line length predicate (pos + 1)
  else pos

let rec scan_string line length state delimiter pos =
  if pos >= length then pos
  else
    match Text.get line pos with
    | unit when unit = delimiter ->
        state.context <- Formula;
        pos + 1
    | 0x5c (* backslash *) ->
        scan_string line length state delimiter (min length (pos + 2))
    (* The upstream fallback can stall on an unescaped line terminator. *)
    | _ -> scan_string line length state delimiter (pos + 1)

let is_line_terminator = function
  | 0x000a | 0x000d | 0x2028 | 0x2029 -> true
  | _ -> false

let rec scan_class line length state pos =
  if pos >= length then pos
  else
    match Text.get line pos with
    | 0x5c
    (* backslash *)
      when pos + 1 < length
           && not (is_line_terminator (Text.get line (pos + 1))) ->
        scan_class line length state (pos + 2)
    | 0x5c | 0x5d (* backslash or closing bracket *) ->
        (* Let the next token consume the delimiter, even at the same offset. *)
        state.context <- Formula;
        pos
    | _ -> scan_class line length state (pos + 1)

let finish stream pos style =
  Stream.set_pos stream pos;
  style

let token_string stream line length state quote pos =
  let delimiter =
    Char.code (match quote with Single -> '\'' | Double -> '"')
  in
  finish stream (scan_string line length state delimiter pos) (Some "string")

let token stream state =
  let line = Stream.string stream in
  let length = Text.length line in
  let pos = Stream.pos stream in
  match state.context with
  | Quoted quote -> token_string stream line length state quote pos
  | Character_class ->
      finish stream (scan_class line length state pos) (Some "operator")
  | Formula when pos >= length -> None
  | Formula -> (
      let next = pos + 1 in
      match ascii (Text.get line pos) with
      | ('"' | '\'') as delimiter ->
          let quote = if delimiter = '"' then Double else Single in
          state.context <- Quoted quote;
          token_string stream line length state quote next
      | '[' ->
          state.context <- Character_class;
          finish stream next (Some "bracket")
      | ']' | '(' | ')' | '{' | '}' -> finish stream next (Some "bracket")
      | ':' -> finish stream next (Some "operator")
      | '$' -> finish stream next (Some "builtin")
      | '.' | ',' | ';' | '*' | '-' | '+' | '^' | '<' | '/' | '=' ->
          finish stream next (Some "atom")
      | '\\' ->
          let stop = scan_while line length is_lowercase next in
          finish stream stop
            (if stop = next then Some "atom" else Some "string.special")
      | '0' .. '9' ->
          let digits = scan_while line length is_digit next in
          let stop = scan_while line length is_word digits in
          finish stream stop
            (if stop = digits then Some "number" else Some "error")
      | 'a' .. 'z' | 'A' .. 'Z' | '_' ->
          let stop = scan_while line length is_word next in
          let style =
            match ascii_at line length stop with
            | '(' | '.' -> Some "keyword"
            | _ -> Some "variable"
          in
          finish stream stop style
      | _ ->
          if not (Stream.eat_space stream) then Stream.set_pos stream next;
          None)

let spreadsheet =
  Mode.Parser.create ~name:"spreadsheet"
    ~start_state:(fun _ -> { context = Formula })
    ~copy_state:(fun state -> { context = state.context })
    token
