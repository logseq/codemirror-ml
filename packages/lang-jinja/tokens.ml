(* Adapted from @codemirror/lang-jinja 6.0.1, src/tokens.ts,
   e317d9b9da2ab0e04ad8f181348870ca44c18e1c.
   Copyright (C) 2025 by Marijn Haverbeke and others. See LICENSE. *)

open Lezer_lr
open Parser_data.Terms
module Input = Token.Input_stream

let is_tag_space = function 32 | 10 -> true | _ -> false
let is_ascii_letter ch = (ch >= 65 && ch <= 90) || (ch >= 97 && ch <= 122)

let skip_inline_comment input scan =
  let rec skip scan =
    let ch = Input.peek input scan in
    if ch < 0 || ch = 10 then scan else skip (scan + 1)
  in
  skip scan

let tag_size input =
  let rec scan_prefix scan size =
    match Input.peek input scan with
    | ch when is_tag_space ch -> scan_prefix (scan + 1) size
    | 35 -> scan_prefix (skip_inline_comment input (scan + 1)) size
    | 45 when size = 2 -> scan_prefix (scan + 1) (scan + 1)
    | _ -> size
  in
  scan_prefix 2 2

let base input _ =
  let start = Input.pos input in
  let rec scan () =
    let ch = Input.next input in
    if ch >= 0 then
      match (if ch = 123 then Input.peek input 1 else -1) with
      | 123 | 35 | 37 as delimiter ->
          if Input.pos input = start then begin
            let term, size =
              match delimiter with
              | 123 -> (t_interpolationStart, 2)
              | 35 -> (t_commentTagStart, 2)
              | _ -> (t_tagStart, tag_size input)
            in
            Input.accept_token ~end_offset:size input term
          end
      | _ ->
          ignore (Input.advance input);
          if ch <> 10 then scan ()
  in
  scan ();
  if Input.pos input > start then Input.accept_token input t_text

let at_raw_end input =
  let rec skip_space offset =
    if is_tag_space (Input.peek input offset) then skip_space (offset + 1)
    else offset
  in
  let offset = skip_space 2 in
  let closing = "endraw" in
  let rec matches i =
    let ch = Input.peek input (offset + i) in
    if i = String.length closing then not (is_ascii_letter ch)
    else ch = Char.code closing.[i] && matches (i + 1)
  in
  matches 0

let raw input _ =
  let start = Input.pos input in
  let rec scan () =
    let ch = Input.next input in
    if ch = 123 && Input.peek input 1 = 37 && at_raw_end input then begin
      if Input.pos input = start then
        Input.accept_token ~end_offset:2 input t_endrawTagStart
    end
    else if ch >= 0 then begin
      ignore (Input.advance input);
      if ch <> 10 then scan ()
    end
  in
  scan ();
  if Input.pos input > start then Input.accept_token input t_rawText

let base =
  let open Token in
  external_ base

let raw =
  let open Token in
  external_ raw
