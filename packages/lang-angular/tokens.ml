(* Adapted from @codemirror/lang-angular src/tokens.ts at
   55bf1cdebf806484d223c694f8b84584a54d5794.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others (MIT, see LICENSE). *)

open Lezer_lr
open Parser_data.Terms

module Input = Token.Input_stream

let starts_interpolation input ch = ch = 123 && Input.peek input 1 = 123

let rec scan_text input ch =
  if ch = 10 then ignore (Input.advance input)
  else if ch >= 0 && not (starts_interpolation input ch) then
    scan_text input (Input.advance input)

let text =
  Token.external_ (fun input _stack ->
      let start = Input.pos input in
      scan_text input (Input.next input);
      if Input.pos input > start then Input.accept_token input t_Text)

let rec scan_attribute input quote script ch =
  if
    ch >= 0 && ch <> quote
    && (script || (ch <> 38 && not (starts_interpolation input ch)))
  then scan_attribute input quote script (Input.advance input)

let attr_content quote term script =
  let quote = Char.code quote in
  Token.external_ (fun input _stack ->
      let start = Input.pos input in
      scan_attribute input quote script (Input.next input);
      if Input.pos input > start then Input.accept_token input term)

let attr_single = attr_content '\'' t_attributeContentSingle false
let attr_double = attr_content '"' t_attributeContentDouble false
let script_attr_single = attr_content '\'' t_scriptAttributeContentSingle true
let script_attr_double = attr_content '"' t_scriptAttributeContentDouble true
