(* Ported from @codemirror/legacy-modes 6.5.5 at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module S = Mode.Stream
module T = Mode.Text

type tokenizer = Base | Comment
type alignment = Pending | Unaligned | Aligned

type context =
  | Top of int
  | Block of {
      indented : int;
      column : int;
      mutable alignment : alignment;
      parent : context;
    }

type state = {
  mutable tokenizer : tokenizer;
  mutable indented : int;
  mutable context : context;
}

let ascii = Char.code
let unit line index = if index < T.length line then T.get line index else -1
let digit ch = ch >= ascii '0' && ch <= ascii '9'

let hex ch =
  digit ch
  || (ch >= ascii 'a' && ch <= ascii 'f')
  || (ch >= ascii 'A' && ch <= ascii 'F')

let word ch =
  digit ch
  || ch = ascii '_'
  || ch = ascii '$'
  || ch >= 0xa1
  || (ch >= ascii 'A' && ch <= ascii 'Z')
  || (ch >= ascii 'a' && ch <= ascii 'z')

let operator = function
  | 43 | 45 | 42 | 38 | 94 | 37 | 58 | 61 | 60 | 62 | 33 | 124 | 47 -> true
  | _ -> false

let rec scan line index predicate =
  if index < T.length line && predicate (T.get line index) then
    scan line (index + 1) predicate
  else index

let members words =
  Mode.regexp
    ("^(?:" ^ String.concat "|" (String.split_on_char ' ' words) ^ ")$")

let keywords = members "term method accu rule then is and or if default"

let opens =
  members "var_input var_output fuzzify defuzzify function_block ruleblock"

let closes =
  members "end_ruleblock end_defuzzify end_function_block end_fuzzify end_var"

let atoms = members "true false nan real min max cog cogs"

let align alignment = function
  | Block block when block.alignment = Pending -> block.alignment <- alignment
  | _ -> ()

let exponent_end line index =
  match unit line index with
  | 69 | 101 ->
      let from =
        match unit line (index + 1) with 43 | 45 -> index + 2 | _ -> index + 1
      in
      let stop = scan line from digit in
      if stop = from then index else stop
  | _ -> index

let number_end line index first =
  let from = index + 1 in
  if first = ascii '.' then
    let stop = scan line from digit in
    if stop = from then from else exponent_end line stop
  else if first = ascii '0' then
    match unit line from with
    | 120 | 88 ->
        let stop = scan line (from + 1) hex in
        if stop = from + 1 then from else stop
    | 48 ->
        let stop =
          scan line (from + 1) (fun n -> n >= ascii '0' && n <= ascii '7')
        in
        if stop = from + 1 then from else stop
    | _ -> from
  else
    let whole = scan line from digit in
    let stop =
      if unit line whole = ascii '.' then scan line (whole + 1) digit else whole
    in
    exponent_end line stop

let token_comment stream state line start =
  let rec loop index star =
    match unit line index with
    | -1 -> index
    | (41 | 47) when star ->
        state.tokenizer <- Base;
        index + 1
    | ch -> loop (index + 1) (ch = ascii '*')
  in
  S.set_pos stream (loop start false);
  Some "comment"

let open_block stream state =
  state.context <-
    Block
      {
        indented = state.indented;
        column = S.column stream;
        alignment = Pending;
        parent = state.context;
      }

let close_block state =
  match state.context with
  | Top _ -> ()
  | Block block ->
      state.indented <- block.indented;
      state.context <- block.parent

let token stream state =
  if S.sol stream then (
    align Unaligned state.context;
    state.indented <- S.indentation stream);
  if S.eat_space stream then None
  else
    let line = S.string stream and index = S.pos stream in
    match state.tokenizer with
    | Comment -> token_comment stream state line index
    | Base ->
        let first = unit line index and next = unit line (index + 1) in
        let comment_prefix = first = ascii '/' || first = ascii '(' in
        if comment_prefix && next = ascii '*' then (
          state.tokenizer <- Comment;
          token_comment stream state line (index + 2))
        else if comment_prefix && next = ascii '/' then (
          S.skip_to_end stream;
          Some "comment")
        else (
          align Aligned state.context;
          if digit first || first = ascii '.' then (
            S.set_pos stream (number_end line index first);
            Some "number")
          else if operator first then (
            S.set_pos stream (scan line (index + 1) operator);
            Some "operator")
          else (
            S.set_pos stream
              (if first < 0 then index else scan line (index + 1) word);
            let current = S.current stream in
            if T.length current > 18 then Some "variable"
            else
              let current = Codemirror_unicode.Case.to_lowercase current in
              if Mode.test opens current then (
                open_block stream state;
                Some "keyword")
              else if Mode.test closes current then (
                close_block state;
                Some "keyword")
              else if Mode.test keywords current then Some "keyword"
              else if Mode.test atoms current then Some "atom"
              else Some "variable"))

let indent state after ~unit_width =
  match state.tokenizer with
  | Comment -> Some 0
  | Base ->
      let closing = T.length after <= 18 && Mode.test closes after in
      let continued = if closing then 0 else unit_width in
      Some
        (match state.context with
        | Top indented -> indented + continued
        | Block { column; alignment = Aligned; _ } ->
            column + if closing then 0 else 1
        | Block { indented; _ } -> indented + continued)

let fcl =
  Mode.Parser.create ~name:"fcl"
    ~start_state:(fun indent_unit ->
      { tokenizer = Base; indented = 0; context = Top (-indent_unit) })
      (* CodeMirror's default state copy shares the context objects. *)
    ~copy_state:(fun state ->
      {
        tokenizer = state.tokenizer;
        indented = state.indented;
        context = state.context;
      })
    ~indent
    ~language_data:(Mode.data ~line:"//" ~block:("(*", "*)") [])
    token
