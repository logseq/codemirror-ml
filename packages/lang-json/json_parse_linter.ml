(* CodeMirror's jsonParseLinter behavior at ef0c630e5f3735f3c8c1c3d39ea10cde0046cc85.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT.
   The syntax diagnostics follow V8 13.6.233.17-node.53 in Node v24.21.0. *)

open Codemirror_ml_state
module Lint = Codemirror_ml_lint.Lint
module Input_text = Lezer_common.Input.Text

type cursor = {
  chunks : Text.Cursor.t;
  length : int;
  mutable chunk : Utf16.t;
  mutable chunk_start : int;
  mutable chunk_end : int;
  mutable pos : int;
  mutable unit : int;
  mutable ascii : char;
}

let read_unit cursor =
  if cursor.pos = cursor.length then -1
  else (
    if cursor.pos = cursor.chunk_end then (
      let chunk = Text.Cursor.next cursor.chunks |> Text.Cursor.value in
      cursor.chunk <- chunk;
      cursor.chunk_start <- cursor.pos;
      cursor.chunk_end <- cursor.pos + Utf16.length chunk);
    Utf16.get cursor.chunk (cursor.pos - cursor.chunk_start))

let refresh cursor =
  let unit = read_unit cursor in
  cursor.unit <- unit;
  cursor.ascii <-
    (if unit >= 0 && unit <= 0x7f then Stdlib.Char.chr unit else '\xff')

let cursor doc =
  let cursor =
    {
      chunks = Text.iter doc;
      length = Text.length doc;
      chunk = Utf16.empty;
      chunk_start = 0;
      chunk_end = 0;
      pos = 0;
      unit = -1;
      ascii = '\xff';
    }
  in
  refresh cursor;
  cursor

let advance cursor =
  cursor.pos <- cursor.pos + 1;
  refresh cursor

let rec skip_whitespace cursor =
  match cursor.ascii with
  | '\t' | '\r' | '\n' | ' ' ->
      advance cursor;
      skip_whitespace cursor
  | _ -> ()

let take cursor char =
  if cursor.ascii = char then (
    advance cursor;
    true)
  else false

type error = Unexpected | Located of string

exception Syntax of int * error

let fail cursor error = raise_notrace (Syntax (cursor.pos, error))
let located cursor message = fail cursor (Located message)

let unexpected cursor =
  match cursor.ascii with
  | '0' .. '9' | '-' -> located cursor "Unexpected number in JSON"
  | '"' -> located cursor "Unexpected string in JSON"
  | _ -> fail cursor Unexpected

let rec scan_digits cursor =
  match cursor.ascii with
  | '0' .. '9' ->
      advance cursor;
      scan_digits cursor
  | _ -> ()

let require_digits cursor message =
  let start = cursor.pos in
  scan_digits cursor;
  if cursor.pos = start then located cursor message

let scan_number cursor =
  ignore (take cursor '-');
  if take cursor '0' then
    match cursor.ascii with
    | '0' .. '9' -> located cursor "Unexpected number in JSON"
    | _ -> ()
  else require_digits cursor "No number after minus sign in JSON";
  if take cursor '.' then
    require_digits cursor "Unterminated fractional number in JSON";
  if take cursor 'e' || take cursor 'E' then (
    ignore (take cursor '+' || take cursor '-');
    require_digits cursor "Exponent part is missing a number in JSON")

let scan_literal cursor literal =
  for index = 0 to String.length literal - 1 do
    if not (take cursor literal.[index]) then unexpected cursor
  done

let scan_escape cursor =
  match cursor.ascii with
  | '"' | '\\' | '/' | 'b' | 'f' | 'n' | 'r' | 't' -> advance cursor
  | 'u' ->
      advance cursor;
      for _ = 1 to 4 do
        match cursor.ascii with
        | '0' .. '9' | 'a' .. 'f' | 'A' .. 'F' -> advance cursor
        | _ -> located cursor "Bad Unicode escape in JSON"
      done
  | _ ->
      let unit = cursor.unit in
      if unit < 0 || unit > 0xff then unexpected cursor;
      located cursor "Bad escaped character in JSON"

let rec scan_string cursor =
  match cursor.unit with
  | -1 -> located cursor "Unterminated string in JSON"
  | 0x22 -> advance cursor
  | 0x5c ->
      advance cursor;
      scan_escape cursor;
      scan_string cursor
  | unit when unit < 0x20 ->
      located cursor "Bad control character in string literal in JSON"
  | _ ->
      advance cursor;
      scan_string cursor

(* These continuations record only the enclosing containers. All traversal is
   tail recursive, including deep nesting, and no JSON values are materialized. *)
type container = Array | Object
type step = Value | First_property | Next_property | After_value

let validate cursor =
  let rec loop containers step =
    skip_whitespace cursor;
    match step with
    | Value -> (
        match cursor.ascii with
        | '[' ->
            advance cursor;
            skip_whitespace cursor;
            if take cursor ']' then loop containers After_value
            else loop (Array :: containers) Value
        | '{' ->
            advance cursor;
            loop containers First_property
        | '"' ->
            advance cursor;
            scan_string cursor;
            loop containers After_value
        | '-' | '0' .. '9' ->
            scan_number cursor;
            loop containers After_value
        | 't' ->
            scan_literal cursor "true";
            loop containers After_value
        | 'f' ->
            scan_literal cursor "false";
            loop containers After_value
        | 'n' ->
            scan_literal cursor "null";
            loop containers After_value
        | _ -> unexpected cursor)
    | First_property when take cursor '}' -> loop containers After_value
    | First_property | Next_property ->
        if not (take cursor '"') then
          located cursor
            (if step = First_property then
               "Expected property name or '}' in JSON"
             else "Expected double-quoted property name in JSON");
        scan_string cursor;
        skip_whitespace cursor;
        if not (take cursor ':') then
          located cursor "Expected ':' after property name in JSON";
        loop (Object :: containers) Value
    | After_value -> (
        match containers with
        | [] ->
            if cursor.pos < cursor.length then
              located cursor "Unexpected non-whitespace character after JSON"
        | Array :: outer ->
            if take cursor ']' then loop outer After_value
            else if take cursor ',' then loop containers Value
            else
              located cursor "Expected ',' or ']' after array element in JSON"
        | Object :: outer ->
            if take cursor '}' then loop outer After_value
            else if take cursor ',' then loop outer Next_property
            else
              located cursor "Expected ',' or '}' after property value in JSON")
  in
  loop [] Value

let file_location doc pos =
  let input = cursor doc in
  let rec loop line line_start after_cr =
    if input.pos = pos then (line, pos - line_start + 1)
    else
      let unit = input.unit in
      advance input;
      match unit with
      | 0x0d -> loop (line + 1) input.pos true
      | 0x0a -> loop (if after_cr then line else line + 1) input.pos false
      | _ -> loop line line_start false
  in
  loop 1 0 false

let starts_at text start prefix =
  let width = String.length prefix in
  let rec matches index =
    index = width
    || (text.[start + index] = prefix.[index] && matches (index + 1))
  in
  start <= String.length text - width && matches 0

let decimal_at text start cap =
  let rec read index value =
    if index = String.length text then (index, value)
    else
      match text.[index] with
      | '0' .. '9' as char ->
          let digit = Stdlib.Char.code char - Stdlib.Char.code '0' in
          let value =
            if value > cap / 10 || (value = cap / 10 && digit > cap mod 10) then
              cap
            else (value * 10) + digit
          in
          read (index + 1) value
      | _ -> (index, value)
  in
  let stop, value = read start 0 in
  if stop = start then None else Some (stop, value)

let find_number text prefix cap accept =
  let prefix_length = String.length prefix in
  let rec find start =
    if start > String.length text - prefix_length then None
    else if starts_at text start prefix then
      match decimal_at text (start + prefix_length) cap with
      | None -> find (start + 1)
      | Some (stop, value) -> (
          match accept stop value with
          | Some _ as result -> result
          | None -> find (start + 1))
    else find (start + 1)
  in
  find 0

(* Some V8 messages have no explicit position but quote source text. The same
   CodeMirror regexes can match a position or a line and column inside it. *)
let quoted_position doc message =
  let length = Text.length doc in
  match
    find_number message "at position " length (fun _ value -> Some value)
  with
  | Some pos -> pos
  | None -> (
      let column_prefix = " column " in
      match
        find_number message "at line " max_int (fun stop line ->
            if starts_at message stop column_prefix then
              Option.map
                (fun (_, column) -> (line, column))
                (decimal_at message
                   (stop + String.length column_prefix)
                   (length + 1))
            else None)
      with
      | None -> 0
      | Some (line, column) ->
          let bounds = Text.line_bounds doc line in
          bounds.from + min (length - bounds.from) (column - 1))

let unexpected_message doc pos =
  let length = Text.length doc in
  let snippet from to_ =
    Text.slice_string doc ~from ~to_ () |> Input_text.to_wtf8
  in
  if pos = length then "Unexpected end of JSON input"
  else
    let token = snippet pos (pos + 1) in
    if length <= 20 then
      let source = snippet 0 length in
      match source with
      | "[object Object]" | "undefined" | "Infinity" | "NaN" ->
          Printf.sprintf "\"%s\" is not valid JSON" source
      | _ ->
          Printf.sprintf "Unexpected token '%s', \"%s\" is not valid JSON" token
            source
    else
      let context = 10 in
      let from = max 0 (pos - context) in
      let to_ = pos + min context (length - pos) in
      let before = if pos < context then "" else "..." in
      let after = if pos < length - context then "..." else "" in
      Printf.sprintf "Unexpected token '%s', %s\"%s\"%s is not valid JSON" token
        before (snippet from to_) after

let lint editor =
  let doc = Editor_state.doc editor in
  match validate (cursor doc) with
  | () -> []
  | exception Syntax (pos, error) -> (
      let offset, message =
        match error with
        | Located kind ->
            let line, column = file_location doc pos in
            ( pos,
              Printf.sprintf "%s at position %d (line %d column %d)" kind pos
                line column )
        | Unexpected ->
            let message = unexpected_message doc pos in
            (quoted_position doc message, message)
      in
      (* A quoted line followed by column zero can give upstream offset -1.
         The shared diagnostic contract validates nonnegative ranges. *)
      let offset = max 0 offset in
      match
        Lint.create ~severity:Lint.Error ~message
          { from = offset; to_ = offset }
      with
      | Ok diagnostic -> [ diagnostic ]
      | Error Lint.Invalid_range -> assert false)
