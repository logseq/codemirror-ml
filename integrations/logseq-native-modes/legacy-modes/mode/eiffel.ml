(* Ported from @codemirror/legacy-modes, mode/eiffel.js, at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type quote = Single | Double
type state = { mutable quote : quote option }

let words_by_length words =
  let words = String.split_on_char ' ' words |> List.map Mode.text in
  let size =
    List.fold_left (fun size word -> max size (Text.length word + 1)) 0 words
  in
  let table = Array.make size [] in
  List.iter
    (fun word ->
      let length = Text.length word in
      table.(length) <- word :: table.(length))
    words;
  table

let keywords =
  words_by_length
    "note across when variant until unique undefine then strip select retry \
     rescue require rename reference redefine prefix once old obsolete loop \
     local like is inspect infix include if frozen from external export ensure \
     end elseif else do creation create check alias agent separate invariant \
     inherit indexing feature expanded deferred class Void True Result \
     Precursor False Current attached detachable as and implies not or"

let assignment = Mode.text ":="
let conjunction = Mode.text "and then"
let left_shift = Mode.text "<<"
let right_shift = Mode.text ">>"

let is_keyword word length =
  length < Array.length keywords
  && List.exists (Text.equal word) keywords.(length)

let is_operator_word word length =
  (* "and" and "or" have already matched as keywords. *)
  match length with
  | 2 ->
      Text.equal word assignment || Text.equal word left_shift
      || Text.equal word right_shift
  | 8 -> Text.equal word conjunction
  | _ -> false

let is_digit unit = unit >= 0x30 && unit <= 0x39
let is_binary unit = unit = 0x30 || unit = 0x31
let is_octal unit = unit >= 0x30 && unit <= 0x37
let is_uppercase unit = unit >= 0x41 && unit <= 0x5a
let is_lowercase unit = unit >= 0x61 && unit <= 0x7a

let is_uppercase_word_unit unit =
  is_uppercase unit || is_digit unit || unit = 0x5f

let is_word_unit unit = is_uppercase_word_unit unit || is_lowercase unit

let is_hexadecimal unit =
  is_digit unit
  || (unit >= 0x41 && unit <= 0x46)
  || (unit >= 0x61 && unit <= 0x66)

let is_numeric_token_unit = function
  | 0x78 | 0x58 | 0x62 | 0x42 | 0x43 | 0x63 | 0x2e -> true
  | unit -> is_digit unit

let is_operator_unit = function
  (* = + - / * ^ % < > ~ *)
  | 0x3d | 0x2b | 0x2d | 0x2f | 0x2a | 0x5e | 0x25 | 0x3c | 0x3e | 0x7e -> true
  | _ -> false

let rec scan_while text length predicate index =
  if index < length && predicate (Text.get text index) then
    scan_while text length predicate (index + 1)
  else index

let is_based_number word length =
  let all_digits predicate = scan_while word length predicate 2 = length in
  length > 2
  && Text.get word 0 = 0x30
  &&
  match Text.get word 1 with
  | 0x62 | 0x42 -> all_digits is_binary
  | 0x63 | 0x43 -> all_digits is_octal
  | 0x78 | 0x58 -> all_digits is_hexadecimal
  | _ -> false

let is_decimal_or_integer word length =
  let prefix = scan_while word length is_digit 0 in
  let rec before_trailing_digits index =
    if index >= 0 && is_digit (Text.get word index) then
      before_trailing_digits (index - 1)
    else index
  in
  (* The upstream decimal alternatives anchor at opposite ends. Either a
     digit prefix followed by a dot or a dot followed by a digit suffix works. *)
  prefix = length
  || (prefix > 0 && Text.get word prefix = 0x2e)
  ||
  let last = length - 1 in
  let dot = before_trailing_digits last in
  dot >= 0 && dot < last && Text.get word dot = 0x2e

let classify word =
  let length = Text.length word in
  if length = 0 then Some "variable"
  else if is_keyword word length then Some "keyword"
  else if is_operator_word word length then Some "operator"
  else if
    is_uppercase (Text.get word 0)
    && scan_while word length is_uppercase_word_unit 1 = length
  then Some "tag"
  else if is_based_number word length || is_decimal_or_integer word length then
    Some "number"
  else Some "variable"

let read_quoted stream state text length quote =
  let delimiter = match quote with Single -> 0x27 | Double -> 0x22 in
  let rec scan index escaped =
    if index >= length then index
    else
      let unit = Text.get text index in
      if unit = delimiter && not escaped then (
        state.quote <- None;
        index + 1)
      else scan (index + 1) ((not escaped) && unit = 0x25)
  in
  Stream.set_pos stream (scan (max 0 (Stream.pos stream)) false);
  Some "string"

let read_word stream text length start predicate =
  let stop = scan_while text length predicate start in
  let stop =
    if stop < length then
      match Text.get text stop with 0x3f | 0x21 -> stop + 1 | _ -> stop
    else stop
  in
  Stream.set_pos stream stop;
  classify (Stream.current stream)

let token stream state =
  let text = Stream.string stream in
  let length = Text.length text in
  match state.quote with
  | Some quote -> read_quoted stream state text length quote
  | None -> (
      let pos = Stream.pos stream in
      if Stream.eat_space stream then None
      else if pos >= length then
        (* The upstream word regexp tests the string "undefined" at EOF. *)
        classify (Stream.current stream)
      else
        let next = pos + 1 in
        Stream.set_pos stream next;
        if pos < 0 then None
        else
          match Text.get text pos with
          | (0x22 | 0x27) as unit ->
              let quote = if unit = 0x22 then Double else Single in
              state.quote <- Some quote;
              read_quoted stream state text length quote
          | 0x2d when next < length && Text.get text next = 0x2d ->
              Stream.skip_to_end stream;
              Some "comment"
          | 0x3a when next < length && Text.get text next = 0x3d ->
              Stream.set_pos stream (next + 1);
              Some "operator"
          | unit when is_digit unit ->
              read_word stream text length next is_numeric_token_unit
          | unit when is_word_unit unit ->
              read_word stream text length next is_word_unit
          | unit when is_operator_unit unit ->
              Stream.set_pos stream
                (scan_while text length is_operator_unit next);
              Some "operator"
          | _ -> None)

let eiffel =
  Mode.Parser.create ~name:"eiffel" ~language_data:(Mode.data ~line:"--" [])
    ~start_state:(fun _ -> { quote = None })
    ~copy_state:(fun state -> { quote = state.quote })
    token
