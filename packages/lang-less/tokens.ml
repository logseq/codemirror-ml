(* Adapted from @codemirror/lang-less 6.0.2, src/tokens.ts.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Lezer_lr
open Parser_data.Terms

module Input = Token.Input_stream

let is_space = function
  | 9 | 10 | 11 | 12 | 13 | 32 | 133 | 160 | 5760 | 8232 | 8233 | 8239
  | 8287 | 12288 ->
      true
  | code -> code >= 8192 && code <= 8202

let is_alpha code =
  (code >= 65 && code <= 90) || (code >= 97 && code <= 122) || code >= 161

let is_digit code = code >= 48 && code <= 57

let arg_list =
  Token.external_ (fun input _ ->
      if Input.next input = Char.code '(' then (
        let prev = Input.peek input (-1) in
        if is_alpha prev || is_digit prev || prev = Char.code '_'
           || prev = Char.code '-'
        then Input.accept_token ~end_offset:1 input t_openArgList))

let descendant =
  Token.external_ (fun input _ ->
      if is_space (Input.peek input (-1)) then
        match Input.next input with
        | 95 | 35 | 46 | 91 | 58 | 45 ->
            Input.accept_token input t_descendantOp
        | code when is_alpha code -> Input.accept_token input t_descendantOp
        | _ -> ())

let unit_token =
  Token.external_ (fun input _ ->
      if not (is_space (Input.peek input (-1))) then (
        let next = Input.next input in
        if next = Char.code '%' then (
          ignore (Input.advance input);
          Input.accept_token input t_Unit)
        else if is_alpha next then (
          while is_alpha (Input.advance input) do
            ()
          done;
          Input.accept_token input t_Unit)))
