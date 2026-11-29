(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type quote = Single | Double

type lexer =
  | Base
  | Quoted of quote
  | Comment
  | Class_name
  | Method_name
  | Function_open
  | Function_name

type state = { mutable lexer : lexer; mutable indentation : int }
type keyword = Atom | Other | Middle | End | Open | Function | Class | Method

module Words = Hashtbl.Make (struct
  type t = Text.t

  let equal = Text.equal

  let hash word =
    let length = Text.length word in
    let hash = ref length in
    for i = 0 to min 11 (length - 1) do
      hash := !hash * 33 lxor Text.get word i
    done;
    !hash
end)

let table groups =
  let words = Words.create 64 in
  List.iter
    (fun (kind, list) ->
      List.iter (fun word -> Words.add words (Mode.text word) kind) list)
    groups;
  words

let middle =
  [
    "in";
    "then";
    "else";
    "of";
    "elseof";
    "elsecase";
    "elseif";
    "catch";
    "finally";
    "with";
    "require";
    "prepare";
    "import";
    "export";
    "define";
    "do";
  ]

let words =
  table
    [
      (Atom, [ "true"; "false"; "nil"; "unit" ]);
      ( Other,
        [
          "andthen";
          "at";
          "attr";
          "declare";
          "feat";
          "from";
          "lex";
          "mod";
          "div";
          "mode";
          "orelse";
          "parser";
          "prod";
          "prop";
          "scanner";
          "self";
          "syn";
          "token";
        ] );
      ( Open,
        [
          "local";
          "case";
          "if";
          "cond";
          "or";
          "dis";
          "choice";
          "not";
          "thread";
          "try";
          "raise";
          "lock";
          "for";
          "suchthat";
          "functor";
        ] );
      (Function, [ "proc"; "fun" ]);
      (Class, [ "class" ]);
      (Method, [ "meth" ]);
      (Middle, middle);
      (End, [ "end" ]);
    ]

let at line pos = if pos < Text.length line then Text.get line pos else -1
let upper ch = ch >= 0x41 && ch <= 0x5a
let lower ch = ch >= 0x61 && ch <= 0x7a
let digit ch = ch >= 0x30 && ch <= 0x39
let hex ch = digit ch || (ch >= 0x41 && ch <= 0x46) || (ch >= 0x61 && ch <= 0x66)
let word ch = upper ch || lower ch || digit ch || ch = 0x5f

let rec scan line pos accepts =
  if accepts (at line pos) then scan line (pos + 1) accepts else pos

let operator = function
  | 0x5e | 0x40 | 0x21 | 0x7c | 0x3c | 0x3e | 0x23 | 0x7e | 0x2e | 0x2a | 0x2d
  | 0x2b | 0x5c | 0x2f | 0x2c | 0x3d ->
      true
  | _ -> false

let multi_operator first second third =
  match (first, second, third) with
  | 0x3a, 0x3a, 0x3a | 0x2e, 0x2e, 0x2e | 0x3d, 0x3c, 0x3a | 0x3e, 0x3d, 0x3a ->
      3
  | _ -> (
      match (first, second) with
      | 0x3c, 0x2d
      | 0x3a, 0x3d
      | 0x3d, 0x3c
      | 0x3e, 0x3d
      | 0x3c, 0x3d
      | 0x3c, 0x3a
      | 0x3e, 0x3a
      | 0x3d, 0x3a
      | 0x5c, 0x3d
      | 0x21, 0x21
      | 0x3d, 0x3d
      | 0x3a, 0x3a ->
          2
      | _ -> 0)

let quoted state line pos quote =
  let terminator = match quote with Single -> 0x27 | Double -> 0x22 in
  let rec loop pos escaped =
    match at line pos with
    | -1 ->
        state.lexer <- (if escaped then Quoted quote else Base);
        pos
    | ch when ch = terminator && not escaped ->
        state.lexer <- Base;
        pos + 1
    | ch -> loop (pos + 1) ((not escaped) && ch = 0x5c)
  in
  (loop pos false, Some "string")

let comment state line pos =
  let rec loop pos previous =
    match at line pos with
    | -1 -> pos
    | 0x2f when previous = 0x2a ->
        state.lexer <- Base;
        pos + 1
    | ch -> loop (pos + 1) ch
  in
  (loop pos (-1), Some "comment")

let numeric_end line start first =
  let at = at line in
  if
    first = 0x30 && (at start = 0x78 || at start = 0x58) && hex (at (start + 1))
  then scan line (start + 1) hex
  else
    let stop = scan line start digit in
    let stop =
      if at stop = 0x2e && digit (at (stop + 1)) then scan line (stop + 1) digit
      else stop
    in
    if at stop = 0x65 || at stop = 0x45 then
      let next = stop + 1 in
      let next = if at next = 0x7e || at next = 0x2b then next + 1 else next in
      if digit (at next) then scan line next digit else stop
    else stop

let base state line pos =
  let first = at line pos and start = pos + 1 in
  let next = at line start in
  let operators = multi_operator first next (at line (start + 1)) in
  match first with
  | -1 -> (pos, Some "variable")
  | 0x7b | 0x7d -> (start, Some "bracket")
  | 0x5b when next = 0x5d -> (start + 1, Some "keyword")
  | _ when operators > 0 -> (pos + operators, Some "operator")
  | 0x22 -> quoted state line start Double
  | 0x27 -> quoted state line start Single
  | 0x7e ->
      if digit next then (numeric_end line (start + 1) next, Some "number")
      else (start, None)
  | ch when digit ch -> (numeric_end line start ch, Some "number")
  | 0x25 -> (Text.length line, Some "comment")
  | 0x2f when next = 0x2a ->
      state.lexer <- Comment;
      comment state line (start + 1)
  | ch when operator ch -> (start, Some "operator")
  | ch -> (
      let stop = scan line start word in
      let keyword =
        if lower ch then Words.find_opt words (Text.sub line pos (stop - pos))
        else None
      in
      match keyword with
      | None -> (stop, Some "variable")
      | Some Atom -> (stop, Some "atom")
      | Some End ->
          state.indentation <- state.indentation - 1;
          (stop, Some "keyword")
      | Some (Other | Middle) -> (stop, Some "keyword")
      | Some ((Open | Function | Class | Method) as kind) ->
          state.indentation <- state.indentation + 1;
          state.lexer <-
            (match kind with
            | Function -> Function_open
            | Class -> Class_name
            | Method -> Method_name
            | _ -> Base);
          (stop, Some "keyword"))

let identifier line pos lexer =
  match at line pos with
  | 0x24 when lexer = Function_name -> pos + 1
  | 0x60 ->
      let rec loop index last =
        match at line index with
        | -1 | 0xa | 0xd | 0x2028 | 0x2029 -> last
        | 0x60 when index > pos + 1 -> loop (index + 1) (index + 1)
        | _ -> loop (index + 1) last
      in
      loop (pos + 1) pos
  | ch when upper ch || (lexer = Method_name && lower ch) ->
      scan line (pos + 1) word
  | _ -> pos

let token stream state =
  let line = Stream.string stream and pos = Stream.pos stream in
  let stop, style =
    match state.lexer with
    | Comment -> comment state line pos
    | Quoted quote -> quoted state line pos quote
    | _ when Stream.eat_space stream -> (Stream.pos stream, None)
    | Base -> base state line pos
    | Function_open ->
        if at line pos = 0x7b then (
          state.lexer <- Function_name;
          (pos + 1, Some "bracket"))
        else (
          state.lexer <- Base;
          (pos, None))
    | (Class_name | Method_name | Function_name) as lexer ->
        state.lexer <- Base;
        ( identifier line pos lexer,
          Some (if lexer = Class_name then "type" else "def") )
  in
  Stream.set_pos stream stop;
  style

let indent state line ~unit_width =
  let start = scan line 0 Stream.is_whitespace_code_unit in
  let stop = scan line start word in
  let after_keyword =
    match Words.find_opt words (Text.sub line start (stop - start)) with
    | Some (End | Middle) -> true
    | _ -> false
  in
  let rec has_empty_list pos =
    match at line pos with
    | -1 -> false
    | 0x5b when at line (pos + 1) = 0x5d -> true
    | _ -> has_empty_list (pos + 1)
  in
  if after_keyword || has_empty_list start then
    Some (unit_width * (state.indentation - 1))
  else Some (unit_width * max 0 state.indentation)

let indent_on_inut = Codemirror_ml_state.Typed_key.create ()

let electric =
  Mode.regexp ("[\\[\\]]|(" ^ String.concat "|" (middle @ [ "end" ]) ^ ")$")

let oz =
  Mode.Parser.create ~name:"oz"
    ~start_state:(fun _ -> { lexer = Base; indentation = 0 })
    ~copy_state:(fun state -> { state with indentation = state.indentation })
    ~indent
    ~language_data:
      (Mode.data ~line:"%" ~block:("/*", "*/")
         [
           Codemirror_ml_state.Editor_state.Language_data.Value
             (indent_on_inut, Mode.test electric);
         ])
    token
