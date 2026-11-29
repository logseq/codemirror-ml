(* Ported from @codemirror/legacy-modes at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7, mode/r.js.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type alignment = Pending | Aligned | Unaligned
type group = Braces | Parens | Brackets | Block

type context = Top of int | Nested of frame

and frame = {
  group : group;
  indent : int;
  column : int;
  parent : context;
  alignment : alignment;
  braceless : bool;
  argument_list : bool;
}

type lexer = Base | Quoted of int

type state = {
  mutable lexer : lexer;
  mutable context : context;
  mutable indent : int;
  mutable after_ident : bool;
  mutable brace_miss : (Text.t * int) option;
}

type punctuation = Open of group | Close of group | Semicolon | Plain
type word = Atom | Builtin | Keyword of bool

(* The pinned mode keeps its last base-token punctuation at module scope.
   String continuation tokens read it even across interleaved parsers. *)
let last_punctuation = Atomic.make Plain

let atoms =
  [
    "NULL";
    "NA";
    "Inf";
    "NaN";
    "NA_integer_";
    "NA_real_";
    "NA_complex_";
    "NA_character_";
    "TRUE";
    "FALSE";
  ]

let builtins =
  [ "list"; "quote"; "bquote"; "eval"; "return"; "call"; "parse"; "deparse" ]

let block_keywords = [ "if"; "else"; "repeat"; "while"; "function"; "for" ]
let keywords = block_keywords @ [ "in"; "next"; "break" ]

let words =
  let table = Hashtbl.create 32 in
  let add kind spelling =
    let text = Mode.text spelling in
    let key = (Text.get text 0, Text.length text) in
    let entries = Option.value ~default:[] (Hashtbl.find_opt table key) in
    Hashtbl.replace table key ((text, kind) :: entries)
  in
  List.iter (add Atom) atoms;
  List.iter (add Builtin) builtins;
  List.iter
    (fun word -> add (Keyword (List.mem word block_keywords)) word)
    keywords;
  table

let find_word stream =
  let text = Stream.current stream in
  if Text.length text = 0 then None
  else
    match Hashtbl.find_opt words (Text.get text 0, Text.length text) with
    | None -> None
    | Some entries ->
        List.find_map
          (fun (word, kind) -> if Text.equal text word then Some kind else None)
          entries

let code line pos =
  if pos >= 0 && pos < Text.length line then Text.get line pos else -1

let peek stream = code (Stream.string stream) (Stream.pos stream)

let take stream =
  let unit = peek stream in
  if unit <> -1 then Stream.set_pos stream (Stream.pos stream + 1);
  unit

let accept stream unit =
  if peek stream = unit then (
    Stream.set_pos stream (Stream.pos stream + 1);
    true)
  else false

let rec scan line test pos =
  let unit = code line pos in
  if unit <> -1 && test unit then scan line test (pos + 1) else pos

let eat_while stream test =
  Stream.set_pos stream (scan (Stream.string stream) test (Stream.pos stream))

let digit n = n >= 0x30 && n <= 0x39
let octal n = n >= 0x30 && n <= 0x37
let alpha n = (n >= 0x41 && n <= 0x5a) || (n >= 0x61 && n <= 0x7a)
let word_tail n = alpha n || digit n || n = 0x5f || n = 0x2e

let hex n =
  let lower = n lor 0x20 in
  digit n || (lower >= 0x61 && lower <= 0x66)

let operator = function
  | 0x2b | 0x2d | 0x2a | 0x2f | 0x5e | 0x3c | 0x3e | 0x3d | 0x21 | 0x26 | 0x7c
  | 0x7e | 0x24 | 0x3a ->
      true
  | _ -> false

let follows_if stream =
  let line = Stream.string stream in
  let pos = scan line Stream.is_whitespace_code_unit (Stream.pos stream) in
  code line pos = 0x69
  && code line (pos + 1) = 0x66
  && (pos + 2 = Text.length line
     || Stream.is_whitespace_code_unit (code line (pos + 2)))

let exponent stream ~sign_required =
  let line = Stream.string stream in
  let pos = Stream.pos stream in
  if code line pos = 0x65 then
    let sign = code line (pos + 1) in
    let signed = sign = 0x2b || sign = 0x2d in
    let first = pos + if signed then 2 else 1 in
    if (signed || not sign_required) && digit (code line first) then
      Stream.set_pos stream (scan line digit first)

let numeric_tail stream =
  eat_while stream digit;
  let pos = Stream.pos stream in
  if peek stream = 0x2e && digit (code (Stream.string stream) (pos + 1)) then
    Stream.set_pos stream (scan (Stream.string stream) digit (pos + 1));
  exponent stream ~sign_required:true;
  ignore (accept stream 0x4c)

let dot_keyword stream =
  let line = Stream.string stream in
  let pos = Stream.pos stream in
  match code line pos with
  | -1 | 0x0a | 0x0d | 0x2028 | 0x2029 -> false
  | _ ->
      let next = code line (pos + 1) in
      if next = 0x2e || digit next then (
        let stop = if next = 0x2e then pos + 2 else scan line digit (pos + 1) in
        Stream.set_pos stream stop;
        true)
      else false

let argument_list state =
  match state.context with
  | Nested frame -> frame.argument_list
  | Top _ -> false

let backtick = Mode.text "`"
let percent = Mode.text "%"
let closing_brace = Mode.text "}"
let reverse_assignment = Mode.text "<-"

let token_base stream state =
  match take stream with
  | 0x23 ->
      Stream.skip_to_end stream;
      (Some "comment", Plain)
  | 0x30 when accept stream 0x78 ->
      eat_while stream hex;
      (Some "number", Plain)
  | 0x2e when digit (peek stream) ->
      eat_while stream digit;
      exponent stream ~sign_required:false;
      (Some "number", Plain)
  | unit when digit unit ->
      numeric_tail stream;
      (Some "number", Plain)
  | (0x22 | 0x27) as quote ->
      state.lexer <- Quoted quote;
      (Some "string", Plain)
  | 0x60 ->
      if peek stream <> 0x60 && Stream.skip_to stream backtick then
        ignore (take stream);
      (Some "string.special", Plain)
  | 0x2e when dot_keyword stream -> (Some "keyword", Plain)
  | unit when alpha unit || unit = 0x2e -> (
      eat_while stream word_tail;
      match find_word stream with
      | Some Atom -> (Some "atom", Plain)
      | Some Builtin -> (Some "builtin", Plain)
      | Some (Keyword true) when not (follows_if stream) ->
          (Some "keyword", Open Block)
      | Some (Keyword _) -> (Some "keyword", Plain)
      | None -> (Some "variable", Plain))
  | 0x25 ->
      if Stream.skip_to stream percent then ignore (take stream);
      (Some "variableName.special", Plain)
  | 0x3c
    when accept stream 0x2d || Stream.match_string stream reverse_assignment ->
      (Some "operator", Plain)
  | 0x2d when accept stream 0x3e ->
      ignore (accept stream 0x3e);
      (Some "operator", Plain)
  | 0x3d when argument_list state -> (Some "operator", Plain)
  | 0x24 -> (Some "operator", Plain)
  | unit when operator unit ->
      eat_while stream operator;
      (Some "operator", Plain)
  | 0x7b -> (None, Open Braces)
  | 0x7d -> (None, Close Braces)
  | 0x28 -> (None, Open Parens)
  | 0x29 -> (None, Close Parens)
  | 0x5b -> (None, Open Brackets)
  | 0x5d -> (None, Close Brackets)
  | 0x3b -> (Some "punctuation", Semicolon)
  | _ -> (None, Plain)

let escape_digits stream ~minimum ~maximum test =
  let line = Stream.string stream in
  let start = Stream.pos stream in
  let limit = start + maximum in
  let rec stop pos =
    if pos < limit && test (code line pos) then stop (pos + 1) else pos
  in
  let pos = stop start in
  if pos - start >= minimum then Stream.set_pos stream pos

let brace_escape stream state =
  if not (accept stream 0x7b) then false
  else
    let line = Stream.string stream in
    let pos = Stream.pos stream in
    (* Avoid rescan from later malformed escapes on this line. *)
    match state.brace_miss with
    | Some (previous, from) when previous == line && from <= pos -> false
    | _ ->
        if Stream.skip_to stream closing_brace then (
          ignore (take stream);
          true)
        else (
          state.brace_miss <- Some (line, pos);
          false)

let token_string stream state quote =
  if accept stream 0x5c then (
    (match take stream with
    | 0x78 -> escape_digits stream ~minimum:2 ~maximum:2 hex
    | (0x75 | 0x55) as unit when not (brace_escape stream state) ->
        let width = if unit = 0x75 then 4 else 8 in
        escape_digits stream ~minimum:width ~maximum:width hex
    | unit when octal unit -> escape_digits stream ~minimum:1 ~maximum:2 octal
    | _ -> ());
    Some "string.special")
  else
    let stop =
      scan (Stream.string stream)
        (fun unit -> unit <> quote && unit <> 0x5c)
        (Stream.pos stream)
    in
    Stream.set_pos stream stop;
    if accept stream quote then state.lexer <- Base;
    Some "string"

let pop state (frame : frame) =
  state.indent <- frame.indent;
  state.context <- frame.parent

let push stream state group =
  state.context <-
    Nested
      {
        group;
        indent = state.indent;
        column = Stream.column stream;
        parent = state.context;
        alignment = Pending;
        braceless = false;
        argument_list = group = Parens && state.after_ident;
      }

let begin_line stream state =
  (match state.context with
  | Nested ({ braceless = true; _ } as frame) -> pop state frame
  | Nested ({ alignment = Pending; _ } as frame) ->
      state.context <- Nested { frame with alignment = Unaligned }
  | _ -> ());
  state.indent <- Stream.indentation stream

let update_context stream state style punctuation =
  (match state.context with
  | Nested ({ alignment = Pending; _ } as frame) when style <> Some "comment" ->
      (* Upstream replaces the frame when setting a flag, dropping argList. *)
      state.context <-
        Nested { frame with alignment = Aligned; argument_list = false }
  | _ -> ());
  (match (state.context, punctuation) with
  | ( Nested ({ group = Block; _ } as frame),
      (Semicolon | Open Braces | Close Braces) ) ->
      pop state frame
  | _ -> ());
  match (state.context, punctuation) with
  | _, Open group -> push stream state group
  | Nested frame, Close group when frame.group = group -> pop state frame
  | Nested ({ group = Block; braceless = false; _ } as frame), _
    when style <> Some "comment" ->
      state.context <-
        Nested { frame with braceless = true; argument_list = false }
  | _ -> ()

let token stream state =
  if Stream.sol stream then begin_line stream state;
  let style =
    if Stream.eat_space stream then None
    else
      let style, punctuation =
        match state.lexer with
        | Base ->
            let style, punctuation = token_base stream state in
            Atomic.set last_punctuation punctuation;
            (style, punctuation)
        | Quoted quote ->
            let style = token_string stream state quote in
            (style, Atomic.get last_punctuation)
      in
      update_context stream state style punctuation;
      state.after_ident <- style = Some "variable" || style = Some "keyword";
      style
  in
  if Option.is_some state.brace_miss && Stream.eol stream then
    state.brace_miss <- None;
  style

let indent state after ~unit_width =
  let first = code after 0 in
  let closing = function
    | Nested { group = Braces; _ } -> first = 0x7d
    | Nested { group = Parens; _ } -> first = 0x29
    | Nested { group = Brackets; _ } -> first = 0x5d
    | _ -> false
  in
  let is_closing = closing state.context in
  let delta = if is_closing then 0 else unit_width in
  let context =
    match state.context with
    | Nested { braceless = true; parent; _ } -> parent
    | context -> context
  in
  Some
    (match (state.lexer, context) with
    | Quoted _, _ -> 0
    | Base, Top indent -> indent + delta
    | Base, Nested { group = Block; indent; _ } ->
        indent + if first = 0x7b then 0 else unit_width
    | Base, Nested { alignment = Aligned; column; _ } ->
        column + if is_closing then 0 else 1
    | Base, Nested { indent; _ } -> indent + delta)

let r =
  Mode.Parser.create ~name:"r" ~indent
    ~language_data:
      (Mode.data ~line:"#" ~word_chars:"."
         ~autocomplete:(atoms @ builtins @ keywords)
         [])
    ~start_state:(fun unit_width ->
      {
        lexer = Base;
        context = Top (-unit_width);
        indent = 0;
        after_ident = false;
        brace_miss = None;
      })
    ~copy_state:(fun state -> { state with brace_miss = None })
    token
