(* Ported from @codemirror/legacy-modes 6.5.5 at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module S = Mode.Stream
module T = Mode.Text

type tokenizer = Base | Transpose | Comment
type state = { mutable tokenizer : tokenizer }

let ascii = Char.code
let unit line index = if index < T.length line then T.get line index else -1
let digit n = n >= ascii '0' && n <= ascii '9'

let letter n =
  (n >= ascii 'A' && n <= ascii 'Z') || (n >= ascii 'a' && n <= ascii 'z')

let word n = letter n || digit n || n = ascii '_'

let hex n =
  digit n
  || (n >= ascii 'A' && n <= ascii 'F')
  || (n >= ascii 'a' && n <= ascii 'f')

let rec scan line index predicate =
  if index < T.length line && predicate (T.get line index) then
    scan line (index + 1) predicate
  else index

let word_regexp words =
  Mode.regexp
    ("^(?:" ^ String.concat "|" (String.split_on_char ' ' words) ^ ")$")

let builtins =
  word_regexp
    "error eval function abs acos atan asin cos cosh exp log prod sum log10 \
     max min sign sin sinh sqrt tan reshape break zeros default margin round \
     ones rand syn ceil floor size clear zeros eye mean std cov det eig inv \
     norm rank trace expm logm sqrtm linspace plot title xlabel ylabel legend \
     text grid meshgrid mesh num2str fft ifft arrayfun cellfun input fliplr \
     flipud ismember"

let keywords =
  word_regexp
    "return case switch else elseif end endif endfunction if otherwise do for \
     while try catch classdef properties events methods global persistent \
     endfor endwhile printf sprintf disp until continue pkg"

let special_numbers = word_regexp "nan NaN inf Inf"

let signed_start line pos =
  match unit line pos with 43 | 45 -> pos + 1 | _ -> pos

let exponent_end line pos =
  match unit line pos with
  | 69 | 101 | 68 | 100 ->
      let exponent = signed_start line (pos + 1) in
      let stop = scan line exponent digit in
      if stop > exponent then stop else pos
  | _ -> pos

let imaginary_end line pos =
  match unit line pos with 105 | 106 -> pos + 1 | _ -> pos

let number_end line start =
  let from = signed_start line start in
  let hex_stop =
    if unit line from = ascii '0' && unit line (from + 1) = ascii 'x' then
      scan line (from + 2) hex
    else from
  in
  if hex_stop > from + 2 then imaginary_end line hex_stop
  else
    let whole = scan line from digit in
    let fraction =
      if unit line whole = ascii '.' then scan line (whole + 1) digit else whole
    in
    if fraction > whole + 1 then imaginary_end line (exponent_end line fraction)
    else if whole > from then imaginary_end line (exponent_end line whole)
    else start

let string_token stream line start quote =
  let length = T.length line in
  let rec loop index =
    if index = length then (
      S.set_pos stream index;
      "error")
    else if T.get line index <> quote then loop (index + 1)
    else if unit line (index + 1) = quote then loop (index + 2)
    else (
      S.set_pos stream (index + 1);
      "string")
  in
  Some (loop (start + 1))

let base stream state line start =
  let ch = unit line start in
  let advance stop style =
    S.set_pos stream stop;
    style
  in
  let number =
    if digit ch || ch = ascii '.' || ch = ascii '+' || ch = ascii '-' then
      number_end line start
    else start
  in
  if S.eat_space stream then None
  else if ch = ascii '%' || ch = ascii '#' then (
    if ch = ascii '%' && unit line (start + 1) = ascii '{' then
      state.tokenizer <- Comment;
    S.skip_to_end stream;
    Some "comment")
  else if number > start then advance number (Some "number")
  else
    match ch with
    | 34 | 39 -> string_token stream line start ch
    | n when letter n || n = ascii '_' || n >= 0xa1 -> (
        let ascii_end = scan line start word in
        let style =
          if ascii_end = start || ascii_end - start > 16 then None
          else
            let prefix = T.sub line start (ascii_end - start) in
            if Mode.test special_numbers prefix then Some "number"
            else if Mode.test keywords prefix then Some "keyword"
            else if Mode.test builtins prefix then Some "builtin"
            else None
        in
        match style with
        | Some _ -> advance ascii_end style
        | None ->
            let stop = scan line ascii_end (fun n -> word n || n >= 0xa1) in
            advance stop (Some "variable"))
    (* Single operators take precedence over double operators and delimiters
       with the same prefix. *)
    | 43 | 45 | 42 | 47 | 38 | 124 | 94 | 126 | 60 | 62 | 33 | 64 | 92 ->
        advance (start + 1) (Some "operator")
    | 61 when unit line (start + 1) = 61 ->
        advance (start + 2) (Some "operator")
    | 46
      when match unit line (start + 1) with
           | 43 | 45 | 42 | 47 | 94 | 92 -> true
           | _ -> false ->
        advance (start + 2) (Some "operator")
    | 40 | 91 | 123 | 125 | 44 | 58 | 61 | 59 | 46 -> advance (start + 1) None
    | 93 | 41 ->
        state.tokenizer <- Transpose;
        advance (start + 1) None
    | -1 -> Some "error"
    | _ -> advance (start + 1) (Some "error")

let token stream state =
  let line = S.string stream and start = S.pos stream in
  let style =
    match state.tokenizer with
    | Base -> base stream state line start
    | Transpose ->
        state.tokenizer <- Base;
        if (not (S.sol stream)) && unit line start = ascii '\'' then (
          S.set_pos stream (start + 1);
          Some "operator")
        else base stream state line start
    | Comment ->
        let rec last_close index last =
          match unit line index with
          | -1 | 10 | 13 | 0x2028 | 0x2029 -> last
          | 37 when unit line (index + 1) = ascii '}' ->
              last_close (index + 2) (index + 2)
          | _ -> last_close (index + 1) last
        in
        let stop = last_close start (-1) in
        if stop < 0 then S.skip_to_end stream
        else (
          S.set_pos stream stop;
          state.tokenizer <- Base);
        Some "comment"
  in
  (match style with
  | Some ("number" | "variable") -> state.tokenizer <- Transpose
  | _ -> ());
  style

let octave =
  Mode.Parser.create ~name:"octave"
    ~start_state:(fun _ -> { tokenizer = Base })
    ~copy_state:(fun state -> { tokenizer = state.tokenizer })
    ~language_data:(Mode.data ~line:"%" []) token
