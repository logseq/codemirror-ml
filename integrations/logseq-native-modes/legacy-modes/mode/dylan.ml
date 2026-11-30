(* Ported from @codemirror/legacy-modes 6.5.5, mode/dylan.js
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type quote = Single | Double
type tokenizer = Base | Block_comment | Quoted of quote

type symbol_run = {
  line : Text.t;
  start : int;
  stop : int;
  last_angle : int;
  last_star : int;
}

type state = {
  mutable tokenizer : tokenizer;
  mutable symbol_run : symbol_run option;
}

(* Dylan's patterns classify only ASCII. Leave all other code units in the
   stream, including individual halves of a surrogate pair. *)
let at line index =
  if index < 0 || index >= Text.length line then '\000'
  else
    let unit = Text.get line index in
    if unit < 128 then Char.chr unit else '\000'

let is_letter = function 'a' .. 'z' | 'A' .. 'Z' -> true | _ -> false
let is_digit = function '0' .. '9' -> true | _ -> false
let is_binary = function '0' | '1' -> true | _ -> false
let is_octal = function '0' .. '7' -> true | _ -> false

let is_hex = function
  | '0' .. '9' | 'a' .. 'f' | 'A' .. 'F' -> true
  | _ -> false

let is_symbol = function
  | '-' | '_' | '?' | '!' | '*' | '@' | '<' | '>' | '$' | '%' -> true
  | ch -> is_letter ch

let is_word = function '-' | '_' -> true | ch -> is_letter ch || is_digit ch
let is_hash_word = function '-' -> true | ch -> is_letter ch

let is_operator = function
  | '+' | '-' | '*' | '/' | '^' | '=' | '<' | '>' | '&' | '|' -> true
  | _ -> false

let rec scan predicate line pos =
  if predicate (at line pos) then scan predicate line (pos + 1) else pos

let starts_with ?(ignore_case = false) line pos literal =
  let rec matches offset =
    if offset = String.length literal then true
    else
      let ch = at line (pos + offset) in
      let ch = if ignore_case then Char.lowercase_ascii ch else ch in
      ch = literal.[offset] && matches (offset + 1)
  in
  matches 0

let consume stream stop style =
  Stream.set_pos stream stop;
  style

module Words = Hashtbl.Make (struct
  type t = Text.t

  let equal = Text.equal

  let hash word =
    let hash = ref 0 in
    for i = 0 to Text.length word - 1 do
      hash := (!hash * 31) + Text.get word i
    done;
    !hash
end)

let words, longest_word =
  let groups =
    [
      ( "keyword",
        [
          "if";
          "block";
          "begin";
          "case";
          "for";
          "select";
          "when";
          "unless";
          "until";
          "while";
          "iterate";
          "profiling";
          "dynamic-bind";
          "finally";
          "exception";
          "cleanup";
          "else";
          "elseif";
          "afterwards";
          "above";
          "below";
          "by";
          "from";
          "handler";
          "in";
          "instance";
          "let";
          "local";
          "otherwise";
          "slot";
          "subclass";
          "then";
          "to";
          "keyed-by";
          "virtual";
        ] );
      ( "def",
        [
          "interface";
          "module";
          "library";
          "macro";
          "C-struct";
          "C-union";
          "C-function";
          "C-callable-wrapper";
          "class";
          "C-subtype";
          "C-mapped-subtype";
          "method";
          "function";
          "C-variable";
          "C-address";
          "constant";
          "variable";
          "generic";
          "domain";
          "C-pointer-type";
          "table";
        ] );
      ( "builtin",
        [ "signal"; "error"; "cerror"; "break"; "check-type"; "abort" ] );
    ]
  in
  let table = Words.create 64 in
  let longest = ref 0 in
  List.iter
    (fun (style, names) ->
      List.iter
        (fun name ->
          longest := max !longest (String.length name);
          Words.add table (Mode.text name) style)
        names)
    groups;
  (table, !longest)

let scan_symbol_run line start =
  let rec loop pos last_angle last_star =
    match at line pos with
    | '>' -> loop (pos + 1) pos last_star
    | '*' -> loop (pos + 1) last_angle pos
    | ch when is_symbol ch -> loop (pos + 1) last_angle last_star
    | _ -> { line; start; stop = pos; last_angle; last_star }
  in
  loop start (-1) (-1)

let symbol_run state line pos =
  match state.symbol_run with
  | Some run when run.line == line && run.start <= pos && pos < run.stop -> run
  | _ ->
      let run = scan_symbol_run line pos in
      (* A run may produce several tokens. Retain its greedy endpoints so that
         a series of one-unit fallbacks does not repeatedly scan the suffix. *)
      state.symbol_run <- Some run;
      run

let token_string state line stream quote pos =
  let delimiter = match quote with Single -> '\'' | Double -> '"' in
  let length = Text.length line in
  let rec loop pos escaped =
    if pos >= length then (
      if not escaped then state.tokenizer <- Base;
      consume stream pos (Some "string"))
    else
      let ch = at line pos in
      if ch = delimiter && not escaped then (
        state.tokenizer <- Base;
        consume stream (pos + 1) (Some "string"))
      else loop (pos + 1) ((not escaped) && ch = '\\')
  in
  loop pos false

let start_string state line stream quote pos =
  state.tokenizer <- Quoted quote;
  token_string state line stream quote pos

let token_comment state line stream pos =
  let length = Text.length line in
  (* Upstream resets nesting depth and lookbehind for each token callback. *)
  let rec loop pos previous depth =
    if pos >= length then consume stream pos (Some "comment")
    else
      match (at line pos, previous) with
      | '/', '*' when depth = 0 ->
          state.tokenizer <- Base;
          consume stream (pos + 1) (Some "comment")
      | '/', '*' -> loop (pos + 1) '/' (depth - 1)
      | '*', '/' -> loop (pos + 1) '*' (depth + 1)
      | ch, _ -> loop (pos + 1) ch depth
  in
  loop pos '\000' 0

let optional_sign line pos =
  match at line pos with '+' | '-' -> pos + 1 | _ -> pos

let decimal_end line start =
  let digits_start = optional_sign line start in
  let digits_end = scan is_digit line digits_start in
  let mantissa_end =
    if at line digits_end = '.' then scan is_digit line (digits_end + 1)
    else digits_end
  in
  if mantissa_end = digits_start then start
  else
    match at line mantissa_end with
    | 'e' | 'E' | 's' | 'S' | 'd' | 'D' | 'x' | 'X' ->
        let exponent_start = optional_sign line (mantissa_end + 1) in
        let exponent_end = scan is_digit line exponent_start in
        if exponent_end > exponent_start then exponent_end else mantissa_end
    | _ -> mantissa_end

let hash_atoms = [ "f"; "t"; "all-keys"; "include"; "key"; "next"; "rest" ]

let token_hash state line stream pos =
  match at line pos with
  | '"' -> start_string state line stream Double (pos + 1)
  | 'b' -> consume stream (scan is_binary line (pos + 1)) (Some "number")
  | 'x' -> consume stream (scan is_hex line (pos + 1)) (Some "number")
  | 'o' -> consume stream (scan is_octal line (pos + 1)) (Some "number")
  | '#' -> consume stream (pos + 1) (Some "punctuation")
  | '[' | '(' -> consume stream (pos + 1) (Some "bracket")
  | _ -> (
      match
        List.find_opt (starts_with ~ignore_case:true line pos) hash_atoms
      with
      | Some atom -> consume stream (pos + String.length atom) (Some "atom")
      | None -> consume stream (scan is_hash_word line pos) (Some "error"))

let token_word line stream initial pos =
  if is_operator initial then consume stream (pos + 1) (Some "operator")
  else if starts_with line pos "define" then
    consume stream (pos + 6) (Some "def")
  else
    let stop = scan is_word line pos in
    Stream.set_pos stream stop;
    let word = Stream.current stream in
    let style =
      if Text.length word <= longest_word then Words.find_opt words word
      else None
    in
    match style with
    | Some _ -> style
    | None when is_symbol (at word 0) -> Some "variable"
    | None ->
        let stop = if stop < Text.length line then stop + 1 else stop in
        consume stream stop (Some "variableName.standard")

let token_symbol state line stream ch pos =
  if not (is_symbol ch) then token_word line stream ch pos
  else
    let run = symbol_run state line pos in
    if at line run.stop = ':' then consume stream (run.stop + 1) (Some "atom")
    else if ch = '<' && run.last_angle > pos + 1 then
      consume stream (run.last_angle + 1) (Some "tag")
    else if ch = '*' && run.last_star > pos + 1 then
      consume stream (run.last_star + 1) (Some "variableName.standard")
    else if ch = '$' && run.stop > pos + 1 then
      consume stream run.stop (Some "variableName.constant")
    else if
      (run.stop > pos + 5 && starts_with line pos "with-")
      || (run.stop > pos + 8 && starts_with line pos "without-")
    then
      (* Upstream has no style for the with-/without- pattern. *)
      consume stream run.stop None
    else token_word line stream ch pos

let token_base state line stream pos =
  match at line pos with
  | '\'' -> start_string state line stream Single (pos + 1)
  | '"' -> start_string state line stream Double (pos + 1)
  | '/' -> (
      match at line (pos + 1) with
      | '*' ->
          state.tokenizer <- Block_comment;
          token_comment state line stream (pos + 2)
      | '/' ->
          Stream.skip_to_end stream;
          Some "comment"
      | _ -> consume stream (pos + 1) (Some "operator"))
  | ('+' | '-' | '.' | '0' .. '9') as ch ->
      let stop = decimal_end line pos in
      if stop > pos then consume stream stop (Some "number")
      else token_symbol state line stream ch pos
  | '#' -> token_hash state line stream (pos + 1)
  | '~' ->
      let stop =
        if at line (pos + 1) <> '=' then pos + 1
        else if at line (pos + 2) <> '=' then pos + 2
        else pos + 3
      in
      consume stream stop (Some "operator")
  | ':' -> (
      match at line (pos + 1) with
      | '=' -> consume stream (pos + 2) (Some "operator")
      | ':' -> consume stream (pos + 2) (Some "punctuation")
      | ch -> token_symbol state line stream ch (pos + 1))
  | '[' | ']' | '(' | ')' | '{' | '}' ->
      consume stream (pos + 1) (Some "bracket")
  | ',' -> consume stream (pos + 1) (Some "punctuation")
  | 'e' when starts_with line pos "end" ->
      consume stream (pos + 3) (Some "keyword")
  | ch -> token_symbol state line stream ch pos

let token stream state =
  let style =
    if Stream.eat_space stream then None
    else
      let line = Stream.string stream in
      let pos = Stream.pos stream in
      match state.tokenizer with
      | Base -> token_base state line stream pos
      | Block_comment -> token_comment state line stream pos
      | Quoted quote -> token_string state line stream quote pos
  in
  (match state.symbol_run with
  | Some run
    when run.line != Stream.string stream || Stream.pos stream >= run.stop ->
      state.symbol_run <- None
  | _ -> ());
  style

let dylan =
  Mode.Parser.create ~name:"dylan"
    ~start_state:(fun _ -> { tokenizer = Base; symbol_run = None })
    ~copy_state:(fun state ->
      { tokenizer = state.tokenizer; symbol_run = None })
    ~language_data:(Mode.data ~block:("/*", "*/") [])
    token
