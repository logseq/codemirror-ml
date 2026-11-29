(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type lexer =
  | Base
  | Url
  | Comment of { indentation : int; multiline : bool }
  | Quoted of { quote : int; greedy : bool }
  | Interpolation of lexer

type scope = { offset : int; greatest_offset : int; outer : scope option }

type state = {
  mutable lexer : lexer;
  mutable scopes : scope option;
  mutable indented : bool;
  mutable after_colon : bool;
  mutable previous_property : Text.t option;
  mutable trailing_whitespace : (Text.t * int) option;
}

module Keywords = Hashtbl.Make (struct
  type t = Text.t

  let equal = Text.equal

  let hash text =
    let rec loop i hash =
      if i = Text.length text then hash
      else loop (i + 1) (((hash * 31) + Text.get text i) land 0x3fffffff)
    in
    loop 0 0
end)

let keyword_set words =
  let set = Keywords.create (List.length words) in
  List.iter (fun word -> Keywords.replace set (Mode.text word) ()) words;
  set

let property_keywords = keyword_set Css.keywords.properties
let color_keywords = keyword_set Css.keywords.colors
let value_keywords = keyword_set Css.keywords.values
let font_properties = keyword_set Css.keywords.fonts
let hyphen = Mode.text "-"
let comment_close = Mode.text "*/"
let digit ch = ch >= 48 && ch <= 57
let alpha ch = (ch >= 65 && ch <= 90) || (ch >= 97 && ch <= 122)
let identifier_head ch = alpha ch || ch = 95
let word ch = identifier_head ch || digit ch
let word_hyphen ch = word ch || ch = 45
let decimal ch = digit ch || ch = 46
let space ch = ch = 32
let whitespace = Stream.is_whitespace_code_unit
let hex ch = digit ch || (ch >= 65 && ch <= 70) || (ch >= 97 && ch <= 102)
let at text i = if i < 0 || i >= Text.length text then -1 else Text.get text i
let peek stream = at (Stream.string stream) (Stream.pos stream)

let next stream =
  let ch = peek stream in
  if ch >= 0 then Stream.set_pos stream (Stream.pos stream + 1);
  ch

let rec scan text predicate i =
  if predicate (at text i) then scan text predicate (i + 1) else i

let consume stream predicate =
  let from = Stream.pos stream in
  let stop = scan (Stream.string stream) predicate from in
  Stream.set_pos stream stop;
  stop > from

let starts text from literal =
  let len = String.length literal in
  let rec loop i =
    i = len || (at text (from + i) = Char.code literal.[i] && loop (i + 1))
  in
  loop 0

let accept stream literal =
  let from = Stream.pos stream in
  if starts (Stream.string stream) from literal then (
    Stream.set_pos stream (from + String.length literal);
    true)
  else false

let scan_offset stream predicate =
  scan (Stream.string stream) predicate (Stream.pos stream)

let take_space_word stream =
  let stop = scan_offset stream whitespace in
  if word (at (Stream.string stream) stop) then (
    Stream.set_pos stream (stop + 1);
    true)
  else false

let number stream =
  let text = Stream.string stream in
  let from = Stream.pos stream in
  let start = if at text from = 45 then from + 1 else from in
  let stop = scan text decimal start in
  if stop > start then (
    Stream.set_pos stream stop;
    true)
  else false

let hex_number stream =
  let text = Stream.string stream in
  let from = Stream.pos stream in
  let rec digits n =
    if n = 6 || not (hex (at text (from + n))) then n else digits (n + 1)
  in
  match digits 0 with
  | 6 ->
      Stream.set_pos stream (from + 6);
      true
  | n when n >= 3 ->
      Stream.set_pos stream (from + 3);
      true
  | _ -> false

let unit stream =
  let text = Stream.string stream and from = Stream.pos stream in
  (not (word (at text (from + 2))))
  && (accept stream "px" || accept stream "em" || accept stream "in")

let keywords = [ "true"; "false"; "null"; "auto" ]
let keyword stream = List.exists (accept stream) keywords

let shortcuts ch stream =
  let text = Stream.string stream and from = Stream.pos stream in
  if at text from <> ch then false
  else
    let stop = scan text word_hyphen (from + 1) in
    if stop = from + 1 then false
    else (
      Stream.set_pos stream stop;
      true)

let vendor_prefix stream =
  let text = Stream.string stream and from = Stream.pos stream in
  if at text from <> 45 then false
  else
    let stop = scan text word (from + 1) in
    if stop = from + 1 || at text stop <> 45 then false
    else (
      Stream.set_pos stream (stop + 1);
      true)

let pseudo stream =
  let text = Stream.string stream and from = Stream.pos stream in
  if at text from <> 58 then false
  else
    let from = if at text (from + 1) = 58 then from + 2 else from + 1 in
    if identifier_head (at text from) then (
      Stream.set_pos stream (scan text word_hyphen (from + 1));
      true)
    else false

let operator stream =
  match peek stream with
  | 40 | 41 | 61 | 62 | 60 | 43 | 45 | 47 | 42 | 37 | 59 | 123 | 125 | 58 ->
      ignore (next stream);
      true
  | 33 -> accept stream "!="
  | 97 -> accept stream "and"
  | 111 -> accept stream "or"
  | 110 -> accept stream "not"
  | _ -> false

let indent_directives =
  [
    "@else if";
    "@if";
    "@media";
    "@else";
    "@for";
    "@each";
    "@while";
    "@mixin";
    "@function";
  ]

let at_trailing_whitespace stream state =
  let text = Stream.string stream in
  let pos = Stream.pos stream in
  let len = Text.length text in
  if pos = len then true
  else if not (whitespace (at text pos)) then false
  else
    let start =
      match state.trailing_whitespace with
      | Some (line, start) when text == line -> start
      | _ ->
          let rec first i =
            if whitespace (at text (i - 1)) then first (i - 1) else i
          in
          let start = first len in
          state.trailing_whitespace <- Some (text, start);
          start
    in
    pos >= start

let at_line_end stream state style =
  if at_trailing_whitespace stream state then state.after_colon <- false;
  Some style

let push_scope state stream =
  if not state.indented then (
    state.indented <- true;
    match state.scopes with
    | None -> ()
    | Some scope ->
        let offset = scope.offset + Stream.indent_unit stream in
        state.scopes <-
          Some
            {
              offset;
              greatest_offset = max offset scope.greatest_offset;
              outer = state.scopes;
            })

let dedent state =
  match state.scopes with
  | Some { outer = Some _ as outer; _ } -> state.scopes <- outer
  | _ -> ()

let rec trim_scopes max_indent = function
  | Some scope when scope.offset > max_indent ->
      trim_scopes max_indent scope.outer
  | Some scope when scope.greatest_offset > max_indent ->
      let outer = trim_scopes max_indent scope.outer in
      let greatest_offset =
        match outer with
        | Some outer -> max scope.offset outer.greatest_offset
        | None -> scope.offset
      in
      Some { scope with greatest_offset; outer }
  | scopes -> scopes

let current_word stream =
  Codemirror_unicode.Case.to_lowercase (Stream.current stream)

let start_url stream state =
  if accept stream "url" && peek stream = 40 then (
    state.lexer <- Url;
    true)
  else false

let is_property_value_start ch =
  word ch || ch = 45 || ch = 43 || ch = 36 || ch = 35 || ch = 33 || ch = 40
  || ch = 34 || ch = 39

let classify_first_word stream state =
  let text = Stream.string stream in
  let delimiter = scan_offset stream space in
  match at text delimiter with
  | 58 ->
      let value = scan text space (delimiter + 1) in
      let word = current_word stream in
      if is_property_value_start (at text value) then
        let is_subproperty =
          match state.previous_property with
          | Some prefix ->
              Keywords.mem property_keywords
                (Text.concat [ prefix; hyphen; word ])
          | None -> false
        in
        if is_subproperty then Some "property"
        else if Keywords.mem property_keywords word then (
          state.previous_property <- Some (Text.compact word);
          Some "property")
        else if Keywords.mem font_properties word then Some "property"
        else Some "tag"
      else (
        push_scope state stream;
        state.after_colon <- true;
        state.previous_property <- Some (Text.compact word);
        Some "property")
  | 44 -> Some "tag"
  | _ ->
      push_scope state stream;
      Some "tag"

let first_half stream state ch =
  let classify_prefix =
    if ch = 46 || ch = 35 then (
      ignore (next stream);
      if consume stream word_hyphen then
        Some (if ch = 46 then "qualifier" else "builtin")
      else if peek stream = 35 then Some "tag"
      else None)
    else None
  in
  match classify_prefix with
  | Some _ as style ->
      push_scope state stream;
      style
  | None ->
      if ch = 45 && vendor_prefix stream then Some "meta"
      else if ch = 36 then (
        ignore (next stream);
        ignore (consume stream word_hyphen);
        Some "variable-2")
      else if number stream then Some "number"
      else if unit stream then Some "unit"
      else if keyword stream then Some "keyword"
      else if start_url stream state then Some "atom"
      else if ch = 61 && shortcuts 61 stream then (
        push_scope state stream;
        Some "meta")
      else if ch = 43 && shortcuts 43 stream then Some "meta"
      else (
        if ch = 64 && accept stream "@extend" && not (take_space_word stream)
        then dedent state;
        if List.exists (accept stream) indent_directives then (
          push_scope state stream;
          Some "def")
        else if ch = 64 then (
          ignore (next stream);
          ignore (consume stream word_hyphen);
          Some "def")
        else if consume stream word_hyphen then classify_first_word stream state
        else if ch = 58 then
          if pseudo stream then Some "type"
          else (
            ignore (next stream);
            state.after_colon <- true;
            Some "operator")
        else if operator stream then Some "operator"
        else (
          ignore (next stream);
          None))

let second_half stream state ch =
  let matched_hex =
    if ch = 35 then (
      ignore (next stream);
      hex_number stream)
    else false
  in
  if matched_hex || number stream then at_line_end stream state "number"
  else if unit stream then at_line_end stream state "unit"
  else if keyword stream then at_line_end stream state "keyword"
  else if start_url stream state then at_line_end stream state "atom"
  else if ch = 36 then (
    ignore (next stream);
    ignore (consume stream word_hyphen);
    at_line_end stream state "variable-2")
  else if ch = 33 then (
    ignore (next stream);
    state.after_colon <- false;
    Some (if consume stream word then "keyword" else "operator"))
  else if operator stream then at_line_end stream state "operator"
  else if consume stream word_hyphen then
    let word = current_word stream in
    let style =
      if Keywords.mem value_keywords word then "atom"
      else if Keywords.mem color_keywords word then "keyword"
      else if Keywords.mem property_keywords word then (
        state.previous_property <- Some (Text.compact word);
        "property")
      else "tag"
    in
    at_line_end stream state style
  else if at_trailing_whitespace stream state then (
    state.after_colon <- false;
    None)
  else (
    ignore (next stream);
    None)

let rec base stream state =
  let ch = peek stream in
  if accept stream "/*" then (
    let indentation = Stream.indentation stream in
    state.lexer <- Comment { indentation; multiline = true };
    comment stream state indentation true)
  else if accept stream "//" then (
    let indentation = Stream.indentation stream in
    state.lexer <- Comment { indentation; multiline = false };
    comment stream state indentation false)
  else if accept stream "#{" then (
    state.lexer <- Interpolation Base;
    Some "operator")
  else if ch = 34 || ch = 39 then (
    ignore (next stream);
    state.lexer <- Quoted { quote = ch; greedy = true };
    Some "string")
  else if state.after_colon then second_half stream state ch
  else first_half stream state ch

and comment stream state indentation multiline =
  if Stream.sol stream && Stream.indentation stream <= indentation then (
    state.lexer <- Base;
    base stream state)
  else (
    if multiline && Stream.skip_to stream comment_close then (
      Stream.set_pos stream (Stream.pos stream + 2);
      state.lexer <- Base)
    else Stream.skip_to_end stream;
    Some "comment")

let url stream state =
  match peek stream with
  | 41 ->
      ignore (next stream);
      state.lexer <- Base;
      Some "operator"
  | 40 ->
      ignore (next stream);
      ignore (Stream.eat_space stream);
      Some "operator"
  | (34 | 39) as quote ->
      ignore (next stream);
      state.lexer <- Quoted { quote; greedy = true };
      Some "string"
  | _ ->
      state.lexer <- Quoted { quote = 41; greedy = false };
      Some "string"

let quoted lexer stream state quote greedy =
  let ch = next stream in
  let following = peek stream in
  let previous = at (Stream.string stream) (Stream.pos stream - 2) in
  if (ch <> 92 && following = quote) || (ch = quote && previous <> 92) then (
    if ch <> quote && greedy then ignore (next stream);
    state.lexer <- Base;
    at_line_end stream state "string")
  else if ch = 35 && following = 123 then (
    state.lexer <- Interpolation lexer;
    ignore (next stream);
    Some "operator")
  else Some "string"

let start_state _ =
  {
    lexer = Base;
    scopes = Some { offset = 0; greatest_offset = 0; outer = None };
    after_colon = false;
    indented = false;
    previous_property = None;
    trailing_whitespace = None;
  }

let token stream state =
  if Stream.sol stream then (
    state.indented <- false;
    state.trailing_whitespace <- None);
  let lexer = state.lexer in
  let style =
    match lexer with
    | Base -> base stream state
    | Url -> url stream state
    | Comment { indentation; multiline } ->
        comment stream state indentation multiline
    | Quoted { quote; greedy } -> quoted lexer stream state quote greedy
    | Interpolation enclosing ->
        if peek stream = 125 then (
          ignore (next stream);
          state.lexer <- enclosing;
          Some "operator")
        else base stream state
  in
  let text = Stream.string stream in
  let start = Stream.start stream in
  let len = Stream.pos stream - start in
  if (len = 1 && at text start = 125) || (len = 7 && starts text start "@return")
  then dedent state;
  (if Option.is_some style then
     let max_indent =
       start + if state.indented then Stream.indent_unit stream else 0
     in
     state.scopes <- trim_scopes max_indent state.scopes);
  if Stream.eol stream then state.trailing_whitespace <- None;
  style

let copy_state state = { state with trailing_whitespace = None }
let blank_line state _ = state.trailing_whitespace <- None

let indent state _ ~unit_width:_ =
  Option.map (fun scope -> scope.offset) state.scopes

let language_data =
  Mode.data ~line:"//" ~block:("/*", "*/") ~autocomplete:Css.keywords.all []

let sass =
  Mode.Parser.create ~name:"sass" ~start_state ~copy_state ~blank_line ~indent
    ~language_data token
