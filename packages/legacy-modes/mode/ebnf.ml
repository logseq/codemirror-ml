(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type lexer = Base | Quote of int | Comment of int | Character_class
type state = { mutable lexer : lexer }

let at line pos = if pos < Text.length line then Text.get line pos else -1
let within low high ch = ch >= low && ch <= high
let letter ch = within 0x41 0x5a ch || within 0x61 0x7a ch
let digit = within 0x30 0x39
let word ch = letter ch || digit ch || ch = 0x5f

let rec scan line pos matches =
  if matches (at line pos) then scan line (pos + 1) matches else pos

let return = Mode.text "return"
let double_percent = Mode.text "%%"
let slash_comment = Mode.text "/*"
let paren_comment = Mode.text "(*"

let token stream state =
  let line = Stream.string stream and pos = Stream.pos stream in
  let ch = at line pos in
  let current =
    match state.lexer with
    | Base ->
        if ch = 0x22 || ch = 0x27 then (
          Stream.set_pos stream (pos + 1);
          Quote ch)
        else if Stream.match_string stream slash_comment then Comment 0x2f
        else if Stream.match_string stream paren_comment then Comment 0x29
        else Base
    | lexer -> lexer
  in
  state.lexer <- current;
  let consume stop style =
    Stream.set_pos stream stop;
    Some style
  in
  match current with
  | Quote quote ->
      let rec loop pos =
        match at line pos with
        | -1 -> pos
        | ch when ch = quote ->
            state.lexer <- Base;
            pos + 1
        | 0x5c -> loop (min (Text.length line) (pos + 2))
        | _ -> loop (pos + 1)
      in
      consume (loop (Stream.pos stream)) "property"
  | Comment close ->
      let rec loop pos =
        match at line pos with
        | -1 -> pos
        | 0x2a when at line (pos + 1) = close ->
            state.lexer <- Base;
            pos + 2
        | _ -> loop (pos + 1)
      in
      consume (loop (Stream.pos stream)) "comment"
  | Character_class ->
      let stop =
        scan line pos (fun ch -> ch <> -1 && ch <> 0x5d && ch <> 0x5c)
      in
      (* The fallback [match(".")] is literal; the class can exit without
         consuming the current code unit. *)
      if stop < Text.length line then state.lexer <- Base;
      consume stop "operator"
  | Base -> (
      match ch with
      | 0x5b ->
          state.lexer <- Character_class;
          consume (pos + 1) "bracket"
      | 0x3a | 0x7c | 0x3b -> consume (pos + 1) "operator"
      | 0x25 when Stream.match_string stream double_percent -> Some "header"
      | (0x25 | 0x2f) when letter (at line (pos + 1)) ->
          consume (scan line (pos + 1) letter) "keyword"
      | 0x25 when at line (pos + 1) = 0x7d -> consume (pos + 2) "bracket"
      (* The slash and backslash cases fall through to the literal operator. *)
      | 0x2e | 0x2a | 0x2d | 0x2b | 0x5e | 0x2f | 0x5c ->
          consume (pos + 1) "atom"
      | 0x24 when at line (pos + 1) = 0x24 -> consume (pos + 2) "builtin"
      | 0x24 when digit (at line (pos + 1)) ->
          consume (scan line (pos + 1) digit) "variableName.special"
      | 0x3c when at line (pos + 1) = 0x3c ->
          let stop = scan line (pos + 2) (fun ch -> letter ch || ch = 0x5f) in
          if stop > pos + 2 && at line stop = 0x3e && at line (stop + 1) = 0x3e
          then consume (stop + 2) "builtin"
          else (
            Stream.set_pos stream (pos + 1);
            None)
      | 0x72 when Stream.match_string stream return -> Some "operator"
      | ch when letter ch || ch = 0x5f ->
          let stop = scan line (pos + 1) word in
          let next = at line stop in
          let style =
            if next = 0x28 || next = 0x2e then "variable"
            else
              let boundary = scan line stop Stream.is_whitespace_code_unit in
              match at line boundary with
              | 0x3a | 0x3d -> "def"
              | _ -> "variableName.special"
          in
          consume stop style
      | 0x5d | 0x28 | 0x29 -> consume (pos + 1) "bracket"
      | _ ->
          if (not (Stream.eat_space stream)) && ch <> -1 then
            Stream.set_pos stream (pos + 1);
          None)

let ebnf =
  Mode.Parser.create ~name:"ebnf"
    ~start_state:(fun _ -> { lexer = Base })
    ~copy_state:(fun state -> { lexer = state.lexer })
    token
