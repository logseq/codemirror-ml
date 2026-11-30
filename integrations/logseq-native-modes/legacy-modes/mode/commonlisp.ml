(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type lexer = Base | String | Bar_symbol | Comment of int
type indentation = Unset | Next | Column of int
type context = { start : int; mutable indent : indentation }
type kind = Space | Open | Close | Symbol | Other

type state = {
  mutable lexer : lexer;
  mutable last : kind;
  mutable structural_bracket : bool;
  mutable context : context;
  mutable parents : context list;
}

let at line pos = if pos < Text.length line then Text.get line pos else -1
let within low high ch = ch >= low && ch <= high
let digit = within 0x30 0x39
let sign ch = ch = 0x2b || ch = 0x2d

let rec skip line pos matches =
  if matches (at line pos) then skip line (pos + 1) matches else pos

let numeric_end line pos ch =
  if ch = 0x23 then
    let matches =
      match at line (pos + 1) with
      | 0x62 -> within 0x30 0x31
      | 0x6f -> within 0x30 0x37
      | 0x78 -> fun ch -> digit ch || within 0x61 0x66 ch
      | _ -> fun _ -> false
    in
    let first = pos + 2 in
    let first = if sign (at line first) then first + 1 else first in
    if matches (at line first) then skip line first matches else pos
  else if sign ch || digit ch || ch = 0x2e then
    let unsigned = if sign ch then pos + 1 else pos in
    let stop = skip line unsigned digit in
    let mantissa =
      if stop > unsigned then stop
      else if at line stop = 0x2e && digit (at line (stop + 1)) then
        skip line (stop + 1) digit
      else pos
    in
    if mantissa = pos then pos
    else
      match at line mantissa with
      | 0x65 | 0x66 | 0x64 ->
          let start = mantissa + 1 in
          let start = if sign (at line start) then start + 1 else start in
          if digit (at line start) then skip line start digit else mantissa
      | _ -> mantissa
  else pos

let special_form =
  Mode.regexp
    {|^(block|let*|return-from|catch|load-time-value|setq|eval-when|locally|symbol-macrolet|flet|macrolet|tagbody|function|multiple-value-call|the|go|multiple-value-prog1|throw|if|progn|unwind-protect|labels|progv|let|quote)$|}

let assume_body =
  Mode.regexp {|^with|^def|^do|^prog|case$|^cond$|bind$|when$|unless$|}

let nil = Mode.text "nil"

let read_symbol stream state line =
  let rec loop pos quoted =
    match at line pos with
    | -1 -> (pos, quoted)
    | 0x5c -> loop (min (Text.length line) (pos + 2)) quoted
    | 0x7c -> loop (pos + 1) (not quoted)
    | _ when quoted -> loop (pos + 1) quoted
    | 0x27 | 0x60 | 0x2c | 0x40 | 0x28 | 0x29 | 0x5b | 0x5d | 0x22 | 0x3b ->
        (pos, false)
    | ch when Stream.is_whitespace_code_unit ch -> (pos, false)
    | _ -> loop (pos + 1) quoted
  in
  let stop, quoted = loop (Stream.pos stream) (state.lexer = Bar_symbol) in
  state.lexer <- if quoted then Bar_symbol else Base;
  Stream.set_pos stream stop

let token_string stream state =
  let line = Stream.string stream in
  let rec loop pos escaped =
    match at line pos with
    | -1 -> pos
    | 0x22 when not escaped ->
        state.lexer <- Base;
        pos + 1
    | ch -> loop (pos + 1) ((not escaped) && ch = 0x5c)
  in
  Stream.set_pos stream (loop (Stream.pos stream) false);
  (Other, Some "string")

let token_comment stream state depth =
  let line = Stream.string stream in
  let rec loop pos depth =
    match (at line pos, at line (pos + 1)) with
    | -1, _ ->
        state.lexer <- Comment depth;
        pos
    | 0x23, 0x7c -> loop (pos + 2) (depth + 1)
    | 0x7c, 0x23 when depth = 1 ->
        state.lexer <- Base;
        pos + 2
    | 0x7c, 0x23 -> loop (pos + 2) (depth - 1)
    | _ -> loop (pos + 1) depth
  in
  Stream.set_pos stream (loop (Stream.pos stream) depth);
  (Space, Some "comment")

let base stream state =
  if Stream.eat_space stream then (Space, None)
  else
    let line = Stream.string stream and pos = Stream.pos stream in
    let stop = numeric_end line pos (at line pos) in
    let next () =
      let pos = Stream.pos stream in
      let ch = at line pos in
      if ch <> -1 then Stream.set_pos stream (pos + 1);
      ch
    in
    if stop <> pos then (
      Stream.set_pos stream stop;
      (Other, Some "number"))
    else
      let ch = next () in
      match ch with
      | 0x22 ->
          state.lexer <- String;
          token_string stream state
      | 0x28 -> (Open, Some "bracket")
      | 0x29 -> (Close, Some "bracket")
      | 0x3b ->
          Stream.skip_to_end stream;
          (Space, Some "comment")
      | 0x27 | 0x60 | 0x2c | 0x40 -> (Other, None)
      | 0x7c | 0x5c ->
          Stream.set_pos stream pos;
          read_symbol stream state line;
          (Symbol, Some "variableName")
      | 0x23 -> (
          match next () with
          | 0x28 -> (Open, Some "bracket")
          | 0x2b | 0x2d | 0x3d | 0x2e | 0x27 -> (Other, None)
          | 0x7c -> token_comment stream state 1
          | 0x3a ->
              read_symbol stream state line;
              (Other, Some "meta")
          | 0x5c ->
              let ch = next () in
              if digit ch || within 0x41 0x5a ch || within 0x61 0x7a ch then
                read_symbol stream state line;
              (Other, Some "string.special")
          | ch when digit ch ->
              let stop = skip line (Stream.pos stream) digit in
              if at line stop = 0x23 then (
                Stream.set_pos stream (stop + 1);
                (Other, None))
              else (Other, Some "error")
          | _ -> (Other, Some "error"))
      | _ ->
          read_symbol stream state line;
          let word = Stream.current stream in
          let first = at word 0 in
          let single ch = first = ch && Text.length word = 1 in
          if single 0x2e then (Other, None)
          else
            let style =
              if single 0x74 || first = 0x3a || Text.equal word nil then "atom"
              else if
                state.last = Open
                && (Mode.test special_form word || Mode.test assume_body word)
              then "keyword"
              else if first = 0x26 then "variableName.special"
              else "variableName"
            in
            (Symbol, Some style)

let token stream state =
  let context = state.context in
  if Stream.sol stream && (context.indent = Unset || context.indent = Next) then
    context.indent <- Column (context.start + 1);
  let kind, style =
    match state.lexer with
    | Base -> base stream state
    | String -> token_string stream state
    | Bar_symbol ->
        read_symbol stream state (Stream.string stream);
        (Symbol, Some "variableName")
    | Comment depth -> token_comment stream state depth
  in
  state.structural_bracket <- kind = Open || kind = Close;
  if kind <> Space then (
    let context = state.context in
    (match context.indent with
    | Unset ->
        let indent =
          if kind = Symbol && Mode.test assume_body (Stream.current stream) then
            Column (context.start + Stream.indent_unit stream)
          else Next
        in
        context.indent <- indent
    | Next -> context.indent <- Column (Stream.column stream)
    | Column _ -> ());
    state.last <- kind);
  (match kind with
  | Open ->
      state.parents <- state.context :: state.parents;
      state.context <- { start = Stream.column stream; indent = Unset }
  | Close -> (
      match state.parents with
      | [] -> ()
      | context :: parents ->
          state.context <- context;
          state.parents <- parents)
  | _ -> ());
  style

let common_lisp =
  Mode.Parser.create ~name:"commonlisp"
    ~start_state:(fun _ ->
      {
        lexer = Base;
        last = Other;
        structural_bracket = false;
        context = { start = 0; indent = Column 0 };
        parents = [];
      }) (* The upstream default copier shares the current and parent frames. *)
    ~token_ends_in_bracket:(fun state -> state.structural_bracket)
    ~copy_state:(fun state -> { state with lexer = state.lexer })
    ~indent:(fun state _ ~unit_width:_ ->
      Some
        (match state.context.indent with
        | Column column -> column
        | Unset | Next -> state.context.start + 1))
    ~language_data:
      (Mode.data ~line:";;" ~block:("#|", "|#")
         ~close_brackets:[ "("; "["; "{"; "\"" ] [])
    token
