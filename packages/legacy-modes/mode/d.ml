(* Port of CodeMirror Legacy Modes 6.5.5 mode/d.js.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others, MIT license. *)

module Stream = Mode.Stream
module Text = Mode.Text

type scanner = Base | Quoted of int | Comment of int
type context_kind = Top | Statement | Delimiter of int
type punctuation = Mark of int | New_statement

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
let digit ch = ch >= code '0' && ch <= code '9'

let ascii_word ch =
  digit ch
  || (ch >= code 'A' && ch <= code 'Z')
  || (ch >= code 'a' && ch <= code 'z')
  || ch = code '_'

let annotation_char ch = ascii_word ch || ch = code '$'
let identifier_char ch = annotation_char ch || ch >= 0xa1

let operator = function
  | 0x2b | 0x2d | 0x2a | 0x26 | 0x25 | 0x3d | 0x3c | 0x3e | 0x21 | 0x3f | 0x7c
  | 0x2f ->
      true
  | _ -> false

let peek stream =
  let pos = Stream.pos stream in
  let text = Stream.string stream in
  if pos < Text.length text then Text.get text pos else -1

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

let block_words =
  "body catch class do else enum for foreach foreach_reverse if in interface \
   mixin out scope struct switch try union unittest version while with"

let block_keyword = vocabulary block_words

let keyword =
  vocabulary
    ("abstract alias align asm assert auto break case cast cdouble cent cfloat \
      const continue debug default delegate delete deprecated export extern \
      final finally function goto immutable import inout invariant is lazy \
      macro module new nothrow override package pragma private protected \
      public pure ref return shared short static super synchronized template \
      this throw typedef typeid typeof volatile __FILE__ __LINE__ __gshared \
      __traits __vector __parameters " ^ block_words)

let builtin =
  vocabulary
    "bool byte char creal dchar double float idouble ifloat int ireal long \
     real short ubyte ucent uint ulong ushort wchar wstring void size_t \
     sizediff_t"

let atom = vocabulary "exit failure success true false null"

let scan_string stream state quote =
  let rec scan escaped =
    let ch = peek stream in
    if ch < 0 then (if not escaped then state.scanner <- Base)
    else (
      advance stream;
      if ch = quote && not escaped then state.scanner <- Base
      else scan ((not escaped) && ch = code '\\'))
  in
  scan false;
  (Some "string", None)

let scan_comment stream state ending =
  let rec scan maybe_end =
    let ch = peek stream in
    if ch >= 0 then (
      advance stream;
      if ch = code '/' && maybe_end then state.scanner <- Base
      else scan (ch = ending))
  in
  scan false;
  (Some "comment", None)

let open_comment stream state ending =
  state.scanner <- Comment ending;
  scan_comment stream state ending

let number_char ch = ascii_word ch || ch = code '.'

let base stream state =
  let ch = peek stream in
  advance stream;
  match ch with
  | 0x40 ->
      skip_while stream annotation_char;
      (Some "meta", None)
  | 0x22 | 0x27 | 0x60 ->
      state.scanner <- Quoted ch;
      scan_string stream state ch
  | 0x5b | 0x5d | 0x7b | 0x7d | 0x28 | 0x29 | 0x2c | 0x3b | 0x3a | 0x2e ->
      (None, Some (Mark ch))
  | ch when digit ch ->
      skip_while stream number_char;
      (Some "number", None)
  | 0x2f when eat stream (code '+') -> open_comment stream state (code '+')
  | 0x2f when eat stream (code '*') -> open_comment stream state (code '*')
  | 0x2f when eat stream (code '/') ->
      Stream.skip_to_end stream;
      (Some "comment", None)
  | ch when operator ch ->
      skip_while stream operator;
      (Some "operator", None)
  | _ ->
      skip_while stream identifier_char;
      let word = Stream.current stream in
      let block () = if block_keyword word then Some New_statement else None in
      if keyword word then (Some "keyword", block ())
      else if builtin word then (Some "builtin", block ())
      else if atom word then (Some "atom", None)
      else (Some "variable", None)

let parent ctx = Option.value ctx.parent ~default:ctx

let push state stream kind =
  let current = state.context in
  let indent =
    if current.kind = Statement then current.indent else state.indented
  in
  state.context <-
    {
      kind;
      indent;
      column = Stream.column stream;
      align = None;
      parent = Some current;
    }

let pop state =
  let context = state.context in
  (match context.kind with
  | Delimiter _ -> state.indented <- context.indent
  | _ -> ());
  state.context <- parent context

let rec pop_statements state =
  if state.context.kind = Statement then (
    pop state;
    pop_statements state)

let token stream state =
  if Stream.sol stream then (
    if state.context.align = None then
      state.context <- { state.context with align = Some false };
    state.indented <- Stream.indentation stream);
  if Stream.eat_space stream then None
  else
    let result, punctuation =
      match state.scanner with
      | Base -> base stream state
      | Quoted quote -> scan_string stream state quote
      | Comment ending -> scan_comment stream state ending
    in
    match result with
    | Some ("comment" | "meta") -> result
    | _ ->
        let context = state.context in
        if context.align = None then
          state.context <- { context with align = Some true };
        (match punctuation with
        | Some (Mark (0x3b | 0x3a | 0x2c)) when context.kind = Statement ->
            pop state
        | Some (Mark 0x7b) -> push state stream (Delimiter 0x7d)
        | Some (Mark 0x5b) -> push state stream (Delimiter 0x5d)
        | Some (Mark 0x28) -> push state stream (Delimiter 0x29)
        | Some (Mark 0x7d) ->
            pop_statements state;
            if state.context.kind = Delimiter 0x7d then pop state;
            pop_statements state
        | Some (Mark ch) when context.kind = Delimiter ch -> pop state
        | _
          when (context.kind = Delimiter 0x7d || context.kind = Top)
               && punctuation <> Some (Mark 0x3b)
               || (context.kind = Statement && punctuation = Some New_statement)
          ->
            push state stream Statement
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

let indent state after ~unit_width =
  match state.scanner with
  | Quoted _ | Comment _ -> None
  | Base ->
      let first = if Text.length after = 0 then -1 else Text.get after 0 in
      let context = state.context in
      let context =
        if context.kind = Statement && first = code '}' then parent context
        else context
      in
      let closing = context.kind = Delimiter first in
      Some
        (if context.kind = Statement then
           context.indent + if first = code '{' then 0 else unit_width
         else if context.align = Some true then
           context.column + if closing then 0 else 1
         else context.indent + if closing then 0 else unit_width)

let indent_on_input = Mode.test (Mode.regexp {|^\s*[{}]$|})

let d =
  let language_data =
    Mode.data ~line:"//" ~block:("/*", "*/") ~indent_on_input []
  in
  Mode.Parser.create ~name:"d" ~start_state ~copy_state ~indent ~language_data
    token
