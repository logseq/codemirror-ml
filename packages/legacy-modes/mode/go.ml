(* Port of CodeMirror Legacy Modes 6.5.5 mode/go.js.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others, MIT license. *)

module Stream = Mode.Stream
module Text = Mode.Text

type scanner = Base | Quoted of int | Block_comment
type context_kind = Top | Case | Delimiter of int
type punctuation = Mark of int | Case_keyword

type context = {
  kind : context_kind;
  indent : int;
  column : int;
  align : bool option;
  parent : context option;
}

type state = {
  mutable scanner : scanner;
  mutable context : context;
  mutable indented : int;
}

let code = Char.code
let is_digit ch = ch >= code '0' && ch <= code '9'

let is_hex ch =
  is_digit ch
  || (ch >= code 'a' && ch <= code 'f')
  || (ch >= code 'A' && ch <= code 'F')

let is_octal ch = ch >= code '0' && ch <= code '7'

let is_ascii_word ch =
  is_digit ch
  || (ch >= code 'A' && ch <= code 'Z')
  || (ch >= code 'a' && ch <= code 'z')
  || ch = code '_'

let identifier_char ch = is_ascii_word ch || ch = code '$' || ch >= 0xa1

let operator = function
  | 0x2b | 0x2d | 0x2a | 0x26 | 0x5e | 0x25 | 0x3a | 0x3d | 0x3c | 0x3e | 0x21
  | 0x7c | 0x2f ->
      true
  | _ -> false

let unit_at text offset =
  if offset < Text.length text then Text.get text offset else -1

let peek stream = unit_at (Stream.string stream) (Stream.pos stream)
let advance stream = Stream.set_pos stream (Stream.pos stream + 1)

let eat stream ch =
  if peek stream = ch then (
    advance stream;
    true)
  else false

let rec skip_while stream predicate =
  let ch = peek stream in
  if ch >= 0 && predicate ch then (
    advance stream;
    skip_while stream predicate)

let vocabulary source =
  let entries = Array.make 128 [] in
  String.split_on_char ' ' source
  |> List.iter (fun word ->
      let first = code word.[0] in
      entries.(first) <- Mode.text word :: entries.(first));
  fun text ->
    let first = Text.get text 0 in
    first < Array.length entries
    && List.exists (Text.equal text) entries.(first)

let keyword =
  vocabulary
    "break case chan const continue default defer else fallthrough for func go \
     goto if import interface map package range return select struct switch \
     type var bool byte complex64 complex128 float32 float64 int8 int16 int32 \
     int64 string uint8 uint16 uint32 uint64 int uint uintptr error rune any \
     comparable"

let atom =
  vocabulary
    "true false iota nil append cap close complex copy delete imag len make \
     new panic print println real recover"

let case = Mode.text "case"
let default = Mode.text "default"

let scan_exponent stream =
  let start = Stream.pos stream in
  match peek stream with
  | 0x65 | 0x45 ->
      advance stream;
      if not (eat stream (code '-')) then ignore (eat stream (code '+'));
      if is_digit (peek stream) then skip_while stream is_digit
      else Stream.set_pos stream start
  | _ -> ()

let scan_number stream first =
  match first with
  | 0x2e ->
      if is_digit (peek stream) then (
        skip_while stream is_digit;
        scan_exponent stream)
  | 0x30 -> (
      let next = unit_at (Stream.string stream) (Stream.pos stream + 1) in
      match peek stream with
      | (0x78 | 0x58) when is_hex next ->
          advance stream;
          skip_while stream is_hex
      | 0x30 when is_octal next ->
          advance stream;
          skip_while stream is_octal
      | _ -> ())
  | _ ->
      skip_while stream is_digit;
      if eat stream (code '.') then skip_while stream is_digit;
      scan_exponent stream

let scan_string stream state quote =
  let raw = quote = code '`' in
  let rec scan escaped =
    let ch = peek stream in
    if ch < 0 then (if not (escaped || raw) then state.scanner <- Base)
    else (
      advance stream;
      if ch = quote && not escaped then state.scanner <- Base
      else scan ((not (raw || escaped)) && ch = code '\\'))
  in
  scan false;
  (Some "string", None)

let scan_comment stream state =
  let rec scan last_star =
    let ch = peek stream in
    if ch >= 0 then (
      advance stream;
      if last_star && ch = code '/' then state.scanner <- Base
      else scan (ch = code '*'))
  in
  scan false;
  (Some "comment", None)

let base stream state =
  let first = peek stream in
  advance stream;
  match first with
  | 0x22 | 0x27 | 0x60 ->
      state.scanner <- Quoted first;
      scan_string stream state first
  | first when is_digit first || first = code '.' ->
      scan_number stream first;
      (Some "number", None)
  | 0x5b | 0x5d | 0x7b | 0x7d | 0x28 | 0x29 | 0x2c | 0x3b | 0x3a ->
      (None, Some (Mark first))
  | 0x2f when eat stream (code '*') ->
      state.scanner <- Block_comment;
      scan_comment stream state
  | 0x2f when eat stream (code '/') ->
      Stream.skip_to_end stream;
      (Some "comment", None)
  | ch when operator ch ->
      skip_while stream operator;
      (Some "operator", None)
  | _ ->
      skip_while stream identifier_char;
      let word = Stream.current stream in
      if keyword word then
        let punctuation =
          if Text.equal word case || Text.equal word default then
            Some Case_keyword
          else None
        in
        (Some "keyword", punctuation)
      else (Some (if atom word then "atom" else "variable"), None)

let push state stream closer =
  state.context <-
    {
      kind = Delimiter closer;
      indent = state.indented;
      column = Stream.column stream;
      align = None;
      parent = Some state.context;
    }

let pop state =
  let context = state.context in
  match context.parent with
  | None -> ()
  | Some parent ->
      (match context.kind with
      | Delimiter _ -> state.indented <- context.indent
      | _ -> ());
      state.context <- parent

let token stream state =
  if Stream.sol stream then (
    let context = state.context in
    let align = if context.align = None then Some false else context.align in
    let kind = if context.kind = Case then Delimiter 0x7d else context.kind in
    if align <> context.align || kind <> context.kind then
      state.context <- { context with align; kind };
    state.indented <- Stream.indentation stream);
  if Stream.eat_space stream then None
  else
    let result, punctuation =
      match state.scanner with
      | Base -> base stream state
      | Quoted quote -> scan_string stream state quote
      | Block_comment -> scan_comment stream state
    in
    match result with
    | Some "comment" -> result
    | _ ->
        let context = state.context in
        if context.align = None then
          state.context <- { context with align = Some true };
        (match punctuation with
        | Some (Mark 0x7b) -> push state stream 0x7d
        | Some (Mark 0x5b) -> push state stream 0x5d
        | Some (Mark 0x28) -> push state stream 0x29
        | Some Case_keyword ->
            state.context <- { state.context with kind = Case }
        | Some (Mark ch) when context.kind = Delimiter ch -> pop state
        | _ -> ());
        result

let start_state unit_width =
  {
    scanner = Base;
    indented = 0;
    context =
      {
        kind = Top;
        indent = -unit_width;
        column = 0;
        align = Some false;
        parent = None;
      };
  }

let copy_state state = { state with scanner = state.scanner }

let starts_word text word =
  let length = Text.length word in
  Text.length text >= length
  && (not (is_ascii_word (unit_at text length)))
  && Text.equal (Text.sub text 0 length) word

let indent state after ~unit_width =
  match state.scanner with
  | Quoted _ | Block_comment -> None
  | Base ->
      let context = state.context in
      let closing = context.kind = Delimiter (unit_at after 0) in
      Some
        (if
           context.kind = Case
           && (starts_word after case || starts_word after default)
         then context.indent
         else if context.align = Some true then
           context.column + if closing then 0 else 1
         else context.indent + if closing then 0 else unit_width)

let indent_on_input = Mode.test (Mode.regexp {|^\s([{}]|case |default\s*:)$|})

let go =
  let language_data =
    Mode.data ~line:"//" ~block:("/*", "*/") ~indent_on_input []
  in
  Mode.Parser.create ~name:"go" ~start_state ~copy_state ~indent ~language_data
    token
