(* From @codemirror/legacy-modes 6.5.5, mode/protobuf.js.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

let keywords =
  [
    "package";
    "message";
    "import";
    "syntax";
    "required";
    "optional";
    "repeated";
    "reserved";
    "default";
    "extensions";
    "packed";
    "bool";
    "bytes";
    "double";
    "enum";
    "float";
    "string";
    "int32";
    "int64";
    "uint32";
    "uint64";
    "sint32";
    "sint64";
    "fixed32";
    "fixed64";
    "sfixed32";
    "sfixed64";
    "option";
    "service";
    "rpc";
    "returns";
  ]

let comment = Mode.text "//"
let digit unit = unit >= 48 && unit <= 57
let upper unit = unit >= 65 && unit <= 90
let lower unit = unit >= 97 && unit <= 122
let ascii_word unit = digit unit || upper unit || lower unit || unit = 95

let hex unit =
  digit unit || (unit >= 65 && unit <= 70) || (unit >= 97 && unit <= 102)

let unit_at text index =
  if index < Text.length text then Text.get text index else -1

let rec scan text predicate index =
  if predicate (unit_at text index) then scan text predicate (index + 1)
  else index

let after_sign text index =
  match unit_at text index with 43 | 45 -> index + 1 | _ -> index

let exponent text index =
  match unit_at text index with
  | 68 | 69 | 100 | 101 ->
      let start = after_sign text (index + 1) in
      let stop = scan text digit start in
      if stop > start then stop else index
  | _ -> index

let number text start =
  let first = after_sign text start in
  let hexadecimal =
    unit_at text first = 48
    && unit_at text (first + 1) = 120
    && hex (unit_at text (first + 2))
  in
  if hexadecimal then scan text hex (first + 2)
  else
    let integer = scan text digit first in
    if unit_at text integer = 46 && digit (unit_at text (integer + 1)) then
      exponent text (scan text digit (integer + 1))
    else if integer > first then exponent text integer
    else start

let quoted text start quote =
  (* A pair of delimiters is consumed greedily. If the remainder has no
     closing delimiter, the regexp backtracks to the last viable close. *)
  let rec seek_close index fallback =
    let index = scan text (fun unit -> unit <> -1 && unit <> quote) index in
    if index = Text.length text then fallback
    else if unit_at text (index + 1) = quote then
      seek_close (index + 2) (index + 1)
    else index + 1
  in
  seek_close (start + 1) start

let matches_keyword text start stop keyword =
  let length = String.length keyword in
  if stop - start <> length then false
  else
    let rec matches offset =
      if offset = length then true
      else
        let unit = Text.get text (start + offset) in
        let folded = if upper unit then unit + 32 else unit in
        folded = Char.code keyword.[offset] && matches (offset + 1)
    in
    matches 0

let token stream () =
  if Stream.eat_space stream then None
  else if Stream.match_string stream comment then (
    Stream.skip_to_end stream;
    Some "comment")
  else
    let text = Stream.string stream in
    let start = Stream.pos stream in
    let first = unit_at text start in
    let consume stop style =
      Stream.set_pos stream stop;
      Some style
    in
    let next () =
      ignore (Stream.next stream);
      None
    in
    if digit first || first = 46 || first = 43 || first = 45 then
      let stop = number text start in
      if stop > start then consume stop "number" else next ()
    else if first = 34 || first = 39 then
      let stop = quoted text start first in
      if stop > start then consume stop "string" else next ()
    else if upper first || lower first || first = 95 || first >= 0xa1 then
      let word_stop = scan text ascii_word start in
      if List.exists (matches_keyword text start word_stop) keywords then
        consume word_stop "keyword"
      else
        let stop =
          scan text (fun unit -> ascii_word unit || unit >= 0xa1) word_stop
        in
        consume stop "variable"
    else next ()

let protobuf =
  let language_data = Mode.data ~autocomplete:keywords [] in
  Mode.Parser.create ~name:"protobuf" ~language_data
    ~start_state:(fun _ -> ())
    ~copy_state:Fun.id token
