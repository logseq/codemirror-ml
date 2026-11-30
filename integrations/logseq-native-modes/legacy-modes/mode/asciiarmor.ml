(* From @codemirror/legacy-modes 6.5.5, mode/asciiarmor.js.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type armor_type = Text.t option

type phase =
  | Top
  | Headers of armor_type
  | Header of armor_type
  | Body of armor_type
  | End

type state = { mutable phase : phase }

let begin_marker = Mode.regexp {|^-----BEGIN (.*)?-----\s*$|}
let end_marker = Mode.regexp {|^-----END (.*)?-----\s*$|}
let header_name = Mode.regexp {|^\w+:|}

let marker stream pattern =
  if Stream.sol stream then
    Option.map
      (fun captures -> Option.map Text.compact captures.(1))
      (Mode.match_regexp pattern stream)
  else None

let error_if_not_empty stream =
  ignore (Stream.eat_space stream);
  let error = not (Stream.eol stream) in
  Stream.skip_to_end stream;
  if error then Some "error" else None

let base64 unit =
  (unit >= 65 && unit <= 90)
  || (unit >= 97 && unit <= 122)
  || (unit >= 48 && unit <= 57)
  || unit = 43 || unit = 47 || unit = 61

let body stream =
  let text = Stream.string stream in
  let length = Text.length text in
  let rec scan index =
    if index < length && base64 (Text.get text index) then scan (index + 1)
    else index
  in
  let start = Stream.pos stream in
  let stop = scan start in
  if stop > start then (
    Stream.set_pos stream stop;
    None)
  else (
    ignore (Stream.next stream);
    Some "error")

let token stream state =
  match state.phase with
  | Top -> (
      match marker stream begin_marker with
      | Some kind ->
          state.phase <- Headers kind;
          Some "tag"
      | None -> error_if_not_empty stream)
  | Headers kind ->
      if
        Stream.sol stream
        && Option.is_some (Mode.match_regexp header_name stream)
      then (
        state.phase <- Header kind;
        Some "atom")
      else
        let error = error_if_not_empty stream in
        if Option.is_some error then state.phase <- Body kind;
        error
  | Header kind ->
      Stream.skip_to_end stream;
      state.phase <- Headers kind;
      Some "string"
  | Body kind -> (
      match marker stream end_marker with
      | Some closing when Option.equal Text.equal kind closing ->
          state.phase <- End;
          Some "tag"
      | Some _ -> Some "error"
      | None -> body stream)
  | End -> error_if_not_empty stream

let blank_line state _ =
  match state.phase with
  | Headers kind -> state.phase <- Body kind
  | Top | Header _ | Body _ | End -> ()

let ascii_armor =
  Mode.Parser.create ~name:"asciiarmor" ~blank_line
    ~start_state:(fun _ -> { phase = Top })
    ~copy_state:(fun state -> { phase = state.phase })
    token
