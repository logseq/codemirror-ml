(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type tokenizer = Base | Quoted | Block_comment | Multiline

(* Upstream only uses the indentation stack's length. A parenthesis contributes
   two entries, and closing delimiters pop entries regardless of their kind. *)
type state = { mutable tokenizer : tokenizer; mutable depth : int }

let start_state _ = { tokenizer = Base; depth = 0 }
let copy_state { tokenizer; depth } = { tokenizer; depth }

let digit unit = unit >= Char.code '0' && unit <= Char.code '9'

let word_unit unit =
  (unit >= Char.code 'a' && unit <= Char.code 'z')
  || (unit >= Char.code 'A' && unit <= Char.code 'Z')
  || unit = Char.code '_'
  || digit unit

let rec scan_while accepts line limit pos =
  if pos >= 0 && pos < limit && accepts (Text.get line pos) then
    scan_while accepts line limit (pos + 1)
  else pos

let is_at line limit pos ch =
  pos >= 0 && pos < limit && Text.get line pos = Char.code ch

let rec matches_ascii line from word offset length =
  offset = length
  || (Text.get line (from + offset) = Char.code word.[offset]
     && matches_ascii line from word (offset + 1) length)

let classify_word stream state line limit stop =
  let start = Stream.start stream in
  let start = if start < 0 then max 0 (limit + start) else start in
  let length = stop - start in
  let matches word = matches_ascii line start word 0 length in
  match length with
  | 2 when matches "if" -> Some "keyword"
  | 3 when matches "not" -> Some "atom"
  | 4 when matches "text" && is_at line limit stop ':' ->
      Stream.set_pos stream (stop + 1);
      state.tokenizer <- Multiline;
      Some "string"
  | 4 when matches "else" || matches "stop" -> Some "keyword"
  | 4 when matches "true" -> Some "atom"
  | 5 when matches "elsif" -> Some "keyword"
  | 5 when matches "false" -> Some "atom"
  | 7 when matches "require" -> Some "keyword"
  | _ -> None

let block_comment stream state line limit pos =
  let rec scan index =
    if index + 1 >= limit then Stream.set_pos stream (max index limit)
    else if is_at line limit index '*' && is_at line limit (index + 1) '/' then (
      Stream.set_pos stream (index + 2);
      state.tokenizer <- Base)
    else scan (index + 1)
  in
  scan pos;
  Some "comment"

let quoted stream state line limit pos =
  let rec scan index escaped =
    if index >= limit then (
      Stream.set_pos stream index;
      if not escaped then state.tokenizer <- Base)
    else
      let unit = if index < 0 then -1 else Text.get line index in
      if unit = Char.code '"' && not escaped then (
        Stream.set_pos stream (index + 1);
        state.tokenizer <- Base)
      else scan (index + 1) (not escaped && unit = Char.code '\\')
  in
  scan pos false;
  Some "string"

let multiline stream state line limit pos =
  if pos <> 0 then (
    (* Whitespace was handled by the outer token callback. *)
    Stream.skip_to_end stream;
    if is_at line limit pos '#' then Some "comment" else Some "string")
  else (
    if limit <> 0 then Stream.set_pos stream 1;
    if limit = 1 && is_at line limit pos '.' then state.tokenizer <- Base;
    Some "string")

let base stream state line limit pos =
  if pos >= limit then classify_word stream state line limit limit
  else
    let next = pos + 1 in
    Stream.set_pos stream next;
    match (if pos < 0 then -1 else Text.get line pos) with
    | 0x2f (* / *) when is_at line limit next '*' ->
        state.tokenizer <- Block_comment;
        block_comment stream state line limit (next + 1)
    | 0x23 (* # *) ->
        Stream.skip_to_end stream;
        Some "comment"
    | 0x22 (* Double quote. *) ->
        state.tokenizer <- Quoted;
        quoted stream state line limit next
    | 0x28 (* ( *) ->
        state.depth <- state.depth + 2;
        None
    | 0x7b (* { *) ->
        state.depth <- state.depth + 1;
        None
    | 0x29 (* ) *) ->
        state.depth <- max 0 (state.depth - 2);
        None
    | 0x7d (* } *) ->
        state.depth <- max 0 (state.depth - 1);
        None
    | 0x2c | 0x3b (* , ; *) -> None
    | 0x3a (* : *) ->
        Stream.set_pos stream (scan_while word_unit line limit next);
        Some "operator"
    | unit when digit unit ->
        let stop = scan_while digit line limit next in
        let stop =
          if stop = limit then stop
          else
            match Text.get line stop with
            | 0x4b | 0x6b | 0x4d | 0x6d | 0x47 | 0x67 (* K k M m G g *) ->
                stop + 1
            | _ -> stop
        in
        Stream.set_pos stream stop;
        Some "number"
    | _ ->
        let stop = scan_while word_unit line limit next in
        Stream.set_pos stream stop;
        classify_word stream state line limit stop

let token stream state =
  let line = Stream.string stream in
  let limit = Text.length line in
  let pos = Stream.pos stream in
  let after_space = scan_while Stream.is_whitespace_code_unit line limit pos in
  if after_space <> pos then (
    Stream.set_pos stream after_space;
    None)
  else
    match state.tokenizer with
    | Base -> base stream state line limit pos
    | Quoted -> quoted stream state line limit pos
    | Block_comment -> block_comment stream state line limit pos
    | Multiline -> multiline stream state line limit pos

let indent state after ~unit_width =
  let depth =
    if is_at after (Text.length after) 0 '}' then max 0 (state.depth - 1)
    else state.depth
  in
  Some (depth * unit_width)

(* /^\s*\}$/ uses ECMAScript whitespace and anchors at the absolute end. *)
let indent_on_input text =
  let last = Text.length text - 1 in
  is_at text (last + 1) last '}'
  && scan_while Stream.is_whitespace_code_unit text last 0 = last

let sieve =
  Mode.Parser.create ~name:"sieve" ~start_state ~copy_state ~indent
    ~language_data:(Mode.data ~indent_on_input []) token
