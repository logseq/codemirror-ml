(* Adapted from CodeMirror 5.65.18, mode/smarty/smarty.js.
   Copyright (c) Marijn Haverbeke and others. MIT, see LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type version = V2 | V3
type context = Text | Tag | Comment | Quoted of int
type previous = Other | Variable | Pipe | Whitespace | Property

type 'base state = {
  base : 'base;
  mutable context : context;
  mutable previous : previous;
  mutable depth : int;
}

let peek stream =
  let line = Stream.string stream and pos = Stream.pos stream in
  if pos < Text.length line then Text.get line pos else -1

let advance stream = Stream.set_pos stream (Stream.pos stream + 1)

let consume_while stream predicate =
  let line = Stream.string stream in
  let limit = Text.length line in
  let rec scan pos =
    if pos < limit && predicate (Text.get line pos) then scan (pos + 1)
    else Stream.set_pos stream pos
  in
  scan (Stream.pos stream)

let ascii code = if code >= 0 && code < 128 then Char.chr code else '\000'

let is_digit code = match ascii code with '0' .. '9' -> true | _ -> false

let is_identifier code =
  match ascii code with '0' .. '9' | 'a' .. 'z' | 'A' .. 'Z' | '_' -> true | _ -> false

let is_operator code =
  match ascii code with
  | '+' | '-' | '*' | '&' | '%' | '=' | '<' | '>' | '!' | '?' -> true
  | _ -> false

let keywords =
  List.map Mode.text [ "debug"; "extends"; "function"; "include"; "literal" ]

let styled state previous style =
  state.previous <- previous;
  Some style

let token_quote stream state quote =
  let rec scan previous =
    if not (Stream.eol stream) then (
      let code = peek stream in
      advance stream;
      if code = quote && previous <> Char.code '\\' then state.context <- Tag
      else scan code)
  in
  scan (-1);
  Some "string"

let token_comment stream state close =
  if Stream.skip_to stream close then (
    ignore (Stream.match_string stream close);
    state.context <- Text)
  else Stream.skip_to_end stream;
  Some "comment"

let token_expression stream state =
  let code = peek stream in
  let start = Stream.pos stream in
  advance stream;
  let take_identifier previous style =
    consume_while stream is_identifier;
    styled state previous style
  in
  match ascii code with
  | '$' -> take_identifier Variable "variable-2"
  | '|' -> styled state Pipe "operator"
  | '.' -> styled state Property "operator"
  | '"' | '\'' ->
      state.context <- Quoted code;
      styled state Other "string"
  | '(' | ')' | '[' | ']' -> styled state Other "bracket"
  | _ when is_operator code ->
      consume_while stream is_operator;
      styled state Other "operator"
  | '0' .. '9' ->
      consume_while stream is_digit;
      styled state Other "number"
  | '@' when state.previous = Variable -> take_identifier Property "property"
  | _ when state.previous = Pipe -> take_identifier Other "qualifier"
  | _ when state.previous = Whitespace -> take_identifier Other "attribute"
  | _ when state.previous = Property -> take_identifier Other "property"
  | _ when Stream.is_whitespace_code_unit code ->
      state.previous <- Whitespace;
      None
  | ch ->
      consume_while stream is_identifier;
      let first = if ch = '/' then start + 1 else start in
      let word =
        Text.sub (Stream.string stream) first (Stream.pos stream - first)
      in
      let style =
        if List.exists (Text.equal word) keywords then "keyword" else "tag"
      in
      styled state Other style

let with_base ?(version = V2) ?(left_delimiter = "{") ?(right_delimiter = "}")
    (base : 'base Mode.t) =
  let left_delimiter = if left_delimiter = "" then "{" else left_delimiter in
  let right_delimiter = if right_delimiter = "" then "}" else right_delimiter in
  let left = Mode.text left_delimiter and right = Mode.text right_delimiter in
  let left_length = Text.length left in
  let comment_open = left_delimiter ^ "*"
  and comment_close = "*" ^ right_delimiter in
  let close = Mode.text comment_close in
  let token_text stream state =
    let line = Stream.string stream and pos = Stream.pos stream in
    let rec next_open from =
      match Text.index_of ~from line ~needle:left with
      | Some start when version = V3 && left_delimiter = "{" ->
          let stop = start + left_length in
          if stop = Text.length line then None
          else if Stream.is_whitespace_code_unit (Text.get line stop) then next_open stop
          else Some start
      | result -> result
    in
    match next_open pos with
    | Some start when start = pos ->
        Stream.set_pos stream (pos + left_length);
        if peek stream = Char.code '*' then (
          advance stream;
          state.context <- Comment;
          token_comment stream state close)
        else (
          state.context <- Tag;
          state.depth <- state.depth + 1;
          styled state Other "tag")
    | Some stop ->
        Stream.set_string stream (Text.sub line 0 stop);
        (match base.token stream state.base with
        | style ->
            Stream.set_string stream line;
            style
        | exception error ->
            Stream.set_string stream line;
            raise error)
    | None -> base.token stream state.base
  in
  let token stream state =
    match state.context with
    | Text -> token_text stream state
    | Comment -> token_comment stream state close
    | Quoted quote -> token_quote stream state quote
    | Tag ->
        if Stream.match_string stream right then (
          state.depth <- (if version = V3 then state.depth - 1 else 0);
          if state.depth <= 0 then state.context <- Text;
          styled state Other "tag")
        else if Stream.match_string stream left then (
          state.depth <- state.depth + 1;
          styled state Other "tag")
        else token_expression stream state
  in
  let start_state unit_width =
    { base = base.start_state unit_width; context = Text; previous = Other; depth = 0 }
  in
  let copy_state state = { state with base = base.copy_state state.base } in
  let indent state text ~unit_width =
    if state.context = Text then base.indent state.base text ~unit_width else None
  in
  let indent_number state text ~unit_width =
    if state.context = Text then base.indent_number state.base text ~unit_width else None
  in
  let language_data = Mode.data ~block:(comment_open, comment_close) [] in
  Mode.Parser.create ~name:"smarty" ~language_data ~start_state ~copy_state
    ~indent ~indent_number token

let plain_text =
  Mode.Parser.create ~start_state:(fun _ -> ()) ~copy_state:Fun.id
    (fun stream () ->
      Stream.skip_to_end stream;
      None)

let make ?version ?left_delimiter ?right_delimiter () =
  with_base ?version ?left_delimiter ?right_delimiter plain_text

let smarty = make ()
