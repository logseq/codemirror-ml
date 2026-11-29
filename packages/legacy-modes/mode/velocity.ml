(* Ported from @codemirror/legacy-modes, mode/velocity.js at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Stream.Text

type quote = Single | Double
type tokenizer = Base | Quoted of quote | Block_comment | Unparsed

type state = {
  mutable tokenizer : tokenizer;
  mutable before_params : bool;
  mutable in_params : bool;
  mutable in_string : bool;
  mutable last_builtin : bool;
}

let start_state _ =
  {
    tokenizer = Base;
    before_params = false;
    in_params = false;
    in_string = false;
    last_builtin = false;
  }

let copy_state state = { state with tokenizer = state.tokenizer }

let keywords =
  [ "#end"; "#else"; "#break"; "#stop"; "#[["; "#]]"; "#{end}"; "#{else}";
    "#{break}"; "#{stop}" ]

let functions =
  [ "#if"; "#elseif"; "#foreach"; "#set"; "#include"; "#parse"; "#macro";
    "#define"; "#evaluate"; "#{if}"; "#{elseif}"; "#{foreach}"; "#{set}";
    "#{include}"; "#{parse}"; "#{macro}"; "#{define}"; "#{evaluate}" ]

let specials =
  [ "$foreach.count"; "$foreach.hasNext"; "$foreach.first"; "$foreach.last";
    "$foreach.topmost"; "$foreach.parent.count"; "$foreach.parent.hasNext";
    "$foreach.parent.first"; "$foreach.parent.last"; "$foreach.parent";
    "$velocityCount"; "$!bodyContent"; "$bodyContent" ]

(* These patterns only distinguish ASCII characters. Keep positions in UTF-16
   and inspect code units in place, including for failed lookaheads. *)
let ascii_at line length index =
  if index < 0 || index >= length then '\000'
  else
    let unit = Text.get line index in
    if unit < 128 then Char.chr unit else '\000'

let is_digit = function '0' .. '9' -> true | _ -> false

let is_word = function
  | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true
  | _ -> false

let is_number_part = function '.' -> true | ch -> is_word ch

let is_variable_part = function
  | '$' | '.' | '{' | '}' | '-' -> true
  | ch -> is_word ch

let is_directive_part = function
  | '$' | '{' | '}' | '@' -> true
  | ch -> is_word ch

let is_operator = function
  | '+' | '-' | '*' | '&' | '%' | '=' | '<' | '>' | '!' | '?' | ':' | '/' | '|' ->
      true
  | _ -> false

let rec skip_while line length predicate index =
  if index < length && predicate (ascii_at line length index) then
    skip_while line length predicate (index + 1)
  else index

let word_mem ?(lowercase = false) line length start stop words =
  let rec equal word index =
    index = String.length word
    ||
    let ch = ascii_at line length (start + index) in
    let ch = if lowercase then Char.lowercase_ascii ch else ch in
    ch = word.[index] && equal word (index + 1)
  in
  List.exists (fun word -> stop - start = String.length word && equal word 0) words

let slice_index length index =
  if index < 0 then max 0 (length + index) else min length index

let is_custom_directive line length start stop =
  let name = if ascii_at line length (start + 1) = '@' then start + 2 else start + 1 in
  let name_end = skip_while line stop is_word name in
  name_end > name && skip_while line stop (( = ) ' ') name_end = stop
  && not (word_mem ~lowercase:true line length start stop functions)

let scan_string stream state line length quote pos =
  let delimiter = match quote with Single -> '\'' | Double -> '"' in
  let rec scan index escaped =
    if index >= length then Stream.set_pos stream index
    else
      let ch = ascii_at line length index in
      let next = index + 1 in
      if ch = delimiter && not escaped then (
        Stream.set_pos stream next;
        state.tokenizer <- Base)
      else if quote = Double && not escaped && ascii_at line length next = '$'
      then (
        Stream.set_pos stream next;
        state.in_string <- true;
        state.tokenizer <- Base)
      else scan next (not escaped && ch = '\\')
  in
  scan pos false;
  Some "string"

let scan_block_comment stream state line length pos =
  let rec scan index after_star =
    if index >= length then Stream.set_pos stream index
    else
      let ch = ascii_at line length index in
      if ch = '#' && after_star then (
        Stream.set_pos stream (index + 1);
        state.tokenizer <- Base)
      else scan (index + 1) (ch = '*')
  in
  if pos < 0 then Stream.set_pos stream (pos + 1) else scan pos false;
  Some "comment"

let scan_unparsed stream state line length pos =
  let rec scan index brackets =
    if index >= length then Stream.set_pos stream index
    else
      match ascii_at line length index with
      | '#' when brackets = 2 ->
          Stream.set_pos stream (index + 1);
          state.tokenizer <- Base
      | ']' -> scan (index + 1) (brackets + 1)
      | ' ' -> scan (index + 1) brackets
      | _ -> scan (index + 1) 0
  in
  if pos < 0 then Stream.set_pos stream (pos + 1) else scan pos 0;
  Some "meta"

let scan_word stream state line length pos =
  let pos = skip_while line length is_directive_part pos in
  Stream.set_pos stream pos;
  let stop = slice_index length pos in
  let start = min stop (slice_index length (Stream.start stream)) in
  let directive = ascii_at line length start = '#' in
  if directive && word_mem line length start stop keywords then Some "keyword"
  else if
    directive
    && (word_mem line length start stop functions
       || (ascii_at line length pos = '('
          && is_custom_directive line length start stop))
  then (
    state.before_params <- true;
    state.last_builtin <- false;
    Some "keyword")
  else if state.in_string then (
    state.last_builtin <- false;
    Some "string")
  else if
    state.last_builtin && pos > stop - start
    && ascii_at line length (pos - (stop - start) - 1) = '.'
  then
    Some "builtin"
  else (
    state.last_builtin <- false;
    None)

let scan_hash stream state line length pos =
  let next = ascii_at line length pos in
  if next = '*' then (
    state.last_builtin <- false;
    state.tokenizer <- Block_comment;
    scan_block_comment stream state line length (pos + 1))
  else if next = '#' then (
    state.last_builtin <- false;
    Stream.skip_to_end stream;
    Some "comment")
  else
    let first = skip_while line length (( = ) ' ') pos in
    let second =
      if ascii_at line length first = '[' then
        skip_while line length (( = ) ' ') (first + 1)
      else first
    in
    if second > first && ascii_at line length second = '[' then (
      state.last_builtin <- false;
      state.tokenizer <- Unparsed;
      scan_unparsed stream state line length (second + 1))
    else scan_word stream state line length pos

let token_base stream state line length start =
  let before_params = state.before_params in
  state.before_params <- false;
  let ch = ascii_at line length start in
  let pos = if start < length then start + 1 else start in
  let begin_string quote =
    state.tokenizer <- Quoted quote;
    scan_string stream state line length quote pos
  in
  match ch with
  | '\'' when not state.in_string && state.in_params ->
      state.last_builtin <- false;
      begin_string Single
  | '"' ->
      state.last_builtin <- false;
      if state.in_string then (
        state.in_string <- false;
        Stream.set_pos stream pos;
        Some "string")
      else if state.in_params then begin_string Double
      else (
        Stream.set_pos stream pos;
        None)
  | '[' | ']' | '{' | '}' | '(' | ')' | ',' | ';' | '.' ->
      if ch = '(' && before_params then state.in_params <- true
      else if ch = ')' then (
        state.in_params <- false;
        state.last_builtin <- true);
      Stream.set_pos stream pos;
      None
  | ch when is_digit ch ->
      state.last_builtin <- false;
      Stream.set_pos stream (skip_while line length is_number_part pos);
      Some "number"
  | '#' -> scan_hash stream state line length pos
  | '$' ->
      let body = if ascii_at line length pos = '!' then pos + 1 else pos in
      let stop = skip_while line length is_variable_part body in
      Stream.set_pos stream stop;
      if word_mem line length (slice_index length (Stream.start stream)) stop specials
      then
        Some "keyword"
      else (
        state.last_builtin <- true;
        state.before_params <- true;
        Some "builtin")
  | ch when is_operator ch ->
      state.last_builtin <- false;
      Stream.set_pos stream (skip_while line length is_operator pos);
      Some "operator"
  | _ -> scan_word stream state line length pos

let token stream state =
  if Stream.eat_space stream then None
  else
    let line = Stream.string stream in
    let length = Text.length line and pos = Stream.pos stream in
    match state.tokenizer with
    | Base -> token_base stream state line length pos
    | Quoted quote -> scan_string stream state line length quote pos
    | Block_comment -> scan_block_comment stream state line length pos
    | Unparsed -> scan_unparsed stream state line length pos

let velocity =
  Mode.Parser.create ~name:"velocity" ~start_state ~copy_state
    ~language_data:(Mode.data ~line:"##" ~block:("#*", "*#") [])
    token
