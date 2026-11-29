(* Ported from @codemirror/legacy-modes 6.5.5, mode/groovy.js at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type delimiter = Brace | Bracket | Paren
type quote = Single | Double | Slash

type token =
  | Plain
  | Open of delimiter
  | Close of delimiter
  | Comma
  | Semicolon
  | Colon
  | Dot
  | Arrow
  | Number
  | Operator
  | Meta
  | Property
  | Label
  | Atom
  | Keyword
  | Block_keyword
  | Standalone_keyword
  | Variable
  | String_token
  | Comment

type scanner =
  | Base
  | Quoted of { quote : quote; triple : bool; previous : scanner }
  | Interpolated of { mutable depth : int; previous : scanner }
  | Dereference of scanner
  | Block_comment of scanner

type context_kind = Root | Statement | Delimiter of delimiter
type alignment = Pending | Indented | Aligned

type context = {
  kind : context_kind;
  indented : int;
  column : int;
  mutable alignment : alignment;
  previous : context option;
}

type state = {
  mutable scanner : scanner;
  mutable context : context;
  mutable indented : int;
  mutable last_token : token;
}

let start_state unit_width =
  {
    scanner = Base;
    context =
      {
        kind = Root;
        indented = -unit_width;
        column = 0;
        alignment = Indented;
        previous = None;
      };
    indented = 0;
    last_token = Plain;
  }

(* Upstream's default copy clones the tokenizer array and shares its closures
   and context nodes. The heads belong to each state, while interpolation
   depth and alignment in existing nodes are shared. *)
let copy_state { scanner; context; indented; last_token } =
  { scanner; context; indented; last_token }

let quote_char = function Single -> '\'' | Double -> '"' | Slash -> '/'
let closing_char = function Brace -> '}' | Bracket -> ']' | Paren -> ')'

let unit_at text index =
  if index >= 0 && index < Text.length text then Text.get text index else -1

let peek stream = unit_at (Stream.string stream) (Stream.pos stream)

(* End of line and non-ASCII units take the same fallback as a NUL. *)
let ascii unit = if unit >= 0 && unit <= 127 then Char.chr unit else '\000'

let eat_char stream ch =
  let pos = Stream.pos stream in
  if unit_at (Stream.string stream) pos = Char.code ch then (
    Stream.set_pos stream (pos + 1);
    true)
  else false

let rec scan_while predicate text pos =
  if predicate (unit_at text pos) then scan_while predicate text (pos + 1)
  else pos

let eat_while stream predicate =
  Stream.set_pos stream
    (scan_while predicate (Stream.string stream) (Stream.pos stream))

let is_digit ch = ch >= Char.code '0' && ch <= Char.code '9'
let is_lower ch = ch >= Char.code 'a' && ch <= Char.code 'z'

(* ECMAScript regexp character classes here have no flags. *)
let is_word ch =
  is_digit ch || is_lower ch
  || (ch >= Char.code 'A' && ch <= Char.code 'Z')
  || ch = Char.code '_'

let is_identifier ch = is_word ch || ch = Char.code '$'
let is_annotation ch = is_identifier ch || ch = Char.code '.'
let is_number_tail ch = is_word ch || ch = Char.code '.'

let is_operator_char = function
  | '+' | '-' | '*' | '&' | '%' | '=' | '<' | '>' | '|' | '~' -> true
  | _ -> false

let is_operator_tail unit = is_operator_char (ascii unit)

let keywords =
  let entries token words =
    List.map (fun word -> (word, token)) (String.split_on_char ' ' words)
  in
  let table =
    Array.of_list
      (entries Keyword
         "abstract as assert boolean byte case char const default double \
          extends final float goto implements import in instanceof int long \
          native new package private protected public short static strictfp \
          super synchronized threadsafe throw throws transient void volatile"
      @ entries Block_keyword
          "catch class def do else enum finally for if interface switch trait \
           try while"
      @ entries Standalone_keyword "return break continue"
      @ entries Atom "null true false this")
  in
  Array.sort (fun (left, _) (right, _) -> String.compare left right) table;
  table

let rec compare_word line stop word index word_index =
  if index = stop then Int.compare word_index (String.length word)
  else if word_index = String.length word then 1
  else
    let order =
      Int.compare (Text.get line index) (Char.code word.[word_index])
    in
    if order <> 0 then order
    else compare_word line stop word (index + 1) (word_index + 1)

let rec lookup_keyword line from stop first last =
  if first = last then Variable
  else
    let mid = first + ((last - first) / 2) in
    let word, token = keywords.(mid) in
    let order = compare_word line stop word from 0 in
    if order = 0 then token
    else if order < 0 then lookup_keyword line from stop first mid
    else lookup_keyword line from stop (mid + 1) last

let identifier_token stream =
  let line = Stream.string stream in
  let from = max 0 (Stream.start stream) in
  let stop = Stream.pos stream in
  if from >= stop || not (is_lower (unit_at line from)) then Variable
  else lookup_keyword line from stop 0 (Array.length keywords)

let expect_expression ~newline = function
  | Plain | Operator | Arrow | Dot | Open _ | Comma | Semicolon | Colon
  | Block_keyword | Keyword | Label ->
      true
  | Standalone_keyword -> not newline
  | _ -> false

let scan_quoted stream state quote triple previous =
  let line = Stream.string stream in
  let length = Text.length line in
  let delimiter = Char.code (quote_char quote) in
  let rec scan index escaped =
    if index >= length then (
      Stream.set_pos stream length;
      if not triple then state.scanner <- previous)
    else
      let ch = Text.get line index in
      if (not escaped) && ch = delimiter then
        if not triple then (
          Stream.set_pos stream (index + 1);
          state.scanner <- previous)
        else if
          unit_at line (index + 1) = delimiter
          && unit_at line (index + 2) = delimiter
        then (
          Stream.set_pos stream (index + 3);
          state.scanner <- previous)
        else scan (index + 1) false
      else if (not escaped) && quote = Double && ch = Char.code '$' then
        let next = unit_at line (index + 1) in
        if next = Char.code '{' then (
          Stream.set_pos stream (index + 2);
          state.scanner <- Interpolated { depth = 1; previous = state.scanner })
        else if is_word next then (
          Stream.set_pos stream (index + 1);
          state.scanner <- Dereference state.scanner)
        else scan (index + 1) false
      else scan (index + 1) ((not escaped) && ch = Char.code '\\')
  in
  scan (Stream.pos stream) false;
  String_token

let start_string stream state quote =
  let ch = quote_char quote in
  let repeated = quote <> Slash && eat_char stream ch in
  let triple = repeated && eat_char stream ch in
  if repeated && not triple then String_token
  else
    let previous = state.scanner in
    state.scanner <- Quoted { quote; triple; previous };
    scan_quoted stream state quote triple previous

let scan_comment stream state previous =
  let line = Stream.string stream in
  let length = Text.length line in
  let rec scan index star =
    if index = length then index
    else
      let ch = Text.get line index in
      if ch = Char.code '/' && star then (
        state.scanner <- previous;
        index + 1)
      else scan (index + 1) (ch = Char.code '*')
  in
  Stream.set_pos stream (scan (Stream.pos stream) false);
  Comment

let operator stream =
  eat_while stream is_operator_tail;
  Operator

let token_base stream state =
  let ch = peek stream in
  if not (Stream.eol stream) then Stream.set_pos stream (Stream.pos stream + 1);
  match ascii ch with
  | '"' -> start_string stream state Double
  | '\'' -> start_string stream state Single
  | '{' -> Open Brace
  | '}' -> Close Brace
  | '[' -> Open Bracket
  | ']' -> Close Bracket
  | '(' -> Open Paren
  | ')' -> Close Paren
  | ',' -> Comma
  | ';' -> Semicolon
  | ':' -> Colon
  | '.' -> Dot
  | '0' .. '9' ->
      (* The upstream /eE/ and /\+\-/ tests run on single code units, so
         neither can consume the exponent suffix. *)
      eat_while stream is_number_tail;
      Number
  | '/' ->
      if eat_char stream '*' then (
        let previous = state.scanner in
        state.scanner <- Block_comment previous;
        scan_comment stream state previous)
      else if eat_char stream '/' then (
        Stream.skip_to_end stream;
        Comment)
      else if expect_expression ~newline:false state.last_token then
        start_string stream state Slash
      else operator stream
  | '-' when eat_char stream '>' -> Arrow
  | '!' | '?' -> operator stream
  | ch when is_operator_char ch -> operator stream
  | '@' ->
      eat_while stream is_annotation;
      Meta
  | _ ->
      eat_while stream is_identifier;
      if state.last_token = Dot then Property
      else if eat_char stream ':' then Label
      else identifier_token stream

let rec scan_token stream state =
  match state.scanner with
  | Base -> token_base stream state
  | Quoted { quote; triple; previous } ->
      scan_quoted stream state quote triple previous
  | Interpolated interpolation -> (
      match ascii (peek stream) with
      | '}' ->
          interpolation.depth <- interpolation.depth - 1;
          if interpolation.depth = 0 then (
            state.scanner <- interpolation.previous;
            scan_token stream state)
          else token_base stream state
      | '{' ->
          interpolation.depth <- interpolation.depth + 1;
          token_base stream state
      | _ -> token_base stream state)
  | Dereference previous ->
      (* Both upstream regexp matches consume input. A dot token can include
         the first word unit, and a variable token can include a trailing dot. *)
      if eat_char stream '.' then (
        if is_identifier (peek stream) then
          Stream.set_pos stream (Stream.pos stream + 1)
        else state.scanner <- previous;
        Plain)
      else if is_identifier (peek stream) then (
        eat_while stream is_identifier;
        if not (eat_char stream '.') then state.scanner <- previous;
        Variable)
      else (
        state.scanner <- previous;
        scan_token stream state)
  | Block_comment previous -> scan_comment stream state previous

let push_context stream state kind =
  state.context <-
    {
      kind;
      indented = state.indented;
      column = Stream.column stream;
      alignment = Pending;
      previous = Some state.context;
    }

let pop_context state =
  let context = state.context in
  match context.previous with
  | None -> ()
  | Some parent ->
      (match context.kind with
      | Delimiter _ -> state.indented <- context.indented
      | _ -> ());
      state.context <- parent

let set_alignment state alignment = state.context.alignment <- alignment

let rec pop_statements state =
  if state.context.kind = Statement then (
    pop_context state;
    pop_statements state)

let update_context stream state token =
  let context = state.context in
  match (token, context.kind) with
  | (Semicolon | Colon), Statement -> pop_context state
  | Arrow, Statement -> (
      match context.previous with
      | Some { kind = Delimiter Brace; _ } ->
          pop_context state;
          set_alignment state Indented
      | _ -> ())
  | Open delimiter, _ -> push_context stream state (Delimiter delimiter)
  | Close Brace, _ ->
      pop_statements state;
      if state.context.kind = Delimiter Brace then pop_context state;
      pop_statements state
  | Close delimiter, Delimiter current when delimiter = current ->
      pop_context state
  | _, (Delimiter Brace | Root) | Block_keyword, Statement ->
      push_context stream state Statement
  | _ -> ()

let style = function
  | Number -> Some "number"
  | Operator -> Some "operator"
  | Meta -> Some "meta"
  | Property | Label -> Some "property"
  | Atom -> Some "atom"
  | Keyword | Block_keyword | Standalone_keyword -> Some "keyword"
  | Variable -> Some "variable"
  | String_token -> Some "string"
  | Comment -> Some "comment"
  | Plain | Open _ | Close _ | Comma | Semicolon | Colon | Dot | Arrow -> None

let token stream state =
  if Stream.sol stream then (
    if state.context.alignment = Pending then set_alignment state Indented;
    state.indented <- Stream.indentation stream;
    if
      state.context.kind = Statement
      && not (expect_expression ~newline:true state.last_token)
    then pop_context state);
  if Stream.eat_space stream then None
  else
    let scanned = scan_token stream state in
    if scanned <> Comment then (
      if state.context.alignment = Pending then set_alignment state Aligned;
      update_context stream state scanned;
      state.last_token <- scanned);
    style scanned

let indent state text_after ~unit_width =
  match state.scanner with
  | Quoted _ | Dereference _ | Block_comment _ -> None
  | Base | Interpolated _ ->
      let context = state.context in
      let context =
        if
          context.kind = Statement
          && not (expect_expression ~newline:true state.last_token)
        then Option.get context.previous
        else context
      in
      let first = ascii (unit_at text_after 0) in
      let closing =
        match context.kind with
        | Delimiter delimiter -> first = closing_char delimiter
        | _ -> false
      in
      Some
        (if context.kind = Statement then
           context.indented + if first = '{' then 0 else unit_width
         else if context.alignment = Aligned then
           context.column + if closing then 0 else 1
         else context.indented + if closing then 0 else unit_width)

let indent_on_input text =
  let last = Text.length text - 1 in
  let ch = ascii (unit_at text last) in
  (* /^\s*[{}]$/ *)
  (ch = '{' || ch = '}')
  && scan_while Stream.is_whitespace_code_unit text 0 = last

let groovy =
  let language_data =
    Mode.data ~line:"//" ~block:("/*", "*/") ~indent_on_input
      ~close_brackets:[ "("; "["; "{"; "'"; "\""; "'''"; "\"\"\"" ]
      []
  in
  Mode.Parser.create ~name:"groovy" ~start_state ~copy_state ~indent
    ~language_data token
