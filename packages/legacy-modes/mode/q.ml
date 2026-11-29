(* Ported from @codemirror/legacy-modes 6.5.5 at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module S = Mode.Stream
module T = Mode.Text
module Re = Codemirror_regexp

type tokenizer = Base | Block_comment | Comment_to_eof | Quoted
type cached_line = { source : T.t; input : Re.Utf16.t }

type state = {
  mutable tokenizer : tokenizer;
  mutable cached_line : cached_line option;
}

let ascii = Char.code
let unit line index = if index < T.length line then T.get line index else -1
let whitespace = S.is_whitespace_code_unit
let digit n = n >= ascii '0' && n <= ascii '9'

let letter n =
  (n >= ascii 'A' && n <= ascii 'Z') || (n >= ascii 'a' && n <= ascii 'z')

let word n = letter n || digit n || n = ascii '_'

let rec scan line index predicate =
  if index < T.length line && predicate (T.get line index) then
    scan line (index + 1) predicate
  else index

let rest_is_space line index = scan line index whitespace = T.length line

let keywords =
  let words =
    "abs acos aj aj0 all and any asc asin asof atan attr avg avgs bin by \
     ceiling cols cor cos count cov cross csv cut delete deltas desc dev \
     differ distinct div do each ej enlist eval except exec exit exp fby fills \
     first fkeys flip floor from get getenv group gtime hclose hcount hdel \
     hopen hsym iasc idesc if ij in insert inter inv key keys last like list \
     lj load log lower lsq ltime ltrim mavg max maxs mcount md5 mdev med meta \
     min mins mmax mmin mmu mod msum neg next not null or over parse peach pj \
     plist prd prds prev prior rand rank ratios raze read0 read1 reciprocal \
     reverse rload rotate rsave rtrim save scan select set setenv show signum \
     sin sqrt ss ssr string sublist sum sums sv system tables tan til trim txf \
     type uj ungroup union update upper upsert value var view views vs wavg \
     where where while within wj wj1 wsum xasc xbar xcol xcols xdesc xexp \
     xgroup xkey xlog xprev xrank"
  in
  Mode.regexp
    ("^(?:" ^ String.concat "|" (String.split_on_char ' ' words) ^ ")$")

let temporal =
  Mode.regexp ~flags:"y"
    ({|\d{4}\.\d{2}(?:m|\.\d{2}(?:[DT](?:\d{2}(?::\d{2}(?::\d{2}(?:\.\d{1,9})?)?)?)?)?)|}
   ^ {||\d+D(?:\d{2}(?::\d{2}(?::\d{2}(?:\.\d{1,9})?)?)?)|}
   ^ {||\d{2}:\d{2}(?::\d{2}(?:\.\d{1,9})?)?|\d+[ptuv]|})

let number =
  Mode.regexp ~flags:"y"
    {|0[NwW]|0x[\da-fA-F]*|[01]+b|\d+[chijn]|-?\d*(?:\.\d*)?(?:e[+-]?\d+)?[ef]?|}

let punctuation = function
  | 124 | 47 | 38 | 94 | 33 | 43 | 58 | 92 | 45 | 42 | 37 | 36 | 61 | 126 | 35
  | 59 | 64 | 62 | 60 | 44 | 63 | 95 | 39 | 91 | 40 | 93 | 41 | 123 | 125 ->
      true
  | _ -> false

let numeric_token stream state line start =
  let input =
    match state.cached_line with
    | Some cache when cache.source == line -> cache.input
    | _ ->
        let input = Re.Utf16.of_code_units (T.to_code_units line) in
        state.cached_line <- Some { source = line; input };
        input
  in
  let style, stop =
    match Re.exec ~last_index:start temporal input with
    | Some _, stop -> ("temporal", stop)
    | None, _ -> ("number", snd (Re.exec ~last_index:start number input))
  in
  let following = unit line stop in
  if
    following < 0 || punctuation following
    || following = ascii '"'
    || whitespace following
  then (
    S.set_pos stream stop;
    Some style)
  else (
    S.set_pos stream (stop + 1);
    Some "error")

let rec token stream state =
  let line = S.string stream and start = S.pos stream in
  let ch = unit line start in
  if S.sol stream then state.cached_line <- None;
  match state.tokenizer with
  | Base -> (
      let advance stop style =
        S.set_pos stream stop;
        style
      in
      match ch with
      | 47 when S.sol stream ->
          if rest_is_space line (start + 1) then
            state.tokenizer <- Block_comment;
          S.skip_to_end stream;
          Some "comment"
      | 92 when S.sol stream ->
          let next = unit line (start + 1) in
          if next < 0 || whitespace next then (
            if rest_is_space line (start + 1) then
              state.tokenizer <- Comment_to_eof;
            S.skip_to_end stream;
            Some "comment")
          else advance (start + 1) (Some "builtin")
      | ch when whitespace ch ->
          if unit line (start + 1) = ascii '/' then (
            S.skip_to_end stream;
            Some "comment")
          else advance (start + 1) (Some "null")
      | 34 ->
          S.set_pos stream (start + 1);
          state.tokenizer <- Quoted;
          token stream state
      | 96 ->
          let stop =
            scan line (start + 1) (fun ch ->
                word ch || ch = ascii ':' || ch = ascii '/' || ch = ascii '.')
          in
          advance stop (Some "macroName")
      | n when digit n || (n = ascii '.' && digit (unit line (start + 1))) ->
          numeric_token stream state line start
      | n when letter n || n = ascii '.' ->
          let stop = scan line (start + 1) (fun n -> word n || n = ascii '.') in
          let style =
            if
              stop - start <= 16
              && Mode.test keywords (T.sub line start (stop - start))
            then "keyword"
            else "variable"
          in
          advance stop (Some style)
      | -1 -> Some "error"
      | ch when punctuation ch -> advance (start + 1) None
      | _ -> advance (start + 1) (Some "error"))
  | Block_comment ->
      if S.sol stream && ch = ascii '\\' && rest_is_space line (start + 1) then
        state.tokenizer <- Base;
      S.skip_to_end stream;
      Some "comment"
  | Comment_to_eof ->
      S.skip_to_end stream;
      Some "comment"
  | Quoted ->
      let rec loop index escaped =
        let ch = unit line index in
        if ch < 0 then S.set_pos stream index
        else if ch = ascii '"' && not escaped then (
          state.tokenizer <- Base;
          S.set_pos stream (index + 1))
        else loop (index + 1) ((not escaped) && ch = ascii '\\')
      in
      loop start false;
      Some "string"

let q =
  Mode.Parser.create ~name:"q"
    ~start_state:(fun _ -> { tokenizer = Base; cached_line = None })
    ~copy_state:(fun state ->
      { tokenizer = state.tokenizer; cached_line = None })
      (* Upstream resets curPunc but never assigns a punctuation value, so
       its indentation context is always empty. *)
    ~indent:(fun _ _ ~unit_width:_ -> Some 0)
    ~language_data:(Mode.data ~line:"/" []) token
