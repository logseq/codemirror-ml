(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type context = Base | Comment | String | Symbol | Temporaries

type state = {
  mutable context : context;
  mutable expect_variable : bool;
  mutable depth : int;
  mutable user_column : int;
  mutable user_unit : int;
  mutable user_depth : int;
}

let start_state _ =
  {
    context = Base;
    expect_variable = true;
    depth = 0;
    user_column = 0;
    user_unit = 0;
    user_depth = 0;
  }

let copy_state
    { context; expect_variable; depth; user_column; user_unit; user_depth } =
  { context; expect_variable; depth; user_column; user_unit; user_depth }

let user_indent state column unit =
  state.user_column <- column;
  state.user_unit <- unit;
  state.user_depth <- state.depth

let digit unit = unit >= 48 && unit <= 57

let word unit =
  digit unit || unit = 95
  || (unit >= 65 && unit <= 90)
  || (unit >= 97 && unit <= 122)

let operator = function
  | 33 | 37 | 38 | 42 | 43 | 44 | 45 | 46 | 47 | 58 | 59 | 60 | 61 | 62 | 63
  | 64 | 92 | 94 | 124 | 126 ->
      true
  | _ -> false

let is_symbol_unit unit =
  match unit with
  | 46 | 123 | 125 | 91 | 93 | 40 | 41 -> false
  | _ -> not (Stream.is_whitespace_code_unit unit)

let at line index = if index < Text.length line then Text.get line index else -1

let advance stream =
  if not (Stream.eol stream) then Stream.set_pos stream (Stream.pos stream + 1)

let skip_while stream keep =
  let line = Stream.string stream in
  let rec seek index =
    let unit = at line index in
    if unit >= 0 && keep unit then seek (index + 1) else index
  in
  Stream.set_pos stream (seek (Stream.pos stream))

let keyword stream =
  (* The upstream expression is unanchored and also recognizes substrings. *)
  let line = Stream.string stream in
  let stop = Stream.pos stream in
  let prefix index value =
    let length = String.length value in
    let rec equal offset =
      offset = length
      || Text.get line (index + offset) = Char.code value.[offset]
         && equal (offset + 1)
    in
    index + length <= stop && equal 0
  in
  let rec scan index =
    index < stop
    && ((match Text.get line index with
          | 102 -> prefix index "false"
          | 110 -> prefix index "nil"
          | 115 -> prefix index "self" || prefix index "super"
          | 116 -> prefix index "true" || prefix index "thisContext"
          | _ -> false)
       || scan (index + 1))
  in
  scan (Stream.start stream)

let token_context stream state =
  let line = Stream.string stream in
  let close delimiter context =
    skip_while stream (fun unit -> unit <> delimiter);
    if at line (Stream.pos stream) = delimiter then (
      advance stream;
      state.context <- Base)
    else state.context <- context
  in
  match state.context with
  | Comment ->
      close 34 Comment;
      state.expect_variable <- true;
      Some "comment"
  | String ->
      close 39 String;
      state.expect_variable <- false;
      Some "string"
  | Symbol ->
      close 39 Symbol;
      state.expect_variable <- false;
      Some "string.special"
  | Temporaries ->
      let unit = at line (Stream.pos stream) in
      advance stream;
      if unit = 124 then (
        state.context <- Base;
        state.expect_variable <- true;
        None)
      else (
        skip_while stream (fun unit -> unit <> 124);
        state.expect_variable <- false;
        Some "variable")
  | Base -> assert false

let token_base stream state =
  let line = Stream.string stream in
  let unit = at line (Stream.pos stream) in
  let was_expecting = state.expect_variable in
  let style eos style =
    state.expect_variable <- eos;
    style
  in
  let enter context =
    state.context <- context;
    token_context stream state
  in
  advance stream;
  match unit with
  | 34 -> enter Comment
  | 39 -> enter String
  | 35 ->
      if at line (Stream.pos stream) = 39 then (
        advance stream;
        enter Symbol)
      else
        let start = Stream.pos stream in
        skip_while stream is_symbol_unit;
        style false
          (if start = Stream.pos stream then Some "meta"
           else Some "string.special")
  | 36 ->
      let next = at line (Stream.pos stream) in
      advance stream;
      if next = 60 then (
        skip_while stream (fun unit ->
            unit <> 62 && not (Stream.is_whitespace_code_unit unit));
        advance stream);
      style false (Some "string.special")
  | 124 when was_expecting ->
      state.context <- Temporaries;
      style false None
  | 91 ->
      state.depth <- state.depth + 1;
      style true (Some "bracket")
  | 93 ->
      state.depth <- max 0 (state.depth - 1);
      style false (Some "bracket")
  | 123 | 40 -> style true (Some "bracket")
  | 125 | 41 -> style false (Some "bracket")
  | unit when operator unit ->
      skip_while stream operator;
      style (unit <> 59) (Some "operator")
  | unit when digit unit ->
      skip_while stream word;
      style false (Some "number")
  | unit when unit = -1 || word unit ->
      skip_while stream word;
      style false
        (if not was_expecting then None
         else if keyword stream then Some "keyword"
         else Some "variable")
  | _ -> None

let token stream state =
  user_indent state (Stream.indentation stream) (Stream.indent_unit stream);
  if Stream.eat_space stream then None
  else
    match state.context with
    | Base -> token_base stream state
    | Comment | String | Symbol | Temporaries -> token_context stream state

let indent state text ~unit_width =
  if state.context = Base && at text 0 = 93 then
    Some ((state.depth - 1) * unit_width)
  else if state.user_column <= 0 then Some (state.depth * unit_width)
  else if state.user_unit = 0 then None
  else
    let levels = state.depth - state.user_depth in
    if unit_width = state.user_unit then
      Some ((levels * unit_width) + state.user_column)
    else
      (* The stream parser exposes integer columns. Only a changed unit can
         rescale the stored user indentation to a fractional column. *)
      let open Int64 in
      let user_unit = of_int state.user_unit in
      let column =
        add (mul (of_int levels) user_unit) (of_int state.user_column)
      in
      Some (to_int (div (mul column (of_int unit_width)) user_unit))

let indent_on_input text =
  let rec scan index =
    let unit = at text index in
    if unit = 93 then index + 1 = Text.length text
    else Stream.is_whitespace_code_unit unit && scan (index + 1)
  in
  scan 0

let indent_number state text ~unit_width =
  let delta =
    if state.context = Base && at text 0 = 93 then -1.
    else if state.user_column <= 0 then 0.
    else float_of_int state.user_column /. float_of_int state.user_unit
         -. float_of_int state.user_depth
  in
  Some ((float_of_int state.depth +. delta) *. float_of_int unit_width)

let smalltalk =
  Mode.Parser.create ~name:"smalltalk" ~start_state ~copy_state ~indent ~indent_number
    ~blank_line:(fun state unit -> user_indent state 0 unit)
    ~language_data:(Mode.data ~indent_on_input [])
    token
