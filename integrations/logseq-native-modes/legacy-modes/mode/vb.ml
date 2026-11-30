(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type continuation = Unmatchable | Prefixed of Text.t
type digit_run = { line : Text.t; first : int; stop : int }

type state = {
  mutable continuation : continuation option;
  mutable current_indent : int;
  mutable do_in_line : bool;
  mutable digit_run : digit_run option;
}

let start_state _ =
  {
    continuation = None;
    current_indent = 0;
    do_in_line = false;
    digit_run = None;
  }

(* A checkpoint can resume on a different line. Lookahead is local to the
   current line and need not keep that line alive in the copy. *)
let copy_state state = { state with digit_run = None }

type word = Opening | Middle | Closing | End | Do | Operator | Keyword

let words = String.split_on_char ' '

let opening =
  words
    "class module sub enum select while if function get set property try \
     structure synclock using with"

let middle = words "else elseif case catch finally"
let closing = words "next loop"
let operators = words "and andalso or orelse xor in not is isnot like"

let keywords =
  words
    "#const #else #elseif #end #if #region addhandler addressof alias as byref \
     byval cbool cbyte cchar cdate cdbl cdec cint clng cobj compare const \
     continue csbyte cshort csng cstr cuint culng cushort declare default \
     delegate dim directcast each erase error event exit explicit false for \
     friend gettype goto handles implements imports infer inherits interface \
     isfalse istrue lib me mod mustinherit mustoverride my mybase myclass \
     namespace narrowing new nothing notinheritable notoverridable of off on \
     operator option optional out overloads overridable overrides paramarray \
     partial private protected public raiseevent readonly redim removehandler \
     resume return shadows shared static step stop strict then throw to true \
     trycast typeof until until when widening withevents writeonly"

let types =
  words
    "object boolean char string byte sbyte short ushort int16 uint16 integer \
     uinteger int32 uint32 long ulong int64 uint64 decimal single double float \
     date datetime intptr uintptr"

let word_table =
  let table = Array.make 128 [] in
  let add (kind, words) =
    List.iter
      (fun word ->
        let key = Char.code word.[0] in
        table.(key) <- (word, kind) :: table.(key))
      words
  in
  List.iter add
    [
      (Opening, opening);
      (Middle, middle);
      (Closing, closing);
      (End, [ "end" ]);
      (Do, [ "do" ]);
      (Operator, operators);
      (Keyword, keywords);
      (Keyword, types);
    ];
  table

let ascii_at line pos =
  if pos < 0 || pos >= Text.length line then '\000'
  else
    let unit = Text.get line pos in
    if unit <= 0x7f then Char.chr unit else '\000'

let is_digit = function '0' .. '9' -> true | _ -> false
let is_octal = function '0' .. '7' -> true | _ -> false

let is_hex = function
  | '0' .. '9' | 'a' .. 'f' | 'A' .. 'F' -> true
  | _ -> false

let is_word = function
  | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true
  | _ -> false

let rec scan predicate line pos =
  if predicate (ascii_at line pos) then scan predicate line (pos + 1) else pos

(* The upstream word regexps use ASCII word boundaries and case folding for
   the ASCII vocabulary. Classify directly from the line's UTF-16 units. *)
let word_kind line from stop =
  let first = Char.lowercase_ascii (ascii_at line from) in
  let rec matches pattern index =
    index = String.length pattern
    || Char.lowercase_ascii (ascii_at line (from + index)) = pattern.[index]
       && matches pattern (index + 1)
  in
  let rec find = function
    | [] -> None
    | (pattern, kind) :: rest ->
        if String.length pattern = stop - from && matches pattern 1 then
          Some kind
        else find rest
  in
  find word_table.(Char.code first)

let eat_char line pos char = if ascii_at line pos = char then pos + 1 else pos

let eat_letter line pos lowercase =
  if Char.lowercase_ascii (ascii_at line pos) = lowercase then pos + 1 else pos

let decimal_end state line from first =
  let integer_end =
    if first = '.' then from
    else
      match state.digit_run with
      | Some run when run.line == line && run.first <= from && from < run.stop
        ->
          run.stop
      | _ -> scan is_digit line (from + 1)
  in
  if ascii_at line integer_end = '.' then
    let fractional_start = integer_end + 1 in
    let fractional_end = scan is_digit line fractional_start in
    if fractional_end > fractional_start then
      eat_letter line (eat_letter line fractional_end 'f') 'j'
    else if integer_end > from then
      (* A trailing period with no fractional digits matches the
         case-sensitive float rule. *)
      eat_letter line (eat_char line fractional_end 'F') 'j'
    else from
  else if first <> '0' then
    let stop = eat_char line integer_end 'F' in
    eat_letter line (eat_letter line stop 'j') 'l'
  else if integer_end > from + 1 then (
    (* Each rejected zero is its own token. Reuse the first lookahead through
       the digit run so a line of zeros takes linear time. *)
    (match state.digit_run with
    | Some run when run.line == line && run.first <= from && from < run.stop ->
        ()
    | _ -> state.digit_run <- Some { line; first = from; stop = integer_end });
    from)
  else if Char.lowercase_ascii (ascii_at line integer_end) = 'x' then from
  else eat_letter line integer_end 'l'

let number_end state line from = function
  | ('0' .. '9' | '.') as first -> decimal_end state line from first
  | '&' ->
      let start = from + 2 in
      let stop =
        match Char.lowercase_ascii (ascii_at line (from + 1)) with
        | 'h' -> scan is_hex line start
        | 'o' -> scan is_octal line start
        | _ -> start
      in
      if stop = start then from else eat_letter line stop 'l'
  | _ -> from

let quote = Mode.text "\""

let consume_string stream state delimiter =
  if Stream.skip_to stream delimiter then (
    Stream.set_pos stream (Stream.pos stream + Text.length delimiter);
    state.continuation <- None)
  else Stream.skip_to_end stream;
  Some "string"

let open_string stream state from =
  Stream.set_pos stream (from + 1);
  if Stream.start stream = from then consume_string stream state quote
  else
    let delimiter = Stream.current stream in
    if
      Text.length delimiter > 1
      && (Text.get delimiter 0 = 0x22 || Text.get delimiter 0 = 0x27)
    then (
      let delimiter = Text.compact delimiter in
      state.continuation <- Some (Prefixed delimiter);
      consume_string stream state delimiter)
    else (
      (* The base tokenizer can be called after consuming a period. Its full
         delimiter then starts with a non-quote, which the upstream string
         scanner always skips before trying to match the delimiter. *)
      state.continuation <- Some Unmatchable;
      Stream.skip_to_end stream;
      Some "string")

let consume stream stop style =
  Stream.set_pos stream stop;
  style

let punctuation stream line from first =
  let second = ascii_at line (from + 1) in
  match (first, second) with
  | '/', '/' | '>', '>' | '<', '<' | '*', '*' ->
      if ascii_at line (from + 2) = '=' then consume stream (from + 3) None
      else consume stream (from + 2) (Some "operator")
  | ('+' | '-' | '*' | '%' | '/' | '&' | '|' | '^'), '=' ->
      consume stream (from + 2) None
  | ('=' | '<' | '>'), '=' | '<', '>' ->
      consume stream (from + 2) (Some "operator")
  | ( ( '+' | '-' | '*' | '/' | '%' | '&' | '\\' | '|' | '^' | '~' | '<' | '>'
      | '!' ),
      _ ) ->
      consume stream (from + 1) (Some "operator")
  | ( ( '(' | ')' | '[' | ']' | '{' | '}' | '@' | ',' | ':' | '`' | '=' | ';'
      | '.' ),
      _ ) ->
      consume stream (from + 1) None
  | _ ->
      if not (Stream.eol stream) then Stream.set_pos stream (from + 1);
      Some "error"

let adjust_indent state levels =
  state.current_indent <- state.current_indent + levels

let token_word stream state line from first =
  let stop = scan is_word line (from + 1) in
  match word_kind line from stop with
  | Some Operator -> consume stream stop (Some "operator")
  | Some word ->
      (match word with
      | Do ->
          adjust_indent state 1;
          state.do_in_line <- true
      | Opening ->
          if state.do_in_line then state.do_in_line <- false
          else adjust_indent state 1
      | Closing -> adjust_indent state (-1)
      | End -> adjust_indent state (-2)
      | Keyword | Middle | Operator -> ());
      consume stream stop (Some "keyword")
  | None when first = '#' -> consume stream (from + 1) (Some "error")
  | None -> consume stream stop (Some "variable")

let token_base stream state =
  if Stream.eat_space stream then None
  else
    let line = Stream.string stream in
    let from = Stream.pos stream in
    match ascii_at line from with
    | '\'' ->
        Stream.skip_to_end stream;
        Some "comment"
    | '"' -> open_string stream state from
    | ('a' .. 'z' | 'A' .. 'Z' | '_' | '#') as first ->
        token_word stream state line from first
    | first ->
        let stop = number_end state line from first in
        if stop > from then consume stream stop (Some "number")
        else punctuation stream line from first

let tokenize stream state =
  match state.continuation with
  | None -> token_base stream state
  | Some (Prefixed delimiter) -> consume_string stream state delimiter
  | Some Unmatchable ->
      Stream.skip_to_end stream;
      Some "string"

let token stream state =
  if Stream.sol stream then (
    state.do_in_line <- false;
    state.digit_run <- None);
  let style = tokenize stream state in
  let start = Stream.start stream in
  let style =
    if Stream.pos stream - start <> 1 then style
    else
      match ascii_at (Stream.string stream) start with
      | '.' -> (
          match tokenize stream state with
          | Some "variable" as style -> style
          | _ -> Some "error")
      | '[' | '(' | '{' ->
          adjust_indent state 1;
          style
      | ']' | ')' | '}' ->
          adjust_indent state (-1);
          style
      | _ -> style
  in
  if Stream.eol stream then state.digit_run <- None;
  style

let indent state text ~unit_width =
  let length = Text.length text in
  let rec skip_space pos =
    if pos < length && Stream.is_whitespace_code_unit (Text.get text pos) then
      skip_space (pos + 1)
    else pos
  in
  let from = skip_space 0 in
  let stop = scan is_word text from in
  let levels =
    match word_kind text from stop with
    | Some (Closing | End | Middle) -> state.current_indent - 1
    | _ -> max 0 state.current_indent
  in
  Some (unit_width * levels)

let vb =
  let autocomplete =
    opening @ middle @ closing @ operators @ keywords @ types
  in
  let language_data =
    Mode.data ~line:"'" ~close_brackets:[ "("; "["; "{"; "\"" ] ~autocomplete []
  in
  Mode.Parser.create ~name:"vb" ~indent ~language_data ~start_state ~copy_state
    token
