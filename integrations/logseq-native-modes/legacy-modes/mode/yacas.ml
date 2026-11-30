(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type tokenizer = Base | String | Comment
type scope = Square | Brace | Paren | Bodied
type scopes = Empty | Scope of { head : scope; tail : scopes; depth : int }
type state = { mutable tokenizer : tokenizer; mutable scopes : scopes }

let depth = function Empty -> 0 | Scope { depth; _ } -> depth

let push state head =
  let tail = state.scopes in
  state.scopes <- Scope { head; tail; depth = depth tail + 1 }

let pop state scope =
  match state.scopes with
  | Scope { head; tail; _ } when head = scope -> state.scopes <- tail
  | _ -> ()

let rec without_bodied = function
  | Scope { head = Bodied; tail; _ } -> without_bodied tail
  | scopes -> scopes

let update_scopes state = function
  | 0x5b ->
      pop state Bodied;
      push state Square
  | 0x7b -> push state Brace
  | 0x28 -> push state Paren
  | 0x5d -> pop state Square
  | 0x7d -> pop state Brace
  | 0x29 -> pop state Paren
  | 0x3b -> state.scopes <- without_bodied state.scopes
  | _ -> ()

let bodied_ops =
  let names =
    "Assert BackQuote D Defun Deriv For ForEach FromFile FromString Function \
     Integrate InverseTaylor Limit LocalSymbols Macro MacroRule \
     MacroRulePattern NIntegrate Rule RulePattern Subst TD TExplicitSum TSum \
     Taylor Taylor1 Taylor2 Taylor3 ToFile ToStdout ToString TraceRule Until \
     While" |> String.split_on_char ' '
  in
  let table = Hashtbl.create (List.length names) in
  List.iter (fun name -> Hashtbl.add table name ()) names;
  let max_length =
    List.fold_left
      (fun max_length name -> max max_length (String.length name))
      0 names
  in
  (table, max_length)

let at line pos =
  if pos >= 0 && pos < Text.length line then Text.get line pos else -1

let rec skip line pos test =
  if test (at line pos) then skip line (pos + 1) test else pos

let digit n = n >= 0x30 && n <= 0x39

let identifier_start n =
  (n >= 0x41 && n <= 0x5a) || (n >= 0x61 && n <= 0x7a) || n = 0x24 || n = 0x27

let identifier_continue n = identifier_start n || digit n

let bracket = function
  | 0x5b | 0x5d | 0x7b | 0x7d | 0x28 | 0x29 -> true
  | _ -> false

let operator = function
  | 0x5c | 0x2b | 0x2d | 0x2a | 0x2f | 0x2c | 0x3b | 0x2e | 0x3a | 0x40 | 0x7e
  | 0x3d | 0x3e | 0x3c | 0x26 | 0x7c | 0x5f | 0x60 | 0x27 | 0x5e | 0x3f | 0x21
  | 0x25 | 0x23 ->
      true
  | _ -> false

let token_string stream state line start =
  let rec scan pos escaped =
    match at line pos with
    | -1 -> pos
    | 0x22 when not escaped ->
        state.tokenizer <- Base;
        pos + 1
    | ch -> scan (pos + 1) ((not escaped) && ch = 0x5c)
  in
  Stream.set_pos stream (scan start false);
  Some "string"

let token_comment stream state line start =
  let rec scan pos star =
    match at line pos with
    | -1 -> pos
    | 0x2f when star ->
        state.tokenizer <- Base;
        pos + 1
    | ch -> scan (pos + 1) (ch = 0x2a)
  in
  Stream.set_pos stream (scan start false);
  Some "comment"

let exponent_end line pos =
  match at line pos with
  | 0x45 | 0x65 ->
      let first =
        match at line (pos + 1) with 0x2b | 0x2d -> pos + 2 | _ -> pos + 1
      in
      let last = skip line first digit in
      if last > first then last else pos
  | _ -> pos

let number line start =
  let integers = skip line start digit in
  let qualifier =
    if integers > start then skip line integers (( = ) 0x20) else start
  in
  if qualifier > start && at line qualifier = 0x23 then
    (qualifier + 1, "qualifier")
  else
    let last =
      if
        at line integers = 0x2e
        && (integers > start || digit (at line (integers + 1)))
      then skip line (integers + 1) digit
      else integers
    in
    if last > start then (exponent_end line last, "number")
    else (start + 1, "operator")

let is_bodied line start stop =
  let table, max_length = bodied_ops in
  let length = stop - start in
  (* Identifier code units are all ASCII. Only bounded names can match. *)
  length <= max_length
  && Hashtbl.mem table
       (String.init length (fun i -> Char.chr (Text.get line (start + i))))

let identifier line state start =
  let last =
    if identifier_start (at line start) then
      skip line (start + 1) identifier_continue
    else start
  in
  if at line last = 0x5f && identifier_start (at line (last + 1)) then
    (skip line (last + 2) identifier_continue, "variableName.special")
  else if last = start then (start + 1, "operator")
  else
    let open_paren = skip line last Stream.is_whitespace_code_unit in
    if at line open_paren = 0x28 then (
      if is_bodied line start last then push state Bodied;
      (open_paren, "variableName.function"))
    else (last, "variable")

let token_base stream state line pos =
  let first = at line pos in
  match first with
  | 0x22 ->
      state.tokenizer <- String;
      token_string stream state line (pos + 1)
  | 0x2f when at line (pos + 1) = 0x2a ->
      state.tokenizer <- Comment;
      token_comment stream state line (pos + 2)
  | 0x2f when at line (pos + 1) = 0x2f ->
      Stream.skip_to_end stream;
      Some "comment"
  | _ ->
      let cursor, start, ch =
        if first >= 0 then (pos, pos, first)
        else
          (* Upstream backs up after its initial read, even at end of line. *)
          let length = Text.length line in
          let cursor = if pos >= length then pos - 1 else pos in
          let start =
            if cursor < 0 then max 0 (length + cursor) else min cursor length
          in
          (cursor, start, at line start)
      in
      update_scopes state first;
      let stop, style =
        if digit ch || ch = 0x2e then number line start
        else if bracket ch then (start + 1, "bracket")
        else if identifier_start ch || ch = 0x5f then
          identifier line state start
        else if operator ch then (start + 1, "operator")
        (* An unrecognized character does not advance the upstream stream. *)
          else (start, "error")
      in
      Stream.set_pos stream (cursor + (stop - start));
      Some style

let token stream state =
  if Stream.eat_space stream then None
  else
    let line = Stream.string stream and start = Stream.pos stream in
    match state.tokenizer with
    | Base -> token_base stream state line start
    | String -> token_string stream state line start
    | Comment -> token_comment stream state line start

let dedents = List.map Mode.text [ "]"; "];"; "}"; "};"; ");" ]

let indent state after ~unit_width =
  match state.tokenizer with
  | String | Comment -> None
  | Base ->
      let delta = if List.exists (Text.equal after) dedents then -1 else 0 in
      Some ((depth state.scopes + delta) * unit_width)

let electric_input line =
  let rec scan pos =
    pos < Text.length line
    &&
    let ch = Text.get line pos in
    bracket ch || ch = 0x3b || scan (pos + 1)
  in
  scan 0

let yacas =
  Mode.Parser.create ~name:"yacas" ~indent
    ~language_data:
      (Mode.data ~line:"//" ~block:("/*", "*/")
         ~electric_input:(Mode.Pattern electric_input) [])
    ~start_state:(fun _ -> { tokenizer = Base; scopes = Empty })
    ~copy_state:(fun { tokenizer; scopes } -> { tokenizer; scopes })
    token
