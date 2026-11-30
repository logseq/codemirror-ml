(* Ported from @codemirror/legacy-modes at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7, mode/ttcn.js.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type quote = Single | Double
type continuation = Base | Quoted of quote | Block_comment

(* Upstream's statement and bracket contexts only update one another. The mode
   has no indentation callback, so only the lexical continuation is observable. *)
type state = { mutable continuation : continuation }

let words = String.split_on_char ' '

let keywords =
  words
    "activate address alive all alt altstep and and4b any break case component \
     const continue control deactivate display do else encode enumerated \
     except exception execute extends extension external for from function \
     goto group if import in infinity inout interleave label language length \
     log match message mixed mod modifies module modulepar mtc noblock not \
     not4b nowait of on optional or or4b out override param pattern port \
     procedure record recursive rem repeat return runs select self sender set \
     signature system template testcase to type union value valueof var \
     variant while with xor xor4b"

let builtins =
  words
    "bit2hex bit2int bit2oct bit2str char2int char2oct encvalue decomp \
     decvalue float2int float2str hex2bit hex2int hex2oct hex2str int2bit \
     int2char int2float int2hex int2oct int2str int2unichar isbound ischosen \
     ispresent isvalue lengthof log2str oct2bit oct2char oct2hex oct2int \
     oct2str regexp replace rnd sizeof str2bit str2float str2hex str2int \
     str2oct substr unichar2int unichar2char enum2int"

let timer_operations = words "read running start stop timeout"

let port_operations =
  words
    "call catch check clear getcall getreply halt raise receive reply send \
     trigger"

let autocomplete = keywords @ builtins @ timer_operations @ port_operations

let word_groups =
  [
    (Some "keyword", keywords);
    (Some "builtin", builtins);
    (Some "def", timer_operations);
    (Some "def", port_operations);
    ( Some "def",
      words
        "create connect disconnect done kill killed map unmap getverdict \
         setverdict action apply derefers refers" );
    ( Some "string",
      words "error fail inconc none pass true false null NULL omit" );
    ( Some "typeName.standard",
      words
        "anytype bitstring boolean char charstring default float hexstring \
         integer objid octetstring universal verdicttype timer" );
    (Some "modifier", words "private public friend");
    (Some "atom", words "complement ifpresent subset superset permutation");
  ]

let first_letter = Char.code 'A'
let letter_count = Char.code 'z' - first_letter + 1

(* Index the fixed ASCII words by length and initial code unit. Classification
   compares against the UTF-16 line in place, without allocating a token slice. *)
let word_table =
  let max_length =
    List.fold_left
      (fun longest (_, group) ->
        List.fold_left
          (fun longest word -> max longest (String.length word))
          longest group)
      0 word_groups
  in
  let table =
    Array.init (max_length + 1) (fun _ -> Array.make letter_count [])
  in
  List.iter
    (fun (style, group) ->
      List.iter
        (fun word ->
          let bucket = table.(String.length word) in
          let letter = Char.code word.[0] - first_letter in
          bucket.(letter) <- (word, style) :: bucket.(letter))
        group)
    (List.rev word_groups);
  table

let rec literal_matches line from word index =
  index = String.length word
  || Text.get line (from + index) = Char.code word.[index]
     && literal_matches line from word (index + 1)

let variable = Some "variable"

let rec find_word line from = function
  | [] -> variable
  | (word, style) :: rest ->
      if literal_matches line from word 1 then style
      else find_word line from rest

let classify_word line from to_ =
  let length = to_ - from in
  if from < 0 || length <= 0 || length >= Array.length word_table then variable
  else
    let letter = Text.get line from - first_letter in
    if letter < 0 || letter >= letter_count then variable
    else find_word line from word_table.(length).(letter)

let code_unit_at line index =
  if index >= 0 && index < Text.length line then Text.get line index else -1

let is_digit unit = unit >= 0x30 && unit <= 0x39

let is_word unit =
  is_digit unit || unit = 0x5f
  || (unit >= 0x41 && unit <= 0x5a)
  || (unit >= 0x61 && unit <= 0x7a)

let is_number_tail unit = is_word unit || unit = 0x2e
let is_identifier_tail unit = is_word unit || unit = 0x24 || unit >= 0xa1

let is_punctuation = function
  | 0x28 | 0x29 | 0x2c | 0x2e | 0x3a | 0x3b | 0x3f | 0x5b | 0x5c | 0x5d | 0x7b
  | 0x7d ->
      true
  | _ -> false

let is_operator = function
  | 0x21 | 0x26 | 0x2a | 0x2b | 0x2d | 0x2f | 0x3c | 0x3d | 0x3e | 0x40 -> true
  | _ -> false

let is_string_suffix = function
  | 0x42 | 0x48 | 0x4f | 0x62 | 0x68 | 0x6f -> true
  | _ -> false

let rec scan_while line length accepts index =
  if index < length && accepts (Text.get line index) then
    scan_while line length accepts (index + 1)
  else index

let rec scan_string state quote line length index escaped =
  if index = length then index
  else
    let unit = Text.get line index in
    if unit = quote && not escaped then (
      state.continuation <- Base;
      let after = index + 1 in
      if is_string_suffix (code_unit_at line after) then after + 1 else after)
    else
      scan_string state quote line length (index + 1)
        ((not escaped) && unit = 0x5c)

let token_string stream state quote =
  let line = Stream.string stream in
  let quote = match quote with Single -> 0x27 | Double -> 0x22 in
  let stop =
    scan_string state quote line (Text.length line) (Stream.pos stream) false
  in
  Stream.set_pos stream stop;
  Some "string"

let rec scan_comment state line length index after_star =
  if index = length then index
  else
    let unit = Text.get line index in
    if after_star && unit = 0x2f then (
      state.continuation <- Base;
      index + 1)
    else scan_comment state line length (index + 1) (unit = 0x2a)

let token_comment stream state =
  let line = Stream.string stream in
  let stop =
    scan_comment state line (Text.length line) (Stream.pos stream) false
  in
  Stream.set_pos stream stop;
  Some "comment"

let consume_literal stream line from word =
  let stop = from + String.length word in
  if stop <= Text.length line && literal_matches line from word 0 then (
    Stream.set_pos stream stop;
    true)
  else false

let token_base stream state =
  let line = Stream.string stream in
  let length = Text.length line in
  let from = Stream.pos stream in
  if from >= length then classify_word line (Stream.start stream) length
  else
    let first = Text.get line from in
    let after = from + 1 in
    Stream.set_pos stream after;
    match first with
    | 0x22 ->
        state.continuation <- Quoted Double;
        token_string stream state Double
    | 0x27 ->
        state.continuation <- Quoted Single;
        token_string stream state Single
    | unit when is_punctuation unit -> Some "punctuation"
    | 0x23 ->
        Stream.skip_to_end stream;
        Some "atom"
    | 0x25 ->
        (* eatWhile(/\b/) tests each individual code unit, equivalent to \w. *)
        Stream.set_pos stream (scan_while line length is_word after);
        Some "atom"
    | unit when is_digit unit ->
        Stream.set_pos stream (scan_while line length is_number_tail after);
        Some "number"
    | 0x2f when code_unit_at line after = 0x2a ->
        Stream.set_pos stream (after + 1);
        state.continuation <- Block_comment;
        token_comment stream state
    | 0x2f when code_unit_at line after = 0x2f ->
        Stream.skip_to_end stream;
        Some "comment"
    | 0x40
      when consume_literal stream line after "try"
           || consume_literal stream line after "catch"
           || consume_literal stream line after "lazy" ->
        Some "keyword"
    | unit when is_operator unit ->
        Stream.set_pos stream (scan_while line length is_operator after);
        Some "operator"
    | _ ->
        let stop = scan_while line length is_identifier_tail after in
        Stream.set_pos stream stop;
        classify_word line (Stream.start stream) stop

let token stream state =
  if Stream.eat_space stream then None
  else
    match state.continuation with
    | Base -> token_base stream state
    | Quoted quote -> token_string stream state quote
    | Block_comment -> token_comment stream state

let indent_on_input line =
  let length = Text.length line in
  let brace = scan_while line length Stream.is_whitespace_code_unit 0 in
  brace = length - 1
  && match Text.get line brace with 0x7b | 0x7d -> true | _ -> false

let ttcn =
  let language_data =
    Mode.data ~line:"//" ~block:("/*", "*/") ~indent_on_input ~autocomplete []
  in
  Mode.Parser.create ~name:"ttcn" ~language_data
    ~start_state:(fun _ -> { continuation = Base })
    ~copy_state:(fun state -> { continuation = state.continuation })
    token
