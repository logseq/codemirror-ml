(* SPDX-License-Identifier: MIT
   Syntax reference: https://hexdocs.pm/elixir/1.19.5/syntax-reference.html *)

module Stream = Mode.Stream
module Text = Mode.Text

type literal = {
  close : Text.t;
  heredoc : bool;
  interpolate : bool;
  sigil : bool;
  style : string;
}

type context = Literal of literal | Interpolation of int
type state = { mutable contexts : context list }

let peek stream offset =
  let text = Stream.string stream in
  let index = Stream.pos stream + offset in
  if index < Text.length text then Text.get text index else -1

let code = Char.code
let at stream offset c = peek stream offset = code c
let advance stream count = Stream.set_pos stream (Stream.pos stream + count)
let between first last c = code first <= c && c <= code last
let lower = between 'a' 'z'
let upper = between 'A' 'Z'
let letter c = lower c || upper c
let digit = between '0' '9'
let hex c = digit c || between 'a' 'f' c || between 'A' 'F' c
let horizontal_space c = c = code ' ' || c = code '\t'

let take_while stream accepts =
  while accepts (peek stream 0) do
    advance stream 1
  done

let scalar_width stream =
  match Text.code_point_at (Stream.string stream) (Stream.pos stream) with
  | None -> 0
  | Some c -> Text.code_point_size c

let word_category =
  Codemirror_ml_state.Char_category.categorizer ~word_chars:Text.empty

let identifier_width stream ~start =
  let unit = peek stream 0 in
  if letter unit || unit = code '_' || (not start && digit unit) then 1
  else if unit < 0x80 then 0
  else
    let width = scalar_width stream in
    let text = Text.sub (Stream.string stream) (Stream.pos stream) width in
    match word_category text with
    | Word -> width
    | Space | Other -> 0

let take_identifier stream =
  let first = identifier_width stream ~start:true in
  if first = 0 then false
  else (
    let rec tail () =
      let width = identifier_width stream ~start:false in
      if width > 0 then (
        advance stream width;
        tail ())
    in
    advance stream first;
    tail ();
    if at stream 0 '?' || (at stream 0 '!' && not (at stream 1 '=')) then
      advance stream 1;
    true)

let take_digits stream accepts =
  take_while stream accepts;
  while at stream 0 '_' && accepts (peek stream 1) do
    advance stream 1;
    take_while stream accepts
  done

let number stream =
  let base =
    if not (at stream 0 '0') then None
    else
      match peek stream 1 with
      | 0x62 -> Some (between '0' '1')
      | 0x6f -> Some (between '0' '7')
      | 0x78 -> Some hex
      | _ -> None
  in
  (match base with
  | Some accepts when accepts (peek stream 2) ->
      advance stream 2;
      take_digits stream accepts
  | _ ->
      take_digits stream digit;
      if at stream 0 '.' && digit (peek stream 1) then (
        advance stream 1;
        take_digits stream digit;
        if at stream 0 'e' || at stream 0 'E' then (
          let offset = if at stream 1 '+' || at stream 1 '-' then 2 else 1 in
          if digit (peek stream offset) then (
            advance stream offset;
            take_digits stream digit))));
  Some "number"

let keyword = function
  | "def" | "defp" | "defmodule" | "defmacro" | "defmacrop" | "defguard"
  | "defguardp" | "defdelegate" | "defexception" | "defstruct" | "defprotocol"
  | "defimpl" -> Some "definitionKeyword"
  | "if" | "unless" | "case" | "cond" | "with" | "for" | "receive" | "try"
  | "after" | "rescue" | "catch" | "raise" | "reraise" | "throw" | "fn" | "do"
  | "else" | "end" -> Some "controlKeyword"
  | "alias" | "import" | "require" | "use" | "quote" | "unquote"
  | "unquote_splicing" | "super" -> Some "keyword"
  | "and" | "or" | "not" | "in" | "when" -> Some "operatorKeyword"
  | "true" | "false" | "nil" -> Some "atom"
  | _ -> None

(* Longer operators precede shorter ones with the same prefix. *)
let operators =
  List.map Mode.text
    [
      "..//"; "==="; "!=="; "<<<"; ">>>"; "|||"; "&&&"; "^^^"; "~~~"; "<<~";
      "~>>"; "<~>"; "<|>"; "+++"; "---"; "..."; "::"; "=="; "!="; "<="; ">=";
      "&&"; "||"; "=~"; "<>"; "++"; "--"; "**"; ".."; "|>"; "<-"; "->"; "=>";
      "<~"; "~>"; "\\\\"; "//"; "<<"; ">>"; "+"; "-"; "*"; "/"; "="; "<"; ">";
      "!"; "^"; "&"; "|"; "."; "%"; "@";
    ]

let atom_operators = List.map Mode.text [ "%{}"; "{}"; "<<>>" ] @ operators
let interpolation_start = Mode.text "#{"

let begin_literal state ~delimiter ~heredoc ~interpolate ~sigil ~style =
  let closing = Mode.text delimiter in
  state.contexts <- Literal { close = closing; heredoc; interpolate; sigil; style } :: state.contexts

let begin_quote stream state ~interpolate ~sigil ~style =
  let quote = Char.chr (peek stream 0) in
  let heredoc = at stream 1 quote && at stream 2 quote in
  let width = if heredoc then 3 else 1 in
  advance stream width;
  begin_literal state ~delimiter:(String.make width quote) ~heredoc ~interpolate ~sigil ~style;
  Some style

let begins_at_indent stream =
  let text = Stream.string stream in
  let stop = Stream.pos stream in
  let rec test index =
    index = stop || (horizontal_space (Text.get text index) && test (index + 1))
  in
  test 0

let literal_token stream state literal rest =
  let is_end () =
    Stream.match_string ~consume:false stream literal.close
    && (not literal.heredoc || begins_at_indent stream)
  in
  if literal.interpolate && Stream.match_string stream interpolation_start then (
    state.contexts <- Interpolation 0 :: state.contexts;
    Some "punctuation")
  else (
    let rec scan () =
      if Stream.eol stream then ()
      else if at stream 0 '\\' then (
        advance stream 1;
        advance stream (scalar_width stream);
        scan ())
      else if is_end () then (
        advance stream (Text.length literal.close);
        if literal.sigil then take_while stream letter;
        state.contexts <- rest)
      else if literal.interpolate && Stream.match_string ~consume:false stream interpolation_start then ()
      else (
        advance stream (scalar_width stream);
        scan ())
    in
    scan ();
    Some literal.style)

let atom stream state =
  let start = Stream.pos stream in
  advance stream 1;
  if at stream 0 '"' || at stream 0 '\'' then
    begin_quote stream state ~interpolate:true ~sigil:false ~style:"atom"
  else if take_identifier stream || List.exists (Stream.match_string stream) atom_operators then
    Some "atom"
  else (
    Stream.set_pos stream start;
    advance stream (if at stream 1 ':' then 2 else 1);
    Some "operator")

let sigil stream state =
  let start = Stream.pos stream in
  advance stream 1;
  let name = peek stream 0 in
  if lower name then advance stream 1
  else if upper name then take_while stream (fun c -> upper c || digit c);
  let style = if name = code 'r' || name = code 'R' then "regexp" else "string" in
  let interpolate = lower name in
  if Stream.pos stream = start + 1 then (
    Stream.set_pos stream start;
    None)
  else if at stream 0 '"' || at stream 0 '\'' then
    begin_quote stream state ~interpolate ~sigil:true ~style
  else
    match peek stream 0 with
    | (0x28 | 0x5b | 0x7b | 0x3c | 0x2f | 0x7c) as opener ->
        let closer =
          match Char.chr opener with
          | '(' -> ")"
          | '[' -> "]"
          | '{' -> "}"
          | '<' -> ">"
          | '/' -> "/"
          | _ -> "|"
        in
        advance stream 1;
        begin_literal state ~delimiter:closer ~heredoc:false ~interpolate ~sigil:true ~style;
        Some style
    | _ ->
        Stream.set_pos stream start;
        None

let code_token stream state =
  let start = Stream.pos stream in
  match peek stream 0 with
  | 0x23 ->
      Stream.skip_to_end stream;
      Some "lineComment"
  | 0x22 | 0x27 -> begin_quote stream state ~interpolate:true ~sigil:false ~style:"string"
  | 0x3a -> atom stream state
  | 0x40 ->
      advance stream 1;
      if take_identifier stream then Some "attributeName" else Some "operator"
  | 0x3f when peek stream 1 <> -1 ->
      advance stream (if at stream 1 '\\' then 2 else 1);
      advance stream (scalar_width stream);
      Some "character"
  | c when digit c -> number stream
  | c when take_identifier stream ->
      let after_colon = peek stream 1 in
      if at stream 0 ':' && (after_colon = -1 || horizontal_space after_colon) then (
        advance stream 1;
        Some "atom")
      else if upper c then Some "typeName"
      else
        let name = Text.sub (Stream.string stream) start (Stream.pos stream - start) in
        (match Text.to_utf8 name with Ok name -> keyword name | Error _ -> None)
  | c ->
      let sigil_style = if c = code '~' then sigil stream state else None in
      if Option.is_some sigil_style then sigil_style
      else if List.exists (Stream.match_string stream) operators then Some "operator"
      else (
        advance stream (scalar_width stream);
        match Char.chr (if c <= 0xff then c else 0) with
        | '(' | ')' -> Some "paren"
        | '[' | ']' -> Some "squareBracket"
        | '{' | '}' -> Some "brace"
        | ',' | ';' -> Some "separator"
        | _ -> None)

let token stream state =
  match state.contexts with
  | Literal literal :: rest -> literal_token stream state literal rest
  | _ when Stream.eat_space stream -> None
  | Interpolation depth :: rest when at stream 0 '}' ->
      advance stream 1;
      if depth = 0 then (
        state.contexts <- rest;
        Some "punctuation")
      else (
        state.contexts <- Interpolation (depth - 1) :: rest;
        Some "brace")
  | Interpolation depth :: rest when at stream 0 '{' ->
      advance stream 1;
      state.contexts <- Interpolation (depth + 1) :: rest;
      Some "brace"
  | _ -> code_token stream state

let elixir =
  Mode.Parser.create ~name:"elixir"
    ~start_state:(fun _ -> { contexts = [] })
    ~copy_state:(fun state -> { contexts = state.contexts })
    ~language_data:(Mode.data ~line:"#" []) token
