(* Adapted from @lezer/javascript 1.5.7, src/tokens.js, at
   779f6a9fbb302df49457a0e8c58bc7ff14b7ee14.
   Copyright (C) 2018 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   MIT licensed. *)

open Lezer_lr
open Parser_data.Terms
module Input = Token.Input_stream

let is_space ch =
  (ch >= 9 && ch <= 13)
  || (ch >= 8192 && ch <= 8202)
  ||
  match ch with
  | 32 | 133 | 160 | 5760 | 8232 | 8233 | 8239 | 8287 | 12288 -> true
  | _ -> false

let track_newline =
  Stack.tracker ~start:false ~strict:false
    ~shift:(fun context term _ _ ->
      if term = t_LineComment || term = t_BlockComment || term = t_spaces then
        context
      else term = t_newline)
    ()

let after_newline stack = Stack.context stack = Some true

let insert_semicolon =
  Token.external_ ~contextual:true ~fallback:true (fun input stack ->
      let next = Input.next input in
      if next = Char.code '}' || next = -1 || after_newline stack then
        Input.accept_token input t_insertSemi)

let no_semicolon =
  Token.external_ ~contextual:true (fun input stack ->
      let next = Input.next input in
      if
        (not (is_space next))
        && (next <> Char.code '/'
           || let after = Input.peek input 1 in
              after <> Char.code '/' && after <> Char.code '*')
        && next <> Char.code '}' && next <> Char.code ';' && next <> -1
        && not (after_newline stack)
      then Input.accept_token input t_noSemi)

let no_semicolon_type =
  Token.external_ ~contextual:true (fun input stack ->
      if Input.next input = Char.code '[' && not (after_newline stack) then
        Input.accept_token input t_noSemiType)

let is_digit ch = ch >= Char.code '0' && ch <= Char.code '9'

let operator_token =
  Token.external_ ~contextual:true (fun input stack ->
      let next = Input.next input in
      if next = Char.code '+' || next = Char.code '-' then (
        if Input.advance input = next then (
          ignore (Input.advance input);
          let may_postfix =
            (not (after_newline stack)) && Stack.can_shift stack t_incdec
          in
          Input.accept_token input
            (if may_postfix then t_incdec else t_incdecPrefix)))
      else if next = Char.code '?' && Input.peek input 1 = Char.code '.' then (
        ignore (Input.advance input);
        if not (is_digit (Input.advance input)) then
          Input.accept_token input t_questionDot))

let is_identifier_start ch =
  (ch >= Char.code 'A' && ch <= Char.code 'Z')
  || (ch >= Char.code 'a' && ch <= Char.code 'z')
  || ch = Char.code '_' || ch >= 192

let is_identifier_char ch = is_identifier_start ch || is_digit ch

let rec skip_while pred input count =
  if pred (Input.next input) then (
    ignore (Input.advance input);
    skip_while pred input (count + 1))
  else count

let extends = "extends"

let accept_jsx input count =
  Input.accept_token ~end_offset:(-count) input t_JSXStartTag

let rec accept_unless_extends input count index =
  if index = String.length extends then (
    if is_identifier_start (Input.next input) then accept_jsx input count)
  else if Input.next input <> Char.code extends.[index] then accept_jsx input count
  else (
    ignore (Input.advance input);
    accept_unless_extends input (count + 1) (index + 1))

let jsx =
  Token.external_ (fun input stack ->
      if
        Input.next input = Char.code '<'
        && Stack.dialect_enabled stack t_Dialect_jsx
        && Input.advance input <> Char.code '/'
      then
        (* A comma or [extends] following the identifier marks a TS type
           parameter. Otherwise accept only the opening angle bracket. *)
        let spaces = skip_while is_space input 0 in
        if is_identifier_start (Input.next input) then (
          let after_name = skip_while is_identifier_char input spaces in
          let after_space = skip_while is_space input after_name in
          if Input.next input <> Char.code ',' then
            accept_unless_extends input after_space 0)
        else accept_jsx input spaces)
