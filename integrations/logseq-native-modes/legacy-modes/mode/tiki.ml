(* Ported from @codemirror/legacy-modes 6.5.5, mode/tiki.js, at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type block = Table | Center | Box | No_parse
type quote = Single | Double
type tokenizer = Text | Block of block | Plugin | Quoted of quote | Unquoted
type state = { mutable tokenizer : tokenizer }

let single_quote = Mode.text "'"
let double_quote = Mode.text "\""
let underline_tail = Mode.text "=="
let no_parse_tail = Mode.text "np~"

(* Use -1 for a missing code unit so that NUL remains an ordinary character. *)
let unit_at text pos =
  if pos < 0 || pos >= Text.length text then -1 else Text.get text pos

let peek stream = unit_at (Stream.string stream) (Stream.pos stream)

let next stream =
  let pos = Stream.pos stream in
  let text = Stream.string stream in
  if pos >= Text.length text then -1
  else (
    Stream.set_pos stream (pos + 1);
    unit_at text pos)

let eat stream ch =
  if peek stream = Char.code ch then (
    Stream.set_pos stream (Stream.pos stream + 1);
    true)
  else false

let skip_while stream accepts =
  let text = Stream.string stream in
  let length = Text.length text in
  let rec scan pos =
    if pos >= 0 && pos < length && accepts (Text.get text pos) then
      scan (pos + 1)
    else pos
  in
  Stream.set_pos stream (scan (Stream.pos stream))

(* Tiki uses fixed ASCII terminators of at most five units. Check each
   candidate in place, without creating a slice or a search table per token. *)
let scan_to stream delimiter =
  let text = Stream.string stream in
  let length = Text.length text and width = String.length delimiter in
  let start = Stream.pos stream in
  let rec matches at i =
    i = width
    || (Text.get text (at + i) = Char.code delimiter.[i] && matches at (i + 1))
  in
  let rec scan pos =
    if pos > length - width then (
      if start < length then Stream.skip_to_end stream;
      false)
    else
      (* StringStream.match uses JS substr for string patterns. *)
      let at = if pos < 0 then max 0 (length + pos) else pos in
      if at <= length - width && matches at 0 then (
        Stream.set_pos stream (pos + width);
        true)
      else scan (pos + 1)
  in
  scan start

let inline stream delimiter style =
  ignore (scan_to stream delimiter);
  style

let in_block stream state block =
  let delimiter, style =
    match block with
    | Table -> ("||", Some "comment")
    | Center -> ("::", Some "comment")
    | Box -> ("^", Some "tw-box")
    | No_parse -> ("~/np~", Some "meta")
  in
  if scan_to stream delimiter then state.tokenizer <- Text;
  style

let start_block stream state block =
  state.tokenizer <- Block block;
  in_block stream state block

let keyword_unit = function
  | 0x3d | 0x22 | 0x27 | 0x2f | 0x3f -> false
  | unit -> not (Stream.is_whitespace_code_unit unit)

let name_unit = function 0x28 | 0x7d -> false | unit -> keyword_unit unit

let in_quoted stream state quote =
  let delimiter =
    match quote with Single -> single_quote | Double -> double_quote
  in
  if Stream.skip_to stream delimiter then (
    Stream.set_pos stream (Stream.pos stream + 1);
    state.tokenizer <- Plugin)
  else if not (Stream.eol stream) then Stream.skip_to_end stream;
  Some "string"

let in_unquoted stream state =
  let text = Stream.string stream in
  let length = Text.length text in
  let rec scan pos current =
    if pos < length then
      let next_pos = pos + 1 in
      let next = unit_at text next_pos in
      if
        current = 0x20 || current = 0x2c || next = 0x20 || next = 0x29
        || next = 0x7d
      then (
        Stream.set_pos stream next_pos;
        state.tokenizer <- Plugin)
      else scan next_pos next
    else Stream.set_pos stream pos
  in
  let start = Stream.pos stream in
  scan start (unit_at text start);
  Some "string"

let in_plugin stream state =
  match next stream with
  | 0x7d ->
      state.tokenizer <- Text;
      Some "tag"
  | 0x28 | 0x29 -> Some "bracket"
  | 0x3d ->
      ignore (eat stream '>');
      (match peek stream with
      | 0x22 | 0x27 -> ()
      | _ -> state.tokenizer <- Unquoted);
      Some "operator"
  | (0x22 | 0x27) as unit ->
      let quote = if unit = 0x22 then Double else Single in
      state.tokenizer <- Quoted quote;
      in_quoted stream state quote
  | _ ->
      skip_while stream keyword_unit;
      Some "keyword"

let in_text stream state =
  let sol = Stream.sol stream in
  match next stream with
  | 0x7b ->
      ignore (eat stream '/');
      ignore (Stream.eat_space stream);
      skip_while stream name_unit;
      state.tokenizer <- Plugin;
      Some "tag"
  | 0x5f when eat stream '_' -> inline stream "__" (Some "strong")
  | 0x27 when eat stream '\'' -> inline stream "''" (Some "em")
  | 0x28 when eat stream '(' -> inline stream "))" (Some "link")
  | 0x5b -> inline stream "]" (Some "url")
  | 0x7c when eat stream '|' -> start_block stream state Table
  | 0x2d when eat stream '=' -> inline stream "=-" (Some "header string")
  | 0x2d when eat stream '-' -> inline stream "--" (Some "error tw-deleted")
  | 0x3d when Stream.match_string stream underline_tail ->
      inline stream "===" (Some "tw-underline")
  | 0x3a when eat stream ':' -> start_block stream state Center
  | 0x5e -> start_block stream state Box
  | 0x7e when Stream.match_string stream no_parse_tail ->
      start_block stream state No_parse
  | 0x21 when sol ->
      Stream.skip_to_end stream;
      Some "header string"
  | (0x2a | 0x23 | 0x2b) when sol ->
      Stream.skip_to_end stream;
      Some "tw-listitem bracket"
  | _ -> None

let token stream state =
  if Stream.eat_space stream then None
  else
    match state.tokenizer with
    | Text -> in_text stream state
    | Block block -> in_block stream state block
    | Plugin -> in_plugin stream state
    | Quoted quote -> in_quoted stream state quote
    | Unquoted -> in_unquoted stream state

(* Upstream only assigns a type marker for equals. Its plugin continuations
   never run, and attribute contexts have no start-of-line marker. *)
let indent _state _text_after ~unit_width:_ = Some 0

let tiki =
  Mode.Parser.create ~name:"tiki" ~indent
    ~start_state:(fun _ -> { tokenizer = Text })
    ~copy_state:(fun state -> { tokenizer = state.tokenizer })
    token
