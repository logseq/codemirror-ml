(* Ported from @codemirror/legacy-modes 6.5.5, mode/pig.js
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module S = Mode.Stream
module T = Mode.Text

type tokenizer = Base | Comment | String of int
type state = { mutable tokenizer : tokenizer }

let builtin_words =
  "ABS ACOS ARITY ASIN ATAN AVG BAGSIZE BINSTORAGE BLOOM BUILDBLOOM CBRT CEIL \
   CONCAT COR COS COSH COUNT COUNT_STAR COV CONSTANTSIZE CUBEDIMENSIONS DIFF \
   DISTINCT DOUBLEABS DOUBLEAVG DOUBLEBASE DOUBLEMAX DOUBLEMIN DOUBLEROUND \
   DOUBLESUM EXP FLOOR FLOATABS FLOATAVG FLOATMAX FLOATMIN FLOATROUND FLOATSUM \
   GENERICINVOKER INDEXOF INTABS INTAVG INTMAX INTMIN INTSUM INVOKEFORDOUBLE \
   INVOKEFORFLOAT INVOKEFORINT INVOKEFORLONG INVOKEFORSTRING INVOKER ISEMPTY \
   JSONLOADER JSONMETADATA JSONSTORAGE LAST_INDEX_OF LCFIRST LOG LOG10 LOWER \
   LONGABS LONGAVG LONGMAX LONGMIN LONGSUM MAX MIN MAPSIZE MONITOREDUDF \
   NONDETERMINISTIC OUTPUTSCHEMA  PIGSTORAGE PIGSTREAMING RANDOM REGEX_EXTRACT \
   REGEX_EXTRACT_ALL REPLACE ROUND SIN SINH SIZE SQRT STRSPLIT SUBSTRING SUM \
   STRINGCONCAT STRINGMAX STRINGMIN STRINGSIZE TAN TANH TOBAG TOKENIZE TOMAP \
   TOP TOTUPLE TRIM TEXTLOADER TUPLESIZE UCFIRST UPPER UTF8STORAGECONVERTER "

let keyword_words =
  "VOID IMPORT RETURNS DEFINE LOAD FILTER FOREACH ORDER CUBE DISTINCT COGROUP \
   JOIN CROSS UNION SPLIT INTO IF OTHERWISE ALL AS BY USING INNER OUTER \
   ONSCHEMA PARALLEL PARTITION GROUP AND OR NOT GENERATE FLATTEN ASC DESC IS \
   STREAM THROUGH STORE MAPREDUCE SHIP CACHE INPUT OUTPUT STDERROR STDIN \
   STDOUT LIMIT SAMPLE LEFT RIGHT FULL EQ GT LT GTE LTE NEQ MATCHES TRUE FALSE \
   DUMP"

let type_words =
  "BOOLEAN INT LONG FLOAT DOUBLE CHARARRAY BYTEARRAY BAG TUPLE MAP "

let words text = String.split_on_char ' ' text

type word_kind = Keyword | Builtin | Type

let vocabulary, longest_word =
  let table = Hashtbl.create 175 in
  let longest = ref 0 in
  let add kind text =
    List.iter
      (fun word ->
        Hashtbl.replace table word kind;
        longest := max !longest (String.length word))
      (words text)
  in
  add Type type_words;
  add Builtin builtin_words;
  add Keyword keyword_words;
  (table, !longest)

let c = Char.code
let unit_at text i = if i >= 0 && i < T.length text then T.get text i else -1
let peek stream = unit_at (S.string stream) (S.pos stream)

let next stream =
  let ch = peek stream in
  if ch <> -1 then S.set_pos stream (S.pos stream + 1);
  ch

let eat stream ch =
  if peek stream = ch then (
    ignore (next stream);
    true)
  else false

let in_chars chars ch =
  ch >= 0 && ch < 128 && String.contains chars (Char.chr ch)

let operator = in_chars "*+-%<>=&?:/!|"
let digit ch = ch >= 48 && ch <= 57

let word ch =
  let lower = ch lor 0x20 in
  (lower >= 97 && lower <= 122) || digit ch || ch = 95

let eat_while stream test =
  let text = S.string stream in
  let rec loop i =
    let ch = unit_at text i in
    if ch <> -1 && test ch then loop (i + 1) else i
  in
  S.set_pos stream (loop (S.pos stream))

let token_comment stream state =
  let rec loop after_star =
    match next stream with
    | -1 -> ()
    | 47 when after_star -> state.tokenizer <- Base
    | ch -> loop (ch = 42)
  in
  loop false;
  Some "comment"

let token_string stream state quote =
  let rec loop escaped =
    match next stream with
    | -1 -> if not escaped then state.tokenizer <- Base
    | ch when (not escaped) && quote = ch -> state.tokenizer <- Base
    | ch -> loop ((not escaped) && ch = 92)
  in
  loop false;
  Some "error"

(* All table entries are ASCII. Only the first UTF-16 unit in the word
   may be non-ASCII, and only these units uppercase to ASCII letters. *)
let uppercase_ascii_prefix = function
  | 0x00df -> Some "SS"
  | 0x0131 -> Some "I"
  | 0x017f -> Some "S"
  | 0xfb00 -> Some "FF"
  | 0xfb01 -> Some "FI"
  | 0xfb02 -> Some "FL"
  | 0xfb03 -> Some "FFI"
  | 0xfb04 -> Some "FFL"
  | 0xfb05 | 0xfb06 -> Some "ST"
  | _ -> None

let upper_word stream ch =
  let text = S.string stream and from = S.start stream in
  let length = S.pos stream - from in
  let ascii stop =
    String.init
      (S.pos stream - stop)
      (fun i -> Char.uppercase_ascii (Char.chr (T.get text (stop + i))))
  in
  if length > longest_word then None
  else if length = 0 then Some ""
  else if ch >= 0 && ch < 128 then Some (ascii from)
  else
    Option.map
      (fun prefix -> prefix ^ ascii (from + 1))
      (uppercase_ascii_prefix ch)

let token_word stream ch =
  eat_while stream (fun ch -> word ch || ch = 36);
  match Option.bind (upper_word stream ch) (Hashtbl.find_opt vocabulary) with
  | Some Keyword ->
      if eat stream (c ')') || eat stream (c '.') then Some "variable"
      else Some "keyword"
  | Some Builtin -> Some "builtin"
  | Some Type -> Some "type"
  | None -> Some "variable"

let token_base stream state =
  let ch = next stream in
  if ch = c '\'' || ch = c '"' then (
    state.tokenizer <- String ch;
    token_string stream state ch)
  else if in_chars "[]{}(),;." ch then None
  else if digit ch then (
    eat_while stream (fun ch -> word ch || ch = 46);
    Some "number")
  else if ch = c '/' && eat stream (c '*') then (
    state.tokenizer <- Comment;
    token_comment stream state)
  else if ch = c '-' && eat stream (c '-') then (
    S.skip_to_end stream;
    Some "comment")
  else if operator ch then (
    eat_while stream operator;
    Some "operator")
  else token_word stream ch

let token stream state =
  if S.eat_space stream then None
  else
    match state.tokenizer with
    | Base -> token_base stream state
    | Comment -> token_comment stream state
    | String quote -> token_string stream state quote

let pig =
  let autocomplete = words (builtin_words ^ type_words ^ keyword_words) in
  Mode.Parser.create ~name:"pig"
    ~language_data:(Mode.data ~autocomplete [])
    ~start_state:(fun _ -> { tokenizer = Base })
    ~copy_state:(fun state -> { tokenizer = state.tokenizer })
    token
