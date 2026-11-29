(* From @codemirror/legacy-modes 6.5.5, mode/http.js.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type phase =
  | Start
  | Status_code
  | Status_text
  | Path
  | Protocol
  | Header
  | Body

type state = { mutable phase : phase }

let http_prefix = Mode.text "HTTP/"
let digit unit = unit >= 48 && unit <= 57
let upper unit = unit >= 65 && unit <= 90
let space = Stream.is_whitespace_code_unit
let horizontal unit = unit = 9 || unit = 32

let unit_at text index =
  if index < Text.length text then Text.get text index else -1

let rec scan text predicate index =
  if predicate (unit_at text index) then scan text predicate (index + 1)
  else index

let version stream text start =
  Stream.match_string ~consume:false stream http_prefix
  && digit (unit_at text (start + 5))
  && unit_at text (start + 6) = 46
  && digit (unit_at text (start + 7))

let header_end text start =
  let rec scan index =
    match unit_at text index with
    | 58 -> Some (index + 1)
    | -1 | 10 | 13 | 0x2028 | 0x2029 -> None
    | _ -> scan (index + 1)
  in
  scan start

let status_code text start =
  let rec scan index code =
    let unit = unit_at text index in
    if digit unit then scan (index + 1) (min ((10 * code) + unit - 48) 400)
    else (index, code)
  in
  scan start 0

let token stream state =
  let phase = state.phase in
  if phase <> Header && phase <> Body && Stream.eat_space stream then None
  else
    let text = Stream.string stream in
    let start = Stream.pos stream in
    let finish style =
      Stream.skip_to_end stream;
      style
    in
    let transition next stop style =
      state.phase <- next;
      Stream.set_pos stream stop;
      Some style
    in
    let fail_first_line () =
      state.phase <- Header;
      finish (Some "error")
    in
    match phase with
    | Start ->
        if version stream text start then
          transition Status_code (start + 8) "keyword"
        else
          let stop = scan text upper start in
          if stop > start && horizontal (unit_at text stop) then
            transition Path stop "keyword"
          else fail_first_line ()
    | Status_code ->
        let stop, status = status_code text start in
        if stop = start then fail_first_line ()
        else
          let style =
            if status >= 100 && status < 400 then "atom" else "error"
          in
          transition Status_text stop style
    | Status_text ->
        state.phase <- Header;
        finish None
    | Path ->
        let stop =
          scan text (fun unit -> unit <> -1 && not (space unit)) start
        in
        transition Protocol stop "string.special"
    | Protocol ->
        if start + 8 = Text.length text && version stream text start then
          transition Header (start + 8) "keyword"
        else fail_first_line ()
    | Header -> (
        if (not (Stream.sol stream)) || horizontal (unit_at text start) then
          finish (Some "string")
        else
          match header_end text start with
          | Some stop -> transition Header stop "atom"
          | None -> finish (Some "error"))
    | Body -> finish None

let http =
  Mode.Parser.create ~name:"http"
    ~blank_line:(fun state _ -> state.phase <- Body)
    ~start_state:(fun _ -> { phase = Start })
    ~copy_state:(fun state -> { phase = state.phase })
    token
