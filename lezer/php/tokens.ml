(* Adapted from @lezer/php 1.0.6, src/tokens.js, at
   5222344cf05e15c86d5bd480e2d523e611a30be5.
   Copyright (C) 2018 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   MIT licensed. *)

open Lezer_lr
open Parser_data.Terms
module Input = Token.Input_stream
module Text = Lezer_common.Input.Text

let keyword_buckets =
  let entries =
    [
      ("abstract", t_abstract);
      ("and", t_and);
      ("array", t_array);
      ("as", t_as);
      ("true", t_Boolean);
      ("false", t_Boolean);
      ("break", t__break);
      ("case", t__case);
      ("catch", t__catch);
      ("clone", t_clone);
      ("const", t__const);
      ("continue", t__continue);
      ("declare", t_declare);
      ("default", t__default);
      ("do", t__do);
      ("echo", t_echo);
      ("else", t__else);
      ("elseif", t_elseif);
      ("enddeclare", t_enddeclare);
      ("endfor", t_endfor);
      ("endforeach", t_endforeach);
      ("endif", t_endif);
      ("endswitch", t_endswitch);
      ("endwhile", t_endwhile);
      ("enum", t__enum);
      ("extends", t__extends);
      ("final", t_final);
      ("finally", t__finally);
      ("fn", t_fn);
      ("for", t__for);
      ("foreach", t_foreach);
      ("from", t_from);
      ("function", t__function);
      ("global", t_global);
      ("goto", t_goto);
      ("if", t__if);
      ("implements", t__implements);
      ("include", t_include);
      ("include_once", t_include_once);
      ("instanceof", t__instanceof);
      ("insteadof", t_insteadof);
      ("interface", t__interface);
      ("list", t_list);
      ("match", t_match);
      ("namespace", t_namespace);
      ("new", t__new);
      ("null", t__null);
      ("or", t_or);
      ("print", t_print);
      ("readonly", t_readonly);
      ("require", t__require);
      ("require_once", t_require_once);
      ("return", t__return);
      ("switch", t__switch);
      ("throw", t__throw);
      ("trait", t_trait);
      ("try", t__try);
      ("unset", t_unset);
      ("use", t_use);
      ("var", t__var);
      ("public", t_Visibility);
      ("private", t_Visibility);
      ("protected", t_Visibility);
      ("while", t__while);
      ("xor", t_xor);
      ("yield", t__yield);
    ]
  in
  let max_length =
    List.fold_left (fun len (word, _) -> max len (String.length word)) 0 entries
  in
  let buckets = Array.init (max_length + 1) (fun _ -> Array.make 26 []) in
  List.iter
    (fun ((word, _) as entry) ->
      let row = buckets.(String.length word) in
      let column = Char.code word.[0] - Char.code 'a' in
      row.(column) <- entry :: row.(column))
    entries;
  buckets

let lowercase_ascii code = if code >= 65 && code <= 90 then code + 32 else code

let lowercase_keyword_unit code =
  (* ECMAScript lowercasing maps Kelvin sign to ASCII k. Other
     non-ASCII units cannot appear in a lowercased ASCII keyword. *)
  if code = 0x212a then 107 else lowercase_ascii code

let keywords text _stack =
  let length = Text.length text in
  if length = 0 || length >= Array.length keyword_buckets then -1
  else
    let column = lowercase_keyword_unit (Text.get text 0) - Char.code 'a' in
    if column < 0 || column >= 26 then -1
    else
      let rec matches word index =
        index = length
        || lowercase_keyword_unit (Text.get text index) = Char.code word.[index]
           && matches word (index + 1)
      in
      let rec find = function
        | [] -> -1
        | (word, term) :: rest -> if matches word 1 then term else find rest
      in
      find keyword_buckets.(length).(column)

let is_space = function 9 | 10 | 13 | 32 -> true | _ -> false
let is_horizontal_space = function 9 | 32 -> true | _ -> false
let is_line_break = function 10 | 13 -> true | _ -> false

let is_ascii_letter code =
  (code >= 65 && code <= 90) || (code >= 97 && code <= 122)

let is_identifier_start code = code = 95 || code >= 0x80 || is_ascii_letter code
let is_octal_digit code = code >= 48 && code <= 55

let is_hex code =
  (* This intentionally follows the pinned scanner's digit range. *)
  is_octal_digit code
  || (code >= 97 && code <= 102)
  || (code >= 65 && code <= 70)

let scan_cast input =
  ignore (Input.advance input);
  let rec skip_space offset =
    if is_space (Input.peek input offset) then skip_space (offset + 1)
    else offset
  in
  let start = skip_space 0 in
  let rec name_end offset =
    if offset - start < 7 && is_ascii_letter (Input.peek input offset) then
      name_end (offset + 1)
    else offset
  in
  let stop = name_end start in
  if Input.peek input (skip_space stop) = 41 then
    match
      String.init (stop - start) (fun index ->
          Char.chr (lowercase_ascii (Input.peek input (start + index))))
    with
    | "int" | "integer" | "bool" | "boolean" | "float" | "double" | "real"
    | "string" | "array" | "object" | "unset" ->
        Input.accept_token input t_castOpen
    | _ -> ()

let skip_horizontal_space input =
  while is_horizontal_space (Input.next input) do
    ignore (Input.advance input)
  done

let scan_heredoc input =
  ignore (Input.advance ~count:3 input);
  skip_horizontal_space input;
  let quoted = Input.next input = 39 in
  if quoted then ignore (Input.advance input);
  if is_identifier_start (Input.next input) then
    let rec read_tag reversed =
      let code = Input.next input in
      let next = Input.advance input in
      let reversed = code :: reversed in
      if is_identifier_start next || is_octal_digit next then read_tag reversed
      else List.rev reversed
    in
    let tag = read_tag [] in
    if (not quoted) || Input.next input = 39 then (
      if quoted then ignore (Input.advance input);
      if is_line_break (Input.next input) then
        let rec match_tag = function
          | [] -> true
          | code :: rest ->
              if Input.next input <> code then false
              else (
                ignore (Input.advance input);
                match_tag rest)
        in
        let rec scan_lines () =
          let line_start = is_line_break (Input.next input) in
          if Input.advance input >= 0 then
            if line_start then (
              skip_horizontal_space input;
              if match_tag tag then Input.accept_token input t_HeredocString
              else scan_lines ())
            else scan_lines ()
        in
        scan_lines ())

let expression =
  Token.external_ (fun input _stack ->
      match Input.next input with
      | 40 -> scan_cast input
      | 60 when Input.peek input 1 = 60 && Input.peek input 2 = 60 ->
          scan_heredoc input
      | _ -> ())

let eof_token =
  Token.external_ (fun input _stack ->
      if Input.next input < 0 then Input.accept_token input t_eof)

let semicolon =
  Token.external_ (fun input stack ->
      if
        Input.next input = 63
        && Stack.can_shift stack t_automaticSemicolon
        && Input.peek input 1 = 62
      then Input.accept_token input t_automaticSemicolon)

let scan_escape input =
  match Input.peek input 1 with
  | 110 | 114 | 116 | 118 | 101 | 102 | 92 | 36 | 34 | 123 -> 2
  | code when is_octal_digit code ->
      let rec scan size =
        if size < 5 && is_octal_digit (Input.peek input size) then
          scan (size + 1)
        else size
      in
      scan 2
  | 120 when is_hex (Input.peek input 2) ->
      if is_hex (Input.peek input 3) then 4 else 3
  | 117 when Input.peek input 2 = 123 ->
      let rec scan size =
        let next = Input.peek input size in
        if next = 125 then size + 1
        else if is_hex next then scan (size + 1)
        else 0
      in
      scan 3
  | _ -> 0

let interpolation_start input code =
  match code with
  | 36 ->
      let next = Input.peek input 1 in
      is_identifier_start next || next = 123
  | 123 -> Input.peek input 1 = 36
  | _ -> false

let interpolation_continuation input code =
  match code with
  | 91 -> true
  | 45 -> Input.peek input 1 = 62 && is_identifier_start (Input.peek input 2)
  | 63 ->
      Input.peek input 1 = 45
      && Input.peek input 2 = 62
      && is_identifier_start (Input.peek input 3)
  | _ -> false

let interpolated =
  Token.external_ (fun input stack ->
      let accept_content content =
        if content then Input.accept_token input t_interpolatedStringContent
      in
      let rec scan content =
        let code = Input.next input in
        if code = 34 || code < 0 || interpolation_start input code then
          accept_content content
        else if code = 92 then
          let escaped = scan_escape input in
          if escaped = 0 then advance ()
          else if content then accept_content true
          else Input.accept_token ~end_offset:escaped input t_EscapeSequence
        else if
          (not content)
          && interpolation_continuation input code
          && Stack.can_shift stack t_afterInterpolation
        then ()
        else advance ()
      and advance () =
        ignore (Input.advance input);
        scan true
      in
      scan false)
