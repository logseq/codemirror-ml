(* Ported from @codemirror/legacy-modes at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type tag = Print | Statement | Line
type context = Text | Comment | Tag of tag
type quote = Single | Double

type state = {
  mutable context : context;
  mutable quote : quote option;
  mutable parentheses : int;
  mutable brackets : int;
  mutable operator : bool;
  mutable sign : bool;
}

let start_state _ =
  {
    context = Text;
    quote = None;
    parentheses = 0;
    brackets = 0;
    operator = false;
    sign = false;
  }

let at text index = if index < Text.length text then Text.get text index else -1
let peek stream = at (Stream.string stream) (Stream.pos stream)
let advance stream amount = Stream.set_pos stream (Stream.pos stream + amount)

let eat stream code =
  if peek stream = code then (
    advance stream 1;
    true)
  else false

let is_digit n = n >= 48 && n <= 57

let is_word n =
  is_digit n || n = 95 || (n >= 65 && n <= 90) || (n >= 97 && n <= 122)

let word_rule words =
  let buckets = Array.make 128 [] in
  List.iter
    (fun word ->
      let first = Char.code word.[0] in
      buckets.(first) <- word :: buckets.(first))
    words;
  fun stream ->
    let text = Stream.string stream and pos = Stream.pos stream in
    let rec matches word index =
      index = String.length word
      || at text (pos + index) = Char.code word.[index]
         && matches word (index + 1)
    in
    let rec choose = function
      | [] -> false
      | word :: rest ->
          let length = String.length word in
          if matches word 0 && not (is_word (at text (pos + length))) then (
            advance stream length;
            true)
          else choose rest
    in
    let first = at text pos in
    first >= 0 && first < Array.length buckets && choose buckets.(first)

let keyword =
  word_rule
    (String.split_on_char ' '
       "and as block endblock by cycle debug else elif extends filter \
        endfilter firstof do for endfor if endif ifchanged endifchanged \
        ifequal endifequal ifnotequal set raw endraw endifnotequal in include \
        load not now or parsed regroup reversed spaceless call endcall macro \
        endmacro endspaceless ssi templatetag openblock closeblock \
        openvariable closevariable without context openbrace closebrace \
        opencomment closecomment widthratio url with endwith \
        get_current_language trans endtrans noop blocktrans endblocktrans \
        get_available_languages get_current_language_bidi pluralize autoescape \
        endautoescape")

let atom = word_rule [ "true"; "false" ]

let number stream =
  let text = Stream.string stream and pos = Stream.pos stream in
  let rec digits index =
    if is_digit (at text index) then digits (index + 1) else index
  in
  if not (is_digit (at text pos)) then false
  else
    let start =
      match at text (pos + 1) with
      | (43 | 45 | 42 | 47) when is_digit (at text (pos + 2)) -> pos + 2
      | _ -> pos
    in
    let stop = digits (start + 1) in
    let stop =
      if at text stop = 46 && is_digit (at text (stop + 1)) then
        digits (stop + 2)
      else stop
    in
    Stream.set_pos stream stop;
    true

let comment_close = Mode.text "#}"
let print_close = Mode.text "}}"
let statement_close = Mode.text "%}"

let comment stream state =
  if Stream.skip_to stream comment_close then (
    let rec close () =
      match peek stream with
      | 35 | 125 ->
          advance stream 1;
          close ()
      | _ -> ()
    in
    close ();
    state.context <- Text)
  else Stream.skip_to_end stream;
  Some "comment"

let open_tag stream state tag =
  state.context <- Tag tag;
  state.parentheses <- 0;
  state.brackets <- 0;
  if tag <> Line then ignore (eat stream 45);
  Some "tag"

let quote_code = function Single -> 39 | Double -> 34

let close_tag stream tag =
  match tag with
  | Line -> false
  | Print | Statement ->
      let closing = if tag = Print then print_close else statement_close in
      Stream.match_string stream closing
      || (eat stream 45 && Stream.match_string stream closing)

let operator = function
  | 43 | 45 | 42 | 38 | 37 | 61 | 60 | 62 | 33 | 63 | 124 | 126 | 94 -> true
  | _ -> false

let sign = function 58 | 91 | 40 | 123 -> true | _ -> false

let expression stream state tag =
  let ch = peek stream in
  match state.quote with
  | Some quote ->
      if ch = quote_code quote then state.quote <- None;
      if not (Stream.eol stream) then advance stream 1;
      Some "string"
  | None -> (
      match ch with
      | 39 | 34 ->
          state.quote <- Some (if ch = 39 then Single else Double);
          advance stream 1;
          Some "string"
      | 41 when state.parentheses > 0 ->
          state.parentheses <- state.parentheses - 1;
          advance stream 1;
          Some "variable"
      | 40 ->
          state.parentheses <- state.parentheses + 1;
          advance stream 1;
          Some "variable"
      | 93 when state.brackets > 0 ->
          state.brackets <- state.brackets - 1;
          advance stream 1;
          Some "variable"
      | 91 ->
          state.brackets <- state.brackets + 1;
          advance stream 1;
          Some "variable"
      | _ ->
          if close_tag stream tag then (
            state.context <- Text;
            Some "tag")
          else if operator (peek stream) then (
            state.operator <- true;
            advance stream 1;
            Some "operator")
          else if sign (peek stream) then (
            state.sign <- true;
            advance stream 1;
            Some "variable")
          else if tag = Line && Stream.column stream = 1 && keyword stream then
            Some "keyword"
          else if eat stream 32 || Stream.sol stream then
            if keyword stream then Some "keyword"
            else if atom stream then Some "atom"
            else if number stream then Some "number"
            else (
              if Stream.sol stream && not (Stream.eol stream) then
                advance stream 1;
              Some "variable")
          else (
            if not (Stream.eol stream) then advance stream 1;
            Some "variable"))

let following stream =
  if atom stream then Some "atom"
  else if number stream then Some "number"
  else None

let token_tag stream state tag =
  let after_operator =
    if state.operator then (
      state.operator <- false;
      following stream)
    else None
  in
  match after_operator with
  | Some _ -> after_operator
  | None ->
      if state.sign then (
        state.sign <- false;
        match following stream with
        | Some _ as style -> style
        | None -> expression stream state tag)
      else expression stream state tag

let token_text stream state =
  let plain () =
    if not (Stream.eol stream) then advance stream 1;
    None
  in
  if eat stream 123 then
    if eat stream 35 then (
      state.context <- Comment;
      comment stream state)
    else if eat stream 123 then open_tag stream state Print
    else if eat stream 37 then open_tag stream state Statement
    else plain ()
  else if eat stream 35 then
    if peek stream = 35 then (
      Stream.skip_to_end stream;
      Some "comment")
    else if not (Stream.eol stream) then open_tag stream state Line
    else plain ()
  else plain ()

let token stream state =
  let style =
    match state.context with
    | Text -> token_text stream state
    | Comment -> comment stream state
    | Tag tag -> token_tag stream state tag
  in
  if
    Stream.eol stream && state.context = Tag Line && state.quote = None
    && state.parentheses = 0 && state.brackets = 0
  then state.context <- Text;
  style

let block_comment_line = Codemirror_ml_state.Typed_key.create ()

let jinja2 =
  let open Codemirror_ml_state.Editor_state.Language_data in
  let language_data =
    Mode.data ~block:("{#", "#}") [ Value (block_comment_line, "##") ]
  in
  Mode.Parser.create ~name:"jinja2" ~language_data ~start_state
    ~copy_state:(fun state -> { state with context = state.context })
    token
