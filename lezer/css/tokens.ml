(* Ported from @lezer/css src/tokens.js at 78087d942b033f4e5979ca12dfbea76ea2b881a5.
   Copyright (C) 2018 by Marijn Haverbeke and others. MIT. *)

open Lezer_lr
open Parser_data.Terms
module Stream = Token.Input_stream

let is_space = function
  | 9 | 10 | 11 | 12 | 13 | 32 | 133 | 160 | 5760 | 8232 | 8233 | 8239 | 8287
  | 12288 ->
      true
  | ch -> ch >= 8192 && ch <= 8202

let is_alpha ch = (ch >= 65 && ch <= 90) || (ch >= 97 && ch <= 122) || ch >= 161
let is_digit ch = ch >= 48 && ch <= 57
let is_hex ch = is_digit ch || (ch >= 97 && ch <= 102) || (ch >= 65 && ch <= 70)
let advance input = ignore (Stream.advance input)

let identifier_tokens ~id ~var_name ~callee input stack =
  let rec scan ~inside ~dashes index =
    let next = Stream.next input in
    if is_alpha next || next = 45 || next = 95 || (inside && is_digit next) then (
      advance input;
      let inside = inside || next <> 45 || index > 0 in
      let dashes = if dashes = index && next = 45 then dashes + 1 else dashes in
      scan ~inside ~dashes (index + 1))
    else if next = 92 && Stream.peek input 1 <> 10 then (
      advance input;
      if is_hex (Stream.next input) then (
        while is_hex (Stream.next input) do
          advance input
        done;
        if Stream.next input = 32 then advance input)
      else if Stream.next input > -1 then advance input;
      scan ~inside:true ~dashes (index + 1))
    else if inside then
      let term =
        if dashes >= 2 && Stack.can_shift stack t_VariableName then var_name
        else if next = 40 then callee
        else id
      in
      Stream.accept_token input term
  in
  scan ~inside:false ~dashes:0 0

let identifiers =
  Token.external_ ~contextual:true
    (identifier_tokens ~id:t_identifier ~var_name:t_VariableName
       ~callee:t_callee)

let query_identifiers =
  Token.external_ ~contextual:true
    (identifier_tokens ~id:t_queryIdentifier ~var_name:t_queryVariableName
       ~callee:t_QueryCallee)

let descendant =
  Token.external_ (fun input _ ->
      if is_space (Stream.peek input (-1)) then
        let next = Stream.next input in
        if
          is_alpha next
          ||
          match next with
          | 95 | 35 | 46 | 42 | 91 | 45 | 38 -> true
          | 58 -> is_alpha (Stream.peek input 1)
          | _ -> false
        then Stream.accept_token input t_descendantOp)

let unit_token =
  Token.external_ (fun input _ ->
      if not (is_space (Stream.peek input (-1))) then
        let next = Stream.next input in
        if next = 37 then (
          advance input;
          Stream.accept_token input t_Unit)
        else if is_alpha next then (
          advance input;
          while is_alpha (Stream.next input) || is_digit (Stream.next input) do
            advance input
          done;
          Stream.accept_token input t_Unit))

let hash_color name _ =
  let module Text = Lezer_common.Input.Text in
  match Text.length name with
  | (4 | 5 | 7 | 9) as length when Text.get name 0 = 35 ->
      let rec loop index =
        index = length || (is_hex (Text.get name index) && loop (index + 1))
      in
      if loop 1 then t_hashNameColor else -1
  | _ -> -1
