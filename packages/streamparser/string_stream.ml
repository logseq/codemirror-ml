(* Ported from @codemirror/streamparser at 9419d08a7c8559151f73545425e1953fb1d2e0f8.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Text = Codemirror_unicode.Utf16
module Line_cache = Codemirror_ml_typed_key.Make ()

type 'a cache_key = 'a Line_cache.t
let cache_key = Line_cache.create

let is_whitespace_code_unit = function
  | 0x0009 | 0x000a | 0x000b | 0x000c | 0x000d | 0x0020 | 0x00a0 | 0x1680
  | 0x2028 | 0x2029 | 0x202f | 0x205f | 0x3000 | 0xfeff ->
      true
  | n -> n >= 0x2000 && n <= 0x200a

type t = {
  mutable string : Text.t;
  tab_size : int;
  mutable indent_unit : int;
  override_indent : int option;
  mutable pos : int;
  mutable start : int;
  mutable last_column_pos : int;
  mutable last_column_value : int;
  mutable cached_indentation : int option;
  mutable cached_line : Line_cache.packed option;
}

let create ?override_indent ~tab_size ~indent_unit string =
  if tab_size <= 0 then invalid_arg "String_stream.create: nonpositive tab size";
  {
    string;
    tab_size;
    indent_unit;
    override_indent;
    pos = 0;
    start = 0;
    last_column_pos = 0;
    last_column_value = 0;
    cached_indentation = None;
    cached_line = None;
  }

let string stream = stream.string
let set_string stream string =
  if stream.string != string then (
    stream.string <- string;
    stream.cached_indentation <- None;
    stream.cached_line <- None)

let memoize_line key prepare stream =
  let cached = match stream.cached_line with
    | None -> None
    | Some packed -> Line_cache.project key packed
  in
  match cached with
  | Some value -> value
  | None ->
      let value = prepare stream.string in
      stream.cached_line <- Some (Line_cache.pack key value);
      value
let indent_unit stream = stream.indent_unit
let set_indent_unit stream indent_unit = stream.indent_unit <- indent_unit
let pos stream = stream.pos
let set_pos stream pos = stream.pos <- pos
let start stream = stream.start
let set_start stream start = stream.start <- start
let eol stream = stream.pos >= Text.length stream.string
let sol stream = stream.pos = 0

let code_unit_at text index =
  if index < 0 || index >= Text.length text then None
  else Some (Text.get text index)

let char_at stream =
  if stream.pos < 0 || eol stream then Text.empty
  else Text.sub stream.string stream.pos 1

let peek stream =
  let char = char_at stream in
  if Text.length char = 0 then None else Some char

let next stream =
  if eol stream then None
  else
    let char = char_at stream in
    stream.pos <- stream.pos + 1;
    Some char

type matcher =
  | String of Text.t
  | Predicate of (Text.t -> bool)
  | Regexp_test of (Text.t -> bool)

let eat stream matcher =
  let char = char_at stream in
  let matched =
    match matcher with
    | String literal -> Text.equal char literal
    | Predicate test | Regexp_test test -> Text.length char <> 0 && test char
  in
  if matched then (
    stream.pos <- stream.pos + 1;
    Some char)
  else None

let eat_while stream matcher =
  let start = stream.pos in
  let rec consume () =
    match eat stream matcher with
    | Some char when Text.length char <> 0 -> consume ()
    | _ -> stream.pos > start
  in
  consume ()

let eat_space stream =
  let start = stream.pos in
  let rec consume () =
    match code_unit_at stream.string stream.pos with
    | Some unit when is_whitespace_code_unit unit ->
        stream.pos <- stream.pos + 1;
        consume ()
    | _ -> stream.pos > start
  in
  consume ()

let skip_to_end stream = stream.pos <- Text.length stream.string

let find_substring text from needle =
  let length = Text.length text in
  let needle_length = Text.length needle in
  if needle_length = 0 then Some from
  else if needle_length > length - from then None
  else if needle_length = 1 then
    let unit = Text.get needle 0 in
    let rec find index =
      if index = length then None
      else if Text.get text index = unit then Some index
      else find (index + 1)
    in
    find from
  else
    (* Knuth-Morris-Pratt. On a mismatch, keep the longest matched prefix
       that is also a suffix, so overlapping matches never rescan the line. *)
    let fallback = Array.make needle_length 0 in
    let rec advance matched unit =
      if Text.get needle matched = unit then matched + 1
      else if matched = 0 then 0
      else advance fallback.(matched - 1) unit
    in
    for index = 1 to needle_length - 1 do
      fallback.(index) <- advance fallback.(index - 1) (Text.get needle index)
    done;
    let rec find index matched =
      if index = length then None
      else
        let matched = advance matched (Text.get text index) in
        if matched = needle_length then Some (index + 1 - needle_length)
        else find (index + 1) matched
    in
    find from 0

let skip_to stream needle =
  let from = min (Text.length stream.string) (max 0 stream.pos) in
  match find_substring stream.string from needle with
  | None -> false
  | Some index ->
      stream.pos <- index;
      true

let back_up stream count = stream.pos <- stream.pos - count

let advance_column ~tab_size column code_unit =
  if code_unit = 9 then column + tab_size - (column mod tab_size)
  else column + 1

let rec count_columns text ~tab_size ~stop index column =
  if index >= stop then column
  else if index >= Text.length text then column + (stop - index)
  else
    let column = advance_column ~tab_size column (Text.get text index) in
    count_columns text ~tab_size ~stop (index + 1) column

let column stream =
  if stream.last_column_pos < stream.start then (
    stream.last_column_value <-
      count_columns stream.string ~tab_size:stream.tab_size ~stop:stream.start
        stream.last_column_pos stream.last_column_value;
    stream.last_column_pos <- stream.start);
  stream.last_column_value

let indentation stream =
  match (stream.override_indent, stream.cached_indentation) with
  | Some indent, _ | _, Some indent -> indent
  | None, None ->
      let length = Text.length stream.string in
      let rec scan index column =
        if index = length then column
        else
          let unit = Text.get stream.string index in
          if is_whitespace_code_unit unit then
            scan (index + 1) (advance_column ~tab_size:stream.tab_size column unit)
          else column
      in
      let indent = scan 0 0 in
      stream.cached_indentation <- Some indent;
      indent

let slice_index text index =
  let length = Text.length text in
  if index < 0 then max 0 (length + index) else min length index

let match_string ?(consume = true) ?lowercase stream pattern =
  let from = slice_index stream.string stream.pos in
  let length = Text.length pattern in
  let candidate =
    Text.sub stream.string from (min length (Text.length stream.string - from))
  in
  let matched =
    match lowercase with
    | None -> Text.equal candidate pattern
    | Some convert ->
        let candidate = convert candidate in
        let pattern = convert pattern in
        Text.equal candidate pattern
  in
  if matched && consume then stream.pos <- stream.pos + length;
  matched

type 'a regexp_match = { index : int option; first : Text.t; result : 'a }

let match_regexp ?(consume = true) stream matcher =
  let from = slice_index stream.string stream.pos in
  let suffix = Text.sub stream.string from (Text.length stream.string - from) in
  match matcher suffix with
  | None -> None
  | Some { index = Some index; _ } when index > 0 -> None
  | Some { first; result; _ } ->
      if consume then stream.pos <- stream.pos + Text.length first;
      Some result

let current stream =
  let from = slice_index stream.string stream.start in
  let to_ = slice_index stream.string stream.pos in
  Text.sub stream.string from (max 0 (to_ - from))
