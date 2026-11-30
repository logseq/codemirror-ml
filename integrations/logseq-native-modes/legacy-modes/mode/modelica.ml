(* Ported from @codemirror/legacy-modes mode/modelica at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type tokenizer = Base | Block_comment | String
type level_change = Increase | Decrease | Keep
type word = Keyword of level_change | Builtin | Atom | Variable

type state = {
  mutable tokenizer : tokenizer;
  mutable level : int;
  mutable leading : bool;
}

let start_state _ = { tokenizer = Base; level = 0; leading = true }

let copy_state state =
  { tokenizer = state.tokenizer; level = state.level; leading = state.leading }

let keywords =
  String.split_on_char ' '
    "algorithm and annotation assert block break class connect connector \
     constant constrainedby der discrete each else elseif elsewhen \
     encapsulated end enumeration equation expandable extends external false \
     final flow for function if import impure in initial inner input loop \
     model not operator or outer output package parameter partial protected \
     public pure record redeclare replaceable return stream then true type \
     when while within"

let builtins =
  String.split_on_char ' '
    "abs acos actualStream asin atan atan2 cardinality ceil cos cosh delay div \
     edge exp floor getInstanceName homotopy inStream integer log log10 mod \
     pre reinit rem semiLinear sign sin sinh spatialDistribution sqrt tan tanh"

let atoms = [ "Real"; "Boolean"; "Integer"; "String" ]
let completions = keywords @ builtins @ atoms

let words =
  let keyword = function
    | "package" | "model" | "when" | "connector" -> Keyword Increase
    | "end" -> Keyword Decrease
    | _ -> Keyword Keep
  in
  let entries =
    Array.of_list
      (List.map (fun name -> (name, keyword name)) keywords
      @ List.map (fun name -> (name, Builtin)) builtins
      @ List.map (fun name -> (name, Atom)) atoms)
  in
  Array.sort (fun (left, _) (right, _) -> String.compare left right) entries;
  entries

let max_word_length =
  Array.fold_left (fun n (word, _) -> max n (String.length word)) 0 words

let lookup_word stream =
  let text = Stream.string stream in
  let start = Stream.start stream in
  let length = Stream.pos stream - start in
  if length <= 0 || length > max_word_length then Variable
  else
    let compare word =
      let length_word = String.length word in
      let limit = min length length_word in
      let rec loop i =
        if i = limit then Int.compare length length_word
        else
          let order =
            Int.compare (Text.get text (start + i)) (Char.code word.[i])
          in
          if order = 0 then loop (i + 1) else order
      in
      loop 0
    in
    let rec search from until =
      if from >= until then Variable
      else
        let middle = from + ((until - from) / 2) in
        let name, kind = words.(middle) in
        let order = compare name in
        if order = 0 then kind
        else if order < 0 then search from middle
        else search (middle + 1) until
    in
    search 0 (Array.length words)

let code_at text index =
  if index >= 0 && index < Text.length text then Text.get text index else -1

let peek stream = code_at (Stream.string stream) (Stream.pos stream)
let advance stream = Stream.set_pos stream (Stream.pos stream + 1)

let eat stream code =
  if peek stream = code then (
    advance stream;
    true)
  else false

let scan_while stream predicate =
  let text = Stream.string stream in
  let length = Text.length text in
  let rec scan index =
    if index < length && predicate (Text.get text index) then scan (index + 1)
    else index
  in
  Stream.set_pos stream (scan (Stream.pos stream))

let digit code = code >= 0x30 && code <= 0x39

let nondigit code =
  code = 0x5f || (code lor 0x20 >= 0x61 && code lor 0x20 <= 0x7a)

let identifier_char code = digit code || nondigit code
let quoted_identifier_char code = code <> 0x27

let single_operator = function
  | 0x3b | 0x3d | 0x28 | 0x3a | 0x29 | 0x2c | 0x7b | 0x7d | 0x2e | 0x2a | 0x3c
  | 0x3e | 0x2b | 0x2d | 0x2f | 0x5e | 0x5b | 0x5d ->
      true
  | _ -> false

let double_operator first second =
  match first with
  | 0x3a | 0x3e | 0x3d -> second = 0x3d
  | 0x3c -> second = 0x3d || second = 0x3e
  | 0x2e -> (
      match second with 0x2b | 0x2d | 0x2a | 0x2f | 0x5e -> true | _ -> false)
  | _ -> false

let comment = Some "comment"
let string = Some "string"
let variable = Some "variable"
let operator = Some "operator"
let error = Some "error"

let token_block_comment stream state =
  let line = Stream.string stream in
  let length = Text.length line in
  let rec scan index previous_star =
    if index = length then Stream.set_pos stream index
    else
      let code = Text.get line index in
      if code = 0x2f && previous_star then (
        Stream.set_pos stream (index + 1);
        state.tokenizer <- Base)
      else scan (index + 1) (code = 0x2a)
  in
  scan (Stream.pos stream) false;
  comment

let token_string stream state =
  let line = Stream.string stream in
  let length = Text.length line in
  let rec scan index escaped =
    if index = length then Stream.set_pos stream index
    else
      let code = Text.get line index in
      if code = 0x22 && not escaped then (
        Stream.set_pos stream (index + 1);
        state.tokenizer <- Base;
        state.leading <- false)
      else scan (index + 1) ((not escaped) && code = 0x5c)
  in
  scan (Stream.pos stream) false;
  string

let token_identifier stream state =
  scan_while stream identifier_char;
  let word = lookup_word stream in
  (if state.leading then
     match word with
     | Keyword Increase -> state.level <- state.level + 1
     | Keyword Decrease when state.level > 0 -> state.level <- state.level - 1
     | _ -> ());
  state.leading <- false;
  match word with
  | Keyword _ -> Some "keyword"
  | Builtin -> Some "builtin"
  | Atom -> Some "atom"
  | Variable -> variable

let token_quoted_identifier stream state =
  scan_while stream quoted_identifier_char;
  state.leading <- false;
  if eat stream 0x27 then variable else error

let token_unsigned_number stream state =
  scan_while stream digit;
  if eat stream 0x2e then scan_while stream digit;
  if eat stream 0x65 || eat stream 0x45 then (
    if not (eat stream 0x2d) then ignore (eat stream 0x2b);
    scan_while stream digit);
  state.leading <- false;
  Some "number"

let token_base stream state =
  if Stream.sol stream then state.leading <- true;
  if Stream.eat_space stream then None
  else
    let code = peek stream in
    if code < 0 then (
      (* The upstream identifier test coerces an absent code unit to
         "undefined" when called directly at the end of a line. *)
      state.leading <- false;
      variable)
    else (
      advance stream;
      let following = peek stream in
      if code = 0x2f && following = 0x2f then (
        Stream.skip_to_end stream;
        comment)
      else if code = 0x2f && following = 0x2a then (
        advance stream;
        state.tokenizer <- Block_comment;
        token_block_comment stream state)
      else if double_operator code following then (
        advance stream;
        operator)
      else if single_operator code then operator
      else if nondigit code then token_identifier stream state
      else if code = 0x27 && following >= 0 && following <> 0x27 then
        token_quoted_identifier stream state
      else if code = 0x22 then (
        state.tokenizer <- String;
        token_string stream state)
      else if digit code then token_unsigned_number stream state
      else error)

let token stream state =
  match state.tokenizer with
  | Base -> token_base stream state
  | Block_comment -> token_block_comment stream state
  | String -> token_string stream state

let starts_at text length index pattern =
  let width = String.length pattern in
  let rec match_from offset =
    offset = width
    || Text.get text (index + offset) = Char.code pattern.[offset]
       && match_from (offset + 1)
  in
  width <= length - index && match_from 0

let indent_level after level =
  let length = Text.length after in
  let rec scan index pending level =
    if level = 0 || index = length || pending = 0 then level
    else
      let present bit pattern =
        if pending land bit <> 0 && starts_at after length index pattern then
          bit
        else 0
      in
      let found =
        match Text.get after index with
        | 0x61 -> present 1 "algorithm"
        | 0x65 -> present 2 "equation" lor present 4 "end"
        | 0x69 ->
            present 8 "initial algorithm" lor present 16 "initial equation"
        | _ -> 0
      in
      (* A pattern affects the level once. An initial section still counts
         again when the scan reaches its plain section name. *)
      scan (index + 1) (pending lxor found) (level - Bool.to_int (found <> 0))
  in
  scan 0 31 level

let indent state after ~unit_width =
  match state.tokenizer with
  | Block_comment | String -> None
  | Base -> Some (unit_width * indent_level after state.level)

let modelica =
  Mode.Parser.create ~name:"modelica" ~start_state ~copy_state ~indent
    ~language_data:
      (Mode.data ~line:"//" ~block:("/*", "*/") ~autocomplete:completions [])
    token
