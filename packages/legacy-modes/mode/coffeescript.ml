(* Ported from @codemirror/legacy-modes 6.5.5 at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7, mode/coffeescript.js.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type closer = Paren | Square | Brace
type alignment = Pending | Unaligned | Aligned

type scope =
  | Root
  | Coffee of { offset : int; parent : scope }
  | Bracket of bracket

and bracket = {
  offset : int;
  block_offset : int;
  parent : scope;
  closer : closer;
  align_offset : int;
  mutable alignment : alignment;
}

type delimiter =
  | Single
  | Double
  | Triple_single
  | Triple_double
  | Slash
  | Triple_slash

type tokenizer = Base | Literal of delimiter | Long_comment
type digit_run = { line : Text.t; first : int; stop : int }

type state = {
  mutable tokenizer : tokenizer;
  mutable scope : scope;
  mutable property : bool;
  mutable dedent_on_eol : bool;
  mutable malformed_digits : digit_run option;
}

type style =
  | Plain
  | Indent
  | Dedent
  | Comment
  | Number
  | String
  | Regexp
  | Operator
  | Punctuation
  | Atom
  | Property
  | Keyword
  | Variable
  | Error

(* Match the anchored upstream rules directly in the line. No token or suffix
   copies are needed, and delimiters only inspect a fixed number of code units. *)
let code_at line index =
  if index >= 0 && index < Text.length line then Text.get line index else -1

let code char = Char.code char
let digit ch = ch >= code '0' && ch <= code '9'

let letter ch =
  let lower = ch lor 0x20 in
  lower >= code 'a' && lower <= code 'z'

let hex_digit ch =
  let lower = ch lor 0x20 in
  digit ch || (lower >= code 'a' && lower <= code 'f')

let word_char ch = letter ch || digit ch || ch = code '_'
let identifier_start ch = letter ch || ch = code '_' || ch = code '$'
let identifier_char ch = identifier_start ch || digit ch

let rec scan_while accepts line index =
  if accepts (code_at line index) then scan_while accepts line (index + 1)
  else index

let rec equal_ascii line offset literal index =
  index = String.length literal
  || Text.get line (offset + index) = code literal.[index]
     && equal_ascii line offset literal (index + 1)

let starts_ascii line first limit literal =
  String.length literal <= limit - first && equal_ascii line first literal 0

let matches stream literal =
  let line = Stream.string stream and start = Stream.pos stream in
  if starts_ascii line start (Text.length line) literal then (
    Stream.set_pos stream (start + String.length literal);
    true)
  else false

type word_kind = Word_operator | Constant | Indenting | Common

let word_rules =
  let buckets = Array.make 128 [] in
  let add kind words =
    List.iter
      (fun word ->
        let initial = code word.[0] in
        buckets.(initial) <- (word, kind) :: buckets.(initial))
      words
  in
  add Word_operator
    [ "and"; "or"; "not"; "is"; "isnt"; "in"; "instanceof"; "typeof" ];
  add Constant
    [
      "Infinity";
      "NaN";
      "undefined";
      "null";
      "true";
      "false";
      "on";
      "off";
      "yes";
      "no";
    ];
  add Indenting
    [
      "for";
      "while";
      "loop";
      "if";
      "unless";
      "else";
      "switch";
      "try";
      "catch";
      "finally";
      "class";
    ];
  add Common
    [
      "break";
      "by";
      "continue";
      "debugger";
      "delete";
      "do";
      "of";
      "new";
      "return";
      "then";
      "this";
      "@";
      "throw";
      "when";
      "until";
      "extends";
    ];
  buckets

let rec matching_word line first limit = function
  | [] -> None
  | (word, kind) :: rest ->
      let length = String.length word in
      let stop = first + length in
      if
        starts_ascii line first limit word
        && word_char (code word.[length - 1])
           <> (stop < limit && word_char (Text.get line stop))
      then Some (kind, stop)
      else matching_word line first limit rest

let word_at line first limit =
  let ch = code_at line first in
  if ch >= 0 && ch < Array.length word_rules then
    matching_word line first limit word_rules.(ch)
  else None

let signed_start line from =
  if code_at line from = code '-' then from + 1 else from

let exponent_end ~ignore_case line from =
  let unit = code_at line from in
  let unit = if ignore_case then unit lor 0x20 else unit in
  if unit <> code 'e' then from
  else
    let sign = code_at line (from + 1) in
    let start =
      if sign = code '+' || sign = code '-' then from + 2 else from + 1
    in
    let stop = scan_while digit line start in
    if stop > start then stop else from

let fractional_float line from digits =
  if code_at line digits = code '.' && digit (code_at line (digits + 1)) then
    exponent_end ~ignore_case:true line (scan_while digit line (digits + 1))
  else from

let trailing_dot_float line from =
  let start = signed_start line from in
  let dot = scan_while digit line start in
  if dot > start && code_at line dot = code '.' then
    scan_while digit line (dot + 1)
  else from

let leading_dot_float line from =
  let dot = signed_start line from in
  if code_at line dot = code '.' && digit (code_at line (dot + 1)) then
    scan_while digit line (dot + 1)
  else from

let hex_integer line from =
  let start = signed_start line from in
  if
    code_at line start = code '0'
    && code_at line (start + 1) lor 0x20 = code 'x'
    && hex_digit (code_at line (start + 2))
  then scan_while hex_digit line (start + 2)
  else from

let decimal_integer line from =
  let start = signed_start line from in
  let first = code_at line start in
  if first >= code '1' && first <= code '9' then
    exponent_end ~ignore_case:false line (scan_while digit line (start + 1))
  else from

let zero_integer line from =
  let start = signed_start line from in
  let after = code_at line (start + 1) in
  if
    code_at line start = code '0'
    && not (digit after || after lor 0x20 = code 'x')
  then start + 1
  else from

let number_end state line from =
  let signed = signed_start line from in
  let first = code_at line signed in
  if not (digit first || first = code '.') then from
  else
    let leading_zero = first = code '0' && digit (code_at line (signed + 1)) in
    let already_scanned =
      match state.malformed_digits with
      | Some run -> run.line == line && run.first <= signed && signed < run.stop
      | None -> false
    in
    if leading_zero && already_scanned then from
    else
      let digits = scan_while digit line signed in
      if leading_zero && code_at line digits <> code '.' then (
        (* Each invalid zero is its own token. Remember the digit run so the
           next token can reject that zero without scanning the entire run. *)
        state.malformed_digits <- Some { line; first = signed; stop = digits };
        from)
      else
        (* Each successful rule advances the cursor before the next rule. *)
        let float_end =
          fractional_float line from digits
          |> trailing_dot_float line |> leading_dot_float line
        in
        if float_end > from then
          if code_at line float_end = code '.' then float_end - 1 else float_end
        else
          from |> hex_integer line |> decimal_integer line |> zero_integer line

let operator_width line start =
  let next = code_at line (start + 1) in
  let plus_eq width =
    if code_at line (start + width) = code '=' then width + 1 else width
  in
  match code_at line start with
  | (0x2b | 0x2a | 0x2f) as ch -> if next = ch || next = code '=' then 2 else 1
  | 0x2d ->
      if next = code '-' || next = code '=' || next = code '>' then 2 else 1
  | 0x3d -> if next = code '=' || next = code '>' then 2 else 0
  | 0x3c -> plus_eq (if next = code '<' || next = code '>' then 2 else 1)
  | 0x3e -> plus_eq (if next = code '>' then 2 else 1)
  | 0x25 | 0x26 | 0x7c | 0x5e | 0x21 -> plus_eq 1
  | 0x7e | 0x3f -> 1
  | 0x6f when starts_ascii line start (Text.length line) "or=" -> 3
  | 0x61 when starts_ascii line start (Text.length line) "and=" -> 4
  | _ -> 0

let punctuation_width line start =
  match code_at line start with
  | 0x28 | 0x29 | 0x5b | 0x5d | 0x7b | 0x7d | 0x2c | 0x3a | 0x60 | 0x3d | 0x3b
    ->
      1
  | 0x2e ->
      if code_at line (start + 1) <> code '.' then 1
      else if code_at line (start + 2) <> code '.' then 2
      else 3
  | _ -> 0

let scope_offset = function
  | Root -> 0
  | Coffee { offset; _ } | Bracket { offset; _ } -> offset

let block_offset = function
  | Bracket { block_offset; _ } -> block_offset
  | scope -> scope_offset scope

let push_coffee stream state =
  let parent = state.scope in
  let offset = block_offset parent + Stream.indent_unit stream in
  (match parent with
  | Bracket ({ alignment = Aligned; _ } as bracket) ->
      bracket.alignment <- Unaligned
  | _ -> ());
  state.scope <- Coffee { offset; parent }

let push_bracket stream state closer width =
  let parent = state.scope in
  let outer_offset = block_offset parent in
  let offset = outer_offset + Stream.indent_unit stream in
  (* Braces, like Coffee blocks, establish the baseline for nested scopes. *)
  let block_offset =
    match closer with Brace -> offset | Paren | Square -> outer_offset
  in
  let align_offset = Stream.column stream + width in
  state.scope <-
    Bracket
      {
        offset;
        block_offset;
        parent;
        closer;
        align_offset;
        alignment = Pending;
      }

let rec scope_at_offset wanted scope =
  if scope_offset scope = wanted then Some scope
  else
    match scope with
    | Root -> None
    | Coffee { parent; _ } | Bracket { parent; _ } ->
        scope_at_offset wanted parent

(* A failed dedent is styled as an error only when the leading whitespace
   produced a dedent token. The other callers ignore the failed transition. *)
let dedent stream state =
  match state.scope with
  | Root -> false
  | Bracket { parent; _ } ->
      state.scope <- parent;
      false
  | Coffee _ -> (
      match scope_at_offset (Stream.indentation stream) state.scope with
      | None -> true
      | Some scope ->
          state.scope <- scope;
          false)

let rec outside_coffee = function
  | Coffee { parent; _ } -> outside_coffee parent
  | scope -> scope

let delimiter_text = function
  | Single -> "'"
  | Double -> "\""
  | Triple_single -> "'''"
  | Triple_double -> "\"\"\""
  | Slash -> "/"
  | Triple_slash -> "///"

let literal_style = function Slash | Triple_slash -> Regexp | _ -> String

let scan_literal stream state delimiter =
  let line = Stream.string stream in
  let limit = Text.length line in
  let literal = delimiter_text delimiter in
  let style = literal_style delimiter in
  let rec scan index =
    if index >= limit then (
      if style = Regexp then state.tokenizer <- Base;
      Stream.set_pos stream limit)
    else
      match Text.get line index with
      | 0x5c ->
          let stop = index + 2 in
          if style = Regexp && stop >= limit then Stream.set_pos stream limit
          else scan stop
      | (0x27 | 0x22 | 0x2f) when starts_ascii line index limit literal ->
          state.tokenizer <- Base;
          Stream.set_pos stream (index + String.length literal)
      | _ -> scan (index + 1)
  in
  scan (Stream.pos stream);
  style

let scan_comment stream state =
  let line = Stream.string stream in
  let limit = Text.length line in
  let rec scan index =
    if index = limit then Stream.set_pos stream limit
    else if
      Text.get line index = code '#' && starts_ascii line index limit "###"
    then (
      state.tokenizer <- Base;
      Stream.set_pos stream (index + 3))
    else scan (index + 1)
  in
  scan (Stream.pos stream);
  Comment

(* The upstream dot in /^.*\// stops at an ECMAScript line terminator.
   A successful probe stops at the first slash, which the literal scan reaches. *)
let rec slash_ahead line index =
  match code_at line index with
  | 0x2f -> true
  | -1 | 0x0a | 0x0d | 0x2028 | 0x2029 -> false
  | _ -> slash_ahead line (index + 1)

let scan_base_token stream state =
  let line = Stream.string stream in
  let from = Stream.pos stream in
  let limit = Text.length line in
  let finish style stop =
    Stream.set_pos stream stop;
    style
  in
  let literal delimiter =
    state.tokenizer <- Literal delimiter;
    scan_literal stream state delimiter
  in
  match code_at line from with
  | 0x23 ->
      if matches stream "####" then finish Comment limit
      else if matches stream "###" then (
        state.tokenizer <- Long_comment;
        scan_comment stream state)
      else finish Comment limit
  | 0x27 ->
      if matches stream "'''" then literal Triple_single
      else (
        Stream.set_pos stream (from + 1);
        literal Single)
  | 0x22 ->
      if matches stream "\"\"\"" then literal Triple_double
      else (
        Stream.set_pos stream (from + 1);
        literal Double)
  | 0x2f when matches stream "///" -> literal Triple_slash
  | 0x2f when slash_ahead line (from + 1) ->
      Stream.set_pos stream (from + 1);
      literal Slash
  | _ -> (
      let number_stop = number_end state line from in
      if number_stop > from then finish Number number_stop
      else
        let width = operator_width line from in
        if width > 0 then finish Operator (from + width)
        else
          let width = punctuation_width line from in
          if width > 0 then finish Punctuation (from + width)
          else
            match word_at line from limit with
            | Some (Word_operator, stop) -> finish Operator stop
            | Some (Constant, stop) -> finish Atom stop
            | word -> (
                if
                  code_at line from = code '@'
                  && identifier_start (code_at line (from + 1))
                then
                  finish Property (scan_while identifier_char line (from + 2))
                else if state.property && identifier_start (code_at line from)
                then
                  finish Property (scan_while identifier_char line (from + 1))
                else
                  match word with
                  | Some (_, stop) -> finish Keyword stop
                  | None when identifier_start (code_at line from) ->
                      finish Variable
                        (scan_while identifier_char line (from + 1))
                  | None -> finish Error (min limit (from + 1))))

let scan_base stream state =
  if Stream.sol stream then
    let offset = scope_offset state.scope in
    if Stream.eat_space stream then
      let indentation = Stream.indentation stream in
      if indentation < offset then Dedent
      else
        match state.scope with
        | (Root | Coffee _) when indentation > offset -> Indent
        | _ -> Plain
    else (
      if offset > 0 then ignore (dedent stream state);
      scan_base_token stream state)
  else if Stream.eat_space stream then Plain
  else scan_base_token stream state

let opener = function
  | 0x28 -> Some Paren
  | 0x5b -> Some Square
  | 0x7b -> Some Brace
  | _ -> None

let closer = function
  | 0x29 -> Some Paren
  | 0x5d -> Some Square
  | 0x7d -> Some Brace
  | _ -> None

let lex stream state =
  let style =
    match state.tokenizer with
    | Base -> scan_base stream state
    | Literal delimiter -> scan_literal stream state delimiter
    | Long_comment -> scan_comment stream state
  in
  let line = Stream.string stream in
  let first = Stream.start stream and stop = Stream.pos stream in
  let width = stop - first in
  let is literal =
    width = String.length literal && starts_ascii line first stop literal
  in
  if is "return" then state.dedent_on_eol <- true;
  if style = Indent || (Stream.eol stream && (is "->" || is "=>")) then
    push_coffee stream state;
  let first_code = code_at line first in
  (* String.indexOf also finds the empty string at index zero. The language
     driver calls blank_line for empty lines, but direct token calls can see it. *)
  let opens =
    if width = 0 then Some Square
    else if width = 1 then opener first_code
    else None
  in
  Option.iter (fun bracket -> push_bracket stream state bracket width) opens;
  (match word_at line first stop with
  | Some (Indenting, _) -> push_coffee stream state
  | _ -> ());
  if is "then" then ignore (dedent stream state);
  if style = Dedent && dedent stream state then Error
  else (
    (if width = 0 then state.scope <- outside_coffee state.scope
     else if width = 1 then
       match closer first_code with
       | None -> ()
       | Some closer ->
           state.scope <-
             (match outside_coffee state.scope with
             | Bracket bracket when bracket.closer = closer -> bracket.parent
             | scope -> scope));
    if state.dedent_on_eol && Stream.eol stream then (
      (match state.scope with
      | Coffee { parent; _ } -> state.scope <- parent
      | _ -> ());
      state.dedent_on_eol <- false);
    style)

let token stream state =
  let pending =
    match state.scope with
    | Bracket ({ alignment = Pending; _ } as bracket) ->
        if Stream.sol stream then bracket.alignment <- Unaligned;
        Some bracket
    | _ -> None
  in
  let style = lex stream state in
  (match state.malformed_digits with
  | Some { line; stop; _ }
    when line != Stream.string stream || Stream.pos stream >= stop ->
      state.malformed_digits <- None
  | _ -> ());
  (match style with
  | Plain | Indent | Dedent | Comment -> ()
  | _ ->
      Option.iter (fun bracket -> bracket.alignment <- Aligned) pending;
      let start = Stream.start stream in
      state.property <-
        style = Punctuation
        && Stream.pos stream = start + 1
        && code_at (Stream.string stream) start = code '.');
  match style with
  | Plain | Indent | Dedent -> None
  | Comment -> Some "comment"
  | Number -> Some "number"
  | String -> Some "string"
  | Regexp -> Some "string.special"
  | Operator -> Some "operator"
  | Punctuation -> Some "punctuation"
  | Atom -> Some "atom"
  | Property -> Some "property"
  | Keyword -> Some "keyword"
  | Variable -> Some "variable"
  | Error -> Some "error"

let indent state text ~unit_width:_ =
  let indent =
    match state.tokenizer with
    | Long_comment | Literal _ -> 0
    | Base -> (
        let closing = closer (code_at text 0) in
        let scope =
          match closing with
          | None -> state.scope
          | Some _ -> outside_coffee state.scope
        in
        match scope with
        | Bracket bracket ->
            let closes = closing = Some bracket.closer in
            if bracket.alignment = Aligned then
              bracket.align_offset - if closes then 1 else 0
            else if closes then scope_offset bracket.parent
            else bracket.offset
        | scope -> scope_offset scope)
  in
  Some indent

let coffee_script =
  Mode.Parser.create ~name:"coffeescript"
    ~start_state:(fun _ ->
      {
        tokenizer = Base;
        scope = Root;
        property = false;
        dedent_on_eol = false;
        malformed_digits = None;
      })
    ~copy_state:(fun state -> { state with malformed_digits = None })
    ~indent ~language_data:(Mode.data ~line:"#" []) token
