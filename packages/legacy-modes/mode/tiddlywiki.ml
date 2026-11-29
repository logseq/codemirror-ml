(* Ported from @codemirror/legacy-modes 6.5.5, mode/tiddlywiki.js
   at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type delimiter = Comment | Strong | Emphasis | Underline | Strike
type inline_probe = { line : Text.t; from : int; stop : int }

type tokenizer =
  | Base
  | Delimited of delimiter
  | Block_code
  | Inline_code of inline_probe option
  | Macro

type state = { mutable tokenizer : tokenizer }

let start_state _ = { tokenizer = Base }

let copy_state state =
  let tokenizer =
    match state.tokenizer with
    | Inline_code _ -> Inline_code None
    | tokenizer -> tokenizer
  in
  { tokenizer }

(* The upstream word and URL patterns use ASCII character classes. Here a
   non-ASCII or absent code unit matches none of those classes. *)
let ascii_at line index =
  if index < 0 || index >= Text.length line then '\000'
  else
    let unit = Text.get line index in
    if unit < 0x80 then Char.chr unit else '\000'

let rec scan_while line predicate index =
  if predicate (ascii_at line index) then scan_while line predicate (index + 1)
  else index

let consume_while stream line predicate =
  Stream.set_pos stream (scan_while line predicate (Stream.pos stream))

let rec matches_ascii line index literal fold_case i =
  if i = String.length literal then true
  else
    let ch = ascii_at line (index + i) in
    let ch = if fold_case then Char.lowercase_ascii ch else ch in
    ch = literal.[i] && matches_ascii line index literal fold_case (i + 1)

let matches_at ?(fold_case = false) line index literal =
  matches_ascii line index literal fold_case 0

let whole_line line literal =
  Text.length line = String.length literal && matches_at line 0 literal

let slice_index line index =
  let length = Text.length line in
  if index < 0 then max 0 (length + index) else min length index

let advance stream =
  if not (Stream.eol stream) then Stream.set_pos stream (Stream.pos stream + 1)

let eat stream line ch =
  let pos = Stream.pos stream in
  if ascii_at line pos = ch then (
    Stream.set_pos stream (pos + 1);
    true)
  else false

let is_digit = function '0' .. '9' -> true | _ -> false

let is_word = function
  | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true
  | _ -> false

let is_word_tail ch = is_word ch || ch = '$'
let is_space_name ch = is_word ch || ch = '-'
let is_hyphen ch = ch = '-'

let is_url_end = function
  | 'a' .. 'z'
  | 'A' .. 'Z'
  | '0' .. '9'
  | '+' | '&' | '@' | '#' | '/' | '%' | '=' | '~' | '_' | '|' | '$' ->
      true
  | _ -> false

let is_url_punctuation = function
  | '-' | '?' | '!' | ':' | ',' | '.' | ';' -> true
  | _ -> false

let eat_url stream line =
  let from = Stream.pos stream in
  let starts literal = matches_at ~fold_case:true line from literal in
  let body =
    if starts "ttps://" then from + 7
    else if starts "ttp://" || starts "ile://" then from + 6
    else if starts "tp://" then from + 5
    else from
  in
  if body = from then false
  else
    let rec scan index last_end =
      let ch = ascii_at line index in
      if is_url_end ch then scan (index + 1) (index + 1)
      else if is_url_punctuation ch then scan (index + 1) last_end
      else last_end
    in
    let stop = scan body body in
    if stop = body then false
    else (
      Stream.set_pos stream stop;
      true)

let macro_keywords =
  let words =
    [
      "allTags";
      "closeAll";
      "list";
      "newJournal";
      "newTiddler";
      "permaview";
      "saveChanges";
      "search";
      "slider";
      "tabs";
      "tag";
      "tagging";
      "tags";
      "tiddler";
      "timeline";
      "today";
      "version";
      "option";
      "with";
      "filter";
    ]
  in
  let longest =
    List.fold_left (fun n word -> max n (String.length word)) 0 words
  in
  let by_length = Array.make (longest + 1) [] in
  List.iter
    (fun word ->
      let length = String.length word in
      by_length.(length) <- word :: by_length.(length))
    words;
  by_length

let token_macro stream state line =
  let start = slice_index line (Stream.start stream) in
  let pos = Stream.pos stream in
  if slice_index line pos - start = 2 && matches_at line start "<<" then
    Some "meta"
  else if Stream.eol stream || pos < 0 then (
    advance stream;
    state.tokenizer <- Base;
    None)
  else
    let ch = ascii_at line pos in
    advance stream;
    if ch = '>' && eat stream line '>' then (
      state.tokenizer <- Base;
      Some "meta")
    else (
      consume_while stream line is_word_tail;
      let length = Stream.pos stream - start in
      if
        length >= 0
        && length < Array.length macro_keywords
        && List.exists (matches_at line start) macro_keywords.(length)
      then Some "keyword"
      else None)

let token_delimited stream state line delimiter =
  let first, last, style =
    match delimiter with
    | Comment -> ('%', '/', Some "comment")
    | Strong -> ('\'', '\'', Some "strong")
    | Emphasis -> ('/', '/', Some "emphasis")
    | Underline -> ('_', '_', Some "link")
    | Strike -> ('-', '-', Some "deleted")
  in
  let length = Text.length line in
  let rec scan index maybe_end =
    if index < length then
      if index < 0 then Stream.set_pos stream (index + 1)
      else
        let ch = ascii_at line index in
        if maybe_end && ch = last then (
          Stream.set_pos stream (index + 1);
          state.tokenizer <- Base)
        else scan (index + 1) (ch = first)
    else Stream.set_pos stream index
  in
  scan (Stream.pos stream) false;
  style

let start_delimited stream state line delimiter =
  state.tokenizer <- Delimited delimiter;
  token_delimited stream state line delimiter

let token_block_code stream state line =
  let start = slice_index line (Stream.start stream) in
  let pos = slice_index line (Stream.pos stream) in
  if pos <= start then
    if Stream.sol stream && whole_line line "}}}" then (
      Stream.skip_to_end stream;
      state.tokenizer <- Base)
    else advance stream;
  Some "comment"

let probe_inline_code stream state line pos =
  let from = slice_index line pos in
  let length = Text.length line in
  let miss stop =
    if pos = from && pos + 1 < stop then
      state.tokenizer <- Inline_code (Some { line; from; stop })
    else state.tokenizer <- Inline_code None;
    advance stream
  in
  let rec scan index =
    if index = length then miss index
    else
      match Text.get line index with
      | 0x000a | 0x000d | 0x2028 | 0x2029 -> miss index
      | 0x007d when matches_at line index "}}}" ->
          Stream.set_pos stream (pos + (index + 3 - from));
          state.tokenizer <- Base
      | _ -> scan (index + 1)
  in
  scan from

let token_inline_code stream state line probe =
  let pos = Stream.pos stream in
  (* A failed /.*?}}}/ probe proves no close starts anywhere before its first
     line terminator. Keep emitting single units there without rescanning. *)
  (match probe with
  | Some miss when miss.line == line && pos >= miss.from && pos < miss.stop ->
      if pos + 1 = miss.stop then state.tokenizer <- Inline_code None;
      advance stream
  | _ -> probe_inline_code stream state line pos);
  Some "comment"

let token_line_start stream state line ch =
  match ch with
  | '{' when whole_line line "{{{" ->
      Stream.skip_to_end stream;
      state.tokenizer <- Block_code;
      Some "comment"
  | '<' when whole_line line "<<<" ->
      Stream.skip_to_end stream;
      Some "quote"
  | ('/' | '*' | '<')
    when whole_line line "/***" || whole_line line "***/"
         || whole_line line "//{{{" || whole_line line "//}}}"
         || whole_line line "<!--{{{-->"
         || whole_line line "<!--}}}-->" ->
      Stream.skip_to_end stream;
      Some "comment"
  | '-'
    when Text.length line >= 4 && scan_while line is_hyphen 1 = Text.length line
    ->
      Stream.skip_to_end stream;
      Some "contentSeparator"
  | '!' ->
      Stream.skip_to_end stream;
      Some "header"
  | '*' | '#' | ';' | ':' | '>' ->
      consume_while stream line (( = ) ch);
      if ch = '>' then Some "quote" else Some "comment"
  | '|' ->
      advance stream;
      Some "header"
  | _ -> None

let token_base stream state line =
  let ch = ascii_at line (Stream.pos stream) in
  let leading =
    if Stream.sol stream then token_line_start stream state line ch else None
  in
  match leading with
  | Some _ -> leading
  | None -> (
      advance stream;
      match ch with
      | '{' when matches_at line (Stream.pos stream) "{{" ->
          Stream.set_pos stream (Stream.pos stream + 2);
          token_inline_code stream state line None
      | ('h' | 'H' | 'f' | 'F') when eat_url stream line -> Some "link"
      | '"' -> Some "string"
      | '~' -> Some "brace"
      | ('[' | ']') when eat stream line ch -> Some "brace"
      | '@' ->
          consume_while stream line is_space_name;
          Some "link"
      | '0' .. '9' ->
          consume_while stream line is_digit;
          Some "number"
      | '/' when eat stream line '%' ->
          start_delimited stream state line Comment
      | '/' when eat stream line '/' ->
          start_delimited stream state line Emphasis
      | '_' when eat stream line '_' ->
          start_delimited stream state line Underline
      | '-' when eat stream line '-' ->
          if ascii_at line (Stream.pos stream) = ' ' then Some "brace"
          else start_delimited stream state line Strike
      | '\'' when eat stream line '\'' ->
          start_delimited stream state line Strong
      | '<' when eat stream line '<' ->
          state.tokenizer <- Macro;
          token_macro stream state line
      | _ ->
          consume_while stream line is_word_tail;
          None)

let token stream state =
  let line = Stream.string stream in
  if Stream.eat_space stream then (
    (match state.tokenizer with
    | Inline_code (Some miss)
      when miss.line != line || Stream.pos stream >= miss.stop ->
        state.tokenizer <- Inline_code None
    | _ -> ());
    None)
  else
    match state.tokenizer with
    | Base -> token_base stream state line
    | Delimited delimiter -> token_delimited stream state line delimiter
    | Block_code -> token_block_code stream state line
    | Inline_code probe -> token_inline_code stream state line probe
    | Macro -> token_macro stream state line

let tiddly_wiki =
  Mode.Parser.create ~name:"tiddlywiki" ~start_state ~copy_state token
