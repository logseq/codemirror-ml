(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type tokenizer = Base | String | Comment of int

type state = {
  mutable tokenizer : tokenizer;
  mutable blank_run : (Text.t * int) option;
}

let at line i = if i >= 0 && i < Text.length line then Text.get line i else -1
let is line i char = at line i = Char.code char
let digit code = code >= 48 && code <= 57
let letter code = (code >= 65 && code <= 90) || (code >= 97 && code <= 122)
let id_start code = letter code || code = 36
let id_char code = id_start code || digit code
let word code = letter code || digit code || code = 95

let rec take line predicate i =
  if predicate (at line i) then take line predicate (i + 1) else i

let take_char line char = take line (( = ) (Char.code char))

let literal line i pattern =
  let rec equal j =
    j = String.length pattern || (is line (i + j) pattern.[j] && equal (j + 1))
  in
  equal 0

let identifier line from =
  if id_start (at line from) then take line id_char (from + 1) else from

(* Dotted, fractional and plain forms of the two numeric alphabets. *)
let float_tail line alphabet start stop =
  if is line stop '.' then
    if stop > start || alphabet (at line (stop + 1)) then
      take line alphabet (stop + 1)
    else stop
  else stop

let float line alphabet start =
  float_tail line alphabet start (take line alphabet start)

let precision line stop =
  if not (is line stop '\x60') then stop
  else
    let digits = if is line (stop + 1) '\x60' then stop + 2 else stop + 1 in
    let finish = float line digit digits in
    if finish = digits then stop + 1 else finish

let exponent line stop =
  if not (literal line stop "*^") then stop
  else
    let digits =
      if is line (stop + 2) '+' || is line (stop + 2) '-' then stop + 3
      else stop + 2
    in
    let finish = take line digit digits in
    if finish = digits then stop else finish

let number line start =
  let digits = take line digit start in
  let mantissa = digits + 2 in
  let base_form =
    if digits > start && literal line digits "^^" then float line word mantissa
    else mantissa
  in
  let stop =
    if base_form > mantissa then base_form
    else float_tail line digit start digits
  in
  exponent line (precision line stop)

let atom line start stop =
  if
    is line stop '['
    && ((literal line start "In" && stop = start + 2)
       || (literal line start "Out" && stop = start + 3))
  then
    let close = take line digit (stop + 1) in
    if is line close ']' then Some (close + 1) else None
  else None

let rec context line stop =
  if not (is line stop '\x60') then stop
  else
    let finish = identifier line (stop + 1) in
    if finish = stop + 1 then stop + 1 else context line finish

let rec message_context line stop =
  if not (is line stop '\x60') then stop
  else
    let finish = take line id_char (stop + 1) in
    if finish = stop + 1 then stop else message_context line finish

let line_terminator = function 10 | 13 | 0x2028 | 0x2029 -> true | _ -> false

let pattern_tail = function
  | -1 | 58 | 61 | 62 | 126 | 64 | 94 | 38 | 42 | 41 | 91 | 93 | 39 | 63 | 44
  | 124 ->
      false
  | _ -> true

let named_pattern line stop =
  let colon = take line Stream.is_whitespace_code_unit stop in
  if is line colon ':' && pattern_tail (at line (colon + 1)) then
    Some
      (take line
         (fun code -> code >= 0 && not (line_terminator code))
         (colon + 2))
  else None

let finish stream stop style =
  Stream.set_pos stream stop;
  Some style

let identifier_token stream line start stop =
  match atom line start stop with
  | Some last -> finish stream last "atom"
  | None -> (
      let colon = message_context line stop in
      let tag = colon + 2 in
      if literal line colon "::usage" then finish stream (tag + 5) "meta"
      else if literal line colon "::" && id_start (at line tag) then
        let stop = identifier line tag in
        finish stream
          (if is line stop ':' then stop + 1 else stop)
          "string.special"
      else
        match named_pattern line stop with
        | Some last -> finish stream last "variableName.special"
        | None ->
            if is line stop '_' then
              let blank = take_char line '_' (stop + 1) in
              finish stream (identifier line blank) "variableName.special"
            else finish stream (context line stop) "keyword")

let blank_token stream state line start =
  (* A run without a type name yields one operator per underscore. Remember
     where the failed lookahead ended to avoid rescanning that same run. *)
  match state.blank_run with
  | Some (source, stop) when source == line && start < stop ->
      if start + 1 = stop then state.blank_run <- None;
      finish stream (start + 1) "operator"
  | _ ->
      let run_end = take_char line '_' (start + 1) in
      let stop = identifier line run_end in
      if stop > run_end then (
        state.blank_run <- None;
        finish stream stop "variableName.special")
      else (
        state.blank_run <-
          (if start + 1 < run_end then Some (line, run_end) else None);
        finish stream (start + 1) "operator")

let string stream state line start =
  let rec scan i escaped =
    match at line i with
    | -1 -> i
    | 34 when not escaped ->
        state.tokenizer <- Base;
        i + 1
    | code -> scan (i + 1) ((not escaped) && code = 92)
  in
  finish stream (scan start false) "string"

let comment stream state line start depth =
  let rec scan i previous depth =
    if depth = 0 then (
      state.tokenizer <- Base;
      i)
    else
      match at line i with
      | -1 ->
          state.tokenizer <- Comment depth;
          i
      | code ->
          let depth =
            match (previous, code) with
            | 40, 42 -> depth + 1
            | 42, 41 -> depth - 1
            | _ -> depth
          in
          scan (i + 1) code depth
  in
  finish stream (scan start (-1) depth) "comment"

let operator = function
  | '\\' | '+' | '-' | '*' | '/' | ',' | ';' | '.' | ':' | '@' | '~' | '=' | '>'
  | '<' | '&' | '|' | '_' | '\x60' | '\'' | '^' | '?' | '!' | '%' ->
      true
  | _ -> false

let base stream state line start =
  let code = at line start in
  if code <> 95 then state.blank_run <- None;
  match code with
  | -1 -> Some "error"
  | 34 ->
      state.tokenizer <- String;
      string stream state line (start + 1)
  | 40 when is line (start + 1) '*' -> comment stream state line (start + 2) 1
  | 35 ->
      let hashes = take_char line '#' (start + 1) in
      let stop =
        if hashes = start + 1 && id_start (at line hashes) then
          identifier line hashes
        else if digit (at line hashes) then hashes + 1
        else hashes
      in
      finish stream stop "variableName.constant"
  | 92 when is line (start + 1) '[' && id_start (at line (start + 2)) ->
      let close = identifier line (start + 2) in
      if is line close ']' then finish stream (close + 1) "character"
      else finish stream (start + 1) "operator"
  | 40 | 41 | 91 | 93 | 123 | 125 -> finish stream (start + 1) "bracket"
  | 95 -> blank_token stream state line start
  | 96 when id_start (at line (start + 1)) ->
      finish stream (context line (identifier line (start + 1))) "keyword"
  | code when id_start code ->
      identifier_token stream line start (identifier line start)
  | code when digit code || (code = 46 && digit (at line (start + 1))) ->
      finish stream (number line start) "number"
  | code when code <= 127 && operator (Char.chr code) ->
      finish stream (start + 1) "operator"
  | _ -> finish stream (start + 1) "error"

let token stream state =
  if Stream.eat_space stream then None
  else
    let line = Stream.string stream and start = Stream.pos stream in
    match state.tokenizer with
    | Base -> base stream state line start
    | String -> string stream state line start
    | Comment depth -> comment stream state line start depth

let mathematica =
  Mode.Parser.create ~name:"mathematica"
    ~start_state:(fun _ -> { tokenizer = Base; blank_run = None })
    ~copy_state:(fun state -> { tokenizer = state.tokenizer; blank_run = None })
    ~language_data:(Mode.data ~block:("(*", "*)") [])
    token
