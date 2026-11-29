(* Adapted from @lezer/rust 1.0.3, src/tokens.js, at
   7ed8aa59756e9e4e159988830bac03878a77dca9. See LICENSE. *)

open Lezer_lr
open Parser_data.Terms
module Input = Token.Input_stream

let digit code = code >= Char.code '0' && code <= Char.code '9'
let digit_or_underscore code = digit code || code = Char.code '_'

let ascii_word code =
  digit_or_underscore code
  || (code >= Char.code 'a' && code <= Char.code 'z')
  || (code >= Char.code 'A' && code <= Char.code 'Z')

let at input char = Input.next input = Char.code char
let advance input = ignore (Input.advance input)

let consume_digits input =
  while digit_or_underscore (Input.next input) do
    advance input
  done

let float_suffix input =
  let next = Input.peek input 1 in
  (next = Char.code '3' && Input.peek input 2 = Char.code '2')
  || (next = Char.code '6' && Input.peek input 2 = Char.code '4')

let finish_float input is_float =
  if at input 'f' then (
    if float_suffix input then (
      ignore (Input.advance ~count:3 input);
      Input.accept_token input t_Float))
  else if is_float then Input.accept_token input t_Float

let exponent input is_float =
  if at input 'e' || at input 'E' then (
    advance input;
    if at input '+' || at input '-' then advance input;
    if digit_or_underscore (Input.next input) then (
      consume_digits input;
      finish_float input true))
  else finish_float input is_float

let number input =
  consume_digits input;
  if at input '.' then (
    advance input;
    let next = Input.next input in
    if digit next then (
      consume_digits input;
      exponent input true)
    else if next <> Char.code '.' && next <= 0x7f && not (ascii_word next)
    then exponent input true)
  else exponent input false

let raw_string input =
  if at input 'b' then advance input;
  if at input 'r' then (
    advance input;
    let hashes = ref 0 in
    while at input '#' do
      incr hashes;
      advance input
    done;
    if at input '"' then (
      advance input;
      let rec end_hashes remaining =
        remaining = 0 || (at input '#' && (advance input; end_hashes (remaining - 1)))
      in
      let rec content () =
        if Input.next input >= 0 then (
          let quote = at input '"' in
          advance input;
          if quote && end_hashes !hashes then Input.accept_token input t_RawString
          else content ())
      in
      content ()))

let literal_tokens =
  Token.external_ (fun input _ ->
      if digit (Input.next input) then number input
      else if at input 'b' || at input 'r' then raw_string input)

let closure_param =
  Token.external_ (fun input _ ->
      if at input '|' then Input.accept_token ~end_offset:1 input t_closureParamDelim)

let tp_delim =
  Token.external_ (fun input _ ->
      if at input '<' && Input.peek input 1 <> Char.code '=' then
        Input.accept_token ~end_offset:1 input t_tpOpen
      else if at input '>' then Input.accept_token ~end_offset:1 input t_tpClose)

let logic_and =
  Token.external_ ~contextual:true (fun input stack ->
      if at input '&' && Input.peek input 1 = Char.code '&'
         && Stack.can_shift stack t_andand
      then Input.accept_token ~end_offset:2 input t_andand)
