(* Adapted from @lezer/sass 1.1.0, src/tokens.js.
   Copyright (C) 2018 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   MIT licensed. *)

open Lezer_lr
open Parser_data.Terms
module Input = Token.Input_stream

type indent_context =
  | Top
  | Level of { parent : indent_context; depth : int; hash : int32 }

type tokenizer = indent_context Stack.t Token.t

let space = function
  | 9 | 10 | 11 | 12 | 13 | 32 | 133 | 160 | 5760 | 8232 | 8233 | 8239 | 8287
  | 12288 ->
      true
  | code -> code >= 8192 && code <= 8202

let colon = Char.code ':'
let paren_l = Char.code '('
let underscore = Char.code '_'
let bracket_l = Char.code '['
let dash = Char.code '-'
let period = Char.code '.'
let hash_sign = Char.code '#'
let percent = Char.code '%'
let brace_l = Char.code '{'
let brace_r = Char.code '}'
let slash = Char.code '/'
let asterisk = Char.code '*'
let newline = Char.code '\n'
let equals = Char.code '='
let plus = Char.code '+'
let ampersand = Char.code '&'

let is_alpha code =
  (code >= 65 && code <= 90) || (code >= 97 && code <= 122) || code >= 161

let is_digit code = code >= 48 && code <= 57
let indented stack = Stack.dialect_enabled stack t_Dialect_indented
let advance input = ignore (Input.advance input)

let start_of_comment input =
  Input.next input = slash
  &&
  let next = Input.peek input 1 in
  next = slash || next = asterisk

let rec count_line_spaces input count =
  let next = Input.next input in
  if next <> newline && space next then (
    advance input;
    count_line_spaces input (count + 1))
  else count

let spaces : tokenizer =
  Token.external_ ~contextual:true (fun input stack ->
      if indented stack then (
        if Input.next input < 0 && Stack.can_shift stack t_eof then
          Input.accept_token input t_eof
        else
          let prev = Input.peek input (-1) in
          if
            (prev = newline || prev < 0)
            && Stack.can_shift stack t_blankLineStart
          then (
            let count = count_line_spaces input 0 in
            if Input.next input = newline || start_of_comment input then
              Input.accept_token ~end_offset:(-count) input t_blankLineStart
            else if count <> 0 then Input.accept_token input t_whitespace)
          else if Input.next input = newline then
            Input.accept_token ~end_offset:1 input t_newline
          else if space (Input.next input) then (
            ignore (count_line_spaces input 0);
            Input.accept_token input t_whitespace))
      else if space (Input.next input) then (
        while space (Input.next input) do
          advance input
        done;
        Input.accept_token input t_whitespace))

let rec indented_comment_depth input offset =
  let prev = Input.peek input (-offset - 1) in
  if prev = newline || prev < 0 then offset + 1
  else if space prev then indented_comment_depth input (offset + 1)
  else -1

let rec indented_comment_end input ~block ~depth =
  let next = Input.next input in
  if next < 0 then 0
  else if next = newline then (
    advance input;
    let indentation = count_line_spaces input 0 in
    if indentation < depth then -indentation - 1
    else indented_comment_end input ~block ~depth)
  else if block && next = asterisk && Input.peek input 1 = slash then 2
  else (
    advance input;
    indented_comment_end input ~block ~depth)

let rec scan_block_comment input =
  let next = Input.next input in
  if next >= 0 then (
    advance input;
    if next = asterisk && Input.next input = slash then advance input
    else scan_block_comment input)

let comments : tokenizer =
  Token.external_ (fun input stack ->
      if start_of_comment input then (
        advance input;
        let depth =
          if indented stack then indented_comment_depth input 1 else -1
        in
        let block = Input.next input = asterisk in
        if depth >= 0 then (
          advance input;
          let end_offset = indented_comment_end input ~block ~depth in
          Input.accept_token ~end_offset input
            (if block then t_Comment else t_LineComment))
        else if block then (
          advance input;
          scan_block_comment input;
          Input.accept_token input t_Comment)
        else (
          while Input.next input <> newline && Input.next input >= 0 do
            advance input
          done;
          Input.accept_token input t_LineComment)))

let indented_mixins : tokenizer =
  Token.external_ (fun input stack ->
      let next = Input.next input in
      if (next = plus || next = equals) && indented stack then
        Input.accept_token ~end_offset:1 input
          (if next = equals then t_IndentedMixin else t_IndentedInclude))

let context_hash = function Top -> 0l | Level level -> level.hash

let track_indent =
  let shift context term stack input =
    if term = t_indent then
      let depth = Stack.pos stack - Input.pos input in
      let depth32 = Int32.of_int depth in
      let previous = context_hash context in
      let hash =
        Int32.(
          add
            (shift_left (add previous previous) 8)
            (add depth32 (shift_left depth32 4)))
      in
      Level { parent = context; depth; hash }
    else if term = t_dedent then
      match context with Level level -> level.parent | Top -> assert false
    else context
  in
  Stack.tracker ~start:Top ~shift
    ~hash:(fun context -> Int32.to_int (context_hash context))
    ()

let indentation =
  Token.external_ (fun input stack ->
      if indented stack then
        let context_depth =
          match Stack.context stack with
          | Some Top -> 0
          | Some (Level level) -> level.depth
          | None -> assert false
        in
        if Input.next input < 0 && context_depth <> 0 then
          Input.accept_token input t_dedent
        else if Input.peek input (-1) = newline then
          let depth = count_line_spaces input 0 in
          if
            depth <> context_depth
            && Input.next input <> newline
            && not (start_of_comment input)
          then
            if depth < context_depth then
              Input.accept_token ~end_offset:(-depth) input t_dedent
            else Input.accept_token input t_indent)

let identifiers : tokenizer =
  Token.external_ (fun input stack ->
      let rec scan ~inside ~dashes index =
        let next = Input.next input in
        if
          is_alpha next || next = dash || next = underscore
          || (inside && is_digit next)
        then (
          advance input;
          let inside = inside || next <> dash || index > 0 in
          let dashes =
            if dashes = index && next = dash then dashes + 1 else dashes
          in
          scan ~inside ~dashes (index + 1))
        else if next = hash_sign && Input.peek input 1 = brace_l then
          Input.accept_token ~end_offset:2 input t_InterpolationStart
        else if inside then
          let term =
            if dashes = 2 && Stack.can_shift stack t_VariableName then
              t_VariableName
            else if Stack.can_shift stack t_queryIdentifier then
              t_queryIdentifier
            else if next = paren_l then t_callee
            else t_identifier
          in
          Input.accept_token input term
      in
      scan ~inside:false ~dashes:0 0)

let is_interpolation_suffix code =
  is_alpha code || code = dash || code = underscore || is_digit code

let interpolation_end : tokenizer =
  Token.external_ (fun input _ ->
      if Input.next input = brace_r then (
        advance input;
        while is_interpolation_suffix (Input.next input) do
          advance input
        done;
        if Input.next input = hash_sign && Input.peek input 1 = brace_l then
          Input.accept_token ~end_offset:2 input t_InterpolationContinue
        else Input.accept_token input t_InterpolationEnd))

let descendant : tokenizer =
  Token.external_ (fun input _ ->
      if space (Input.peek input (-1)) then
        let next = Input.next input in
        if
          is_alpha next || next = underscore || next = hash_sign
          || next = period || next = bracket_l
          || (next = colon && is_alpha (Input.peek input 1))
          || next = dash || next = ampersand || next = asterisk
        then Input.accept_token input t_descendantOp)

let unit_token : tokenizer =
  Token.external_ (fun input _ ->
      if not (space (Input.peek input (-1))) then
        let next = Input.next input in
        if next = percent then (
          advance input;
          Input.accept_token input t_Unit)
        else if is_alpha next then (
          advance input;
          while is_alpha (Input.next input) || is_digit (Input.next input) do
            advance input
          done;
          Input.accept_token input t_Unit))
