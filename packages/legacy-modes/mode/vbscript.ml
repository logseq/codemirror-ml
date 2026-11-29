(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text
module Edges = Map.Make (Char)

type word_kind =
  | Comment
  | Word_operator
  | No_indent
  | Do
  | Open
  | Middle
  | End
  | Close
  | Keyword
  | Atom
  | Member
  | Builtin

type word = { kind : word_kind; member : bool }
type trie = { word : word option; edges : trie Edges.t }

let empty = { word = None; edges = Edges.empty }

let rec add_word trie spelling word index =
  if index = String.length spelling then
    (* Keep the first lexical rule and the separate member spelling check. *)
    let word =
      match trie.word with
      | None -> word
      | Some first -> { first with member = first.member || word.member }
    in
    { trie with word = Some word }
  else
    let letter = spelling.[index] in
    let next = Option.value (Edges.find_opt letter trie.edges) ~default:empty in
    {
      trie with
      edges =
        Edges.add letter (add_word next spelling word (index + 1)) trie.edges;
    }

let add_words kind spellings trie =
  let word = { kind; member = kind = Member } in
  List.fold_left
    (fun trie spelling ->
      add_word trie (String.lowercase_ascii spelling) word 0)
    trie spellings

let vocabularies =
  let plain =
    empty
    |> add_words Comment [ "rem" ]
    |> add_words Word_operator
         [ "and"; "or"; "not"; "xor"; "is"; "mod"; "eqv"; "imp" ]
    |> add_words No_indent [ "on error resume next"; "exit" ]
    |> add_words Do [ "do" ]
    |> add_words Open
         [
           "class";
           "sub";
           "select";
           "while";
           "if";
           "function";
           "property";
           "with";
           "for";
         ]
    |> add_words Middle [ "else"; "elseif"; "case" ]
    |> add_words End [ "end" ]
    |> add_words Close [ "next"; "loop"; "wend" ]
    |> add_words Keyword
         [
           "dim";
           "redim";
           "then";
           "until";
           "randomize";
           "byval";
           "byref";
           "new";
           "property";
           "exit";
           "in";
           "const";
           "private";
           "public";
           "get";
           "set";
           "let";
           "stop";
           "on error resume next";
           "on error goto 0";
           "option explicit";
           "call";
           "me";
         ]
    |> add_words Atom [ "true"; "false"; "nothing"; "empty"; "null" ]
    |> add_words Member
         [
           "clear";
           "execute";
           "raise";
           "replace";
           "test";
           "write";
           "writeline";
           "close";
           "open";
           "state";
           "eof";
           "update";
           "addnew";
           "end";
           "createobject";
           "quit";
           "description";
           "firstindex";
           "global";
           "helpcontext";
           "helpfile";
           "ignorecase";
           "length";
           "number";
           "pattern";
           "source";
           "value";
           "count";
         ]
    |> add_words Builtin
         [
           "abs";
           "array";
           "asc";
           "atn";
           "cbool";
           "cbyte";
           "ccur";
           "cdate";
           "cdbl";
           "chr";
           "cint";
           "clng";
           "cos";
           "csng";
           "cstr";
           "date";
           "dateadd";
           "datediff";
           "datepart";
           "dateserial";
           "datevalue";
           "day";
           "escape";
           "eval";
           "execute";
           "exp";
           "filter";
           "formatcurrency";
           "formatdatetime";
           "formatnumber";
           "formatpercent";
           "getlocale";
           "getobject";
           "getref";
           "hex";
           "hour";
           "inputbox";
           "instr";
           "instrrev";
           "int";
           "fix";
           "isarray";
           "isdate";
           "isempty";
           "isnull";
           "isnumeric";
           "isobject";
           "join";
           "lbound";
           "lcase";
           "left";
           "len";
           "loadpicture";
           "log";
           "ltrim";
           "rtrim";
           "trim";
           "maths";
           "mid";
           "minute";
           "month";
           "monthname";
           "msgbox";
           "now";
           "oct";
           "replace";
           "rgb";
           "right";
           "rnd";
           "round";
           "scriptengine";
           "scriptenginebuildversion";
           "scriptenginemajorversion";
           "scriptengineminorversion";
           "second";
           "setlocale";
           "sgn";
           "sin";
           "space";
           "split";
           "sqr";
           "strcomp";
           "string";
           "strreverse";
           "tan";
           "time";
           "timer";
           "timeserial";
           "timevalue";
           "typename";
           "ubound";
           "ucase";
           "unescape";
           "vartype";
           "weekday";
           "weekdayname";
           "year";
         ]
    |> add_words Builtin
         [
           "WScript";
           "err";
           "debug";
           "RegExp";
           "vbBlack";
           "vbRed";
           "vbGreen";
           "vbYellow";
           "vbBlue";
           "vbMagenta";
           "vbCyan";
           "vbWhite";
           "vbBinaryCompare";
           "vbTextCompare";
           "vbSunday";
           "vbMonday";
           "vbTuesday";
           "vbWednesday";
           "vbThursday";
           "vbFriday";
           "vbSaturday";
           "vbUseSystemDayOfWeek";
           "vbFirstJan1";
           "vbFirstFourDays";
           "vbFirstFullWeek";
           "vbGeneralDate";
           "vbLongDate";
           "vbShortDate";
           "vbLongTime";
           "vbShortTime";
           "vbObjectError";
           "vbOKOnly";
           "vbOKCancel";
           "vbAbortRetryIgnore";
           "vbYesNoCancel";
           "vbYesNo";
           "vbRetryCancel";
           "vbCritical";
           "vbQuestion";
           "vbExclamation";
           "vbInformation";
           "vbDefaultButton1";
           "vbDefaultButton2";
           "vbDefaultButton3";
           "vbDefaultButton4";
           "vbApplicationModal";
           "vbSystemModal";
           "vbOK";
           "vbCancel";
           "vbAbort";
           "vbRetry";
           "vbIgnore";
           "vbYes";
           "vbNo";
           "vbCr";
           "VbCrLf";
           "vbFormFeed";
           "vbLf";
           "vbNewLine";
           "vbNullChar";
           "vbNullString";
           "vbTab";
           "vbVerticalTab";
           "vbUseDefault";
           "vbTrue";
           "vbFalse";
           "vbEmpty";
           "vbNull";
           "vbInteger";
           "vbLong";
           "vbSingle";
           "vbDouble";
           "vbCurrency";
           "vbDate";
           "vbString";
           "vbObject";
           "vbError";
           "vbBoolean";
           "vbVariant";
           "vbDataObject";
           "vbDecimal";
           "vbByte";
           "vbArray";
         ]
  in
  let asp =
    plain
    |> add_words Builtin
         [ "server"; "response"; "request"; "session"; "application" ]
    |> add_words Member
         [
           "addheader";
           "appendtolog";
           "binarywrite";
           "end";
           "flush";
           "redirect";
           "binaryread";
           "remove";
           "removeall";
           "lock";
           "unlock";
           "abandon";
           "getlasterror";
           "htmlencode";
           "mappath";
           "transfer";
           "urlencode";
           "buffer";
           "cachecontrol";
           "charset";
           "contenttype";
           "expires";
           "expiresabsolute";
           "isclientconnected";
           "pics";
           "status";
           "clientcertificate";
           "cookies";
           "form";
           "querystring";
           "servervariables";
           "totalbytes";
           "contents";
           "staticobjects";
           "codepage";
           "lcid";
           "sessionid";
           "timeout";
           "scripttimeout";
         ]
  in
  (plain, asp)

let ascii_at line pos =
  if pos < 0 || pos >= Text.length line then '\000'
  else
    let unit = Text.get line pos in
    if unit <= 0x7f then Char.chr unit else '\000'

let letter = function 'a' .. 'z' | 'A' .. 'Z' -> true | _ -> false
let digit = function '0' .. '9' -> true | _ -> false
let word_char = function '_' | '0' .. '9' -> true | ch -> letter ch
let digit_or_dot ch = ch = '.' || digit ch
let octal_digit = function '0' .. '7' -> true | _ -> false
let hex_digit = function 'a' .. 'f' | 'A' .. 'F' -> true | ch -> digit ch
let identifier_suffix ch = ch = '_' || letter ch

let rec find_word line trie index exact =
  let unit = ascii_at line index in
  match trie.word with
  | Some word when not (word_char unit) -> Some (word, index, exact)
  | _ -> (
      let lower = Char.lowercase_ascii unit in
      match Edges.find_opt lower trie.edges with
      | Some next -> find_word line next (index + 1) (exact && lower = unit)
      | None -> None)

let scan line index test =
  let length = Text.length line in
  let rec loop index =
    if index < length && test (ascii_at line index) then loop (index + 1)
    else index
  in
  loop index

type span = { mutable start : int; mutable stop : int }
type number_scan = { line : Text.t; run : span; digits : span }

type state = {
  mutable current_indent : int;
  mutable skip_indent : bool;
  mutable string_delimiter : Text.t option;
  mutable number_scan : number_scan option;
}

let start_state _ =
  {
    current_indent = 0;
    skip_indent = false;
    string_delimiter = None;
    number_scan = None;
  }

let copy_state state = { state with number_scan = None }

let number_scan state line =
  match state.number_scan with
  | Some scan when scan.line == line -> scan
  | _ ->
      let scan =
        {
          line;
          run = { start = 0; stop = 0 };
          digits = { start = 0; stop = 0 };
        }
      in
      state.number_scan <- Some scan;
      scan

(* Leading zeros and rejected numeric prefixes can produce a token per code
   unit. Reuse the lookahead while the cursor remains in the same run. *)
let run_end line span start test =
  if span.start <= start && start < span.stop then span.stop
  else
    let stop = scan line start test in
    span.start <- start;
    span.stop <- stop;
    stop

let optional_suffix line stop suffix =
  if Char.lowercase_ascii (ascii_at line stop) = suffix then stop + 1 else stop

let integer_end line ~start ~digits_stop ~prefix =
  match ascii_at line start with
  | '&' ->
      let first_digit = start + 2 in
      let stop =
        scan line first_digit (if prefix = 'h' then hex_digit else octal_digit)
      in
      if stop > first_digit then stop else start
  | '1' .. '9' ->
      let stop =
        if ascii_at line digits_stop = 'F' then digits_stop + 1 else digits_stop
      in
      optional_suffix line stop 'j'
  | '0' ->
      let next = Char.lowercase_ascii (ascii_at line (start + 1)) in
      if digit next || next = 'x' then start else start + 1
  | _ -> start

let take_number stream state line start first =
  let prefix =
    if first = '&' then Char.lowercase_ascii (ascii_at line (start + 1))
    else '\000'
  in
  let candidate = if prefix = 'h' || prefix = 'o' then start + 2 else start in
  if not (digit_or_dot (ascii_at line candidate)) then false
  else
    let cache = number_scan state line in
    let stop = run_end line cache.run candidate digit_or_dot in
    if identifier_suffix (ascii_at line stop) then false
    else
      let digits_stop = run_end line cache.digits start digit in
      let stop =
        if
          ascii_at line digits_stop = '.'
          && (digits_stop > start || digit (ascii_at line (digits_stop + 1)))
        then
          optional_suffix line
            (run_end line cache.digits (digits_stop + 1) digit)
            'j'
        else
          let stop = integer_end line ~start ~digits_stop ~prefix in
          if stop > start then optional_suffix line stop 'l' else start
      in
      if stop = start then false
      else (
        Stream.set_pos stream stop;
        true)

let quoted_delimiter = Mode.text "\""
let member_delimiter = Mode.text ".\""

let token_string stream state delimiter =
  let line = Stream.string stream in
  let length = Text.length delimiter in
  let can_close =
    length = 0
    || match Text.get delimiter 0 with 0x22 | 0x27 -> true | _ -> false
  in
  let not_quote = function '\'' | '"' -> false | _ -> true in
  let rec read () =
    if not (Stream.eol stream) then (
      Stream.set_pos stream (scan line (Stream.pos stream) not_quote);
      if Stream.match_string stream delimiter then
        state.string_delimiter <- None
      else if not (Stream.eol stream) then (
        Stream.set_pos stream (Stream.pos stream + 1);
        read ()))
  in
  if length = 1 then (
    let quote = scan line (Stream.pos stream) (fun ch -> ch <> '"') in
    Stream.set_pos stream
      (if quote < Text.length line then quote + 1 else quote);
    state.string_delimiter <- None)
  else if can_close then read ()
  else Stream.skip_to_end stream;
  Some "string"

let adjust_indent state delta =
  if state.skip_indent then state.skip_indent <- false
  else state.current_indent <- state.current_indent + delta

let word_style stream state ~after_dot ~exact word =
  let style =
    match word.kind with
    | Comment ->
        Stream.skip_to_end stream;
        Some "comment"
    | Word_operator -> Some "operator"
    | No_indent ->
        state.skip_indent <- true;
        Some "keyword"
    | Do ->
        state.current_indent <- state.current_indent + 1;
        state.skip_indent <- true;
        Some "keyword"
    | Open ->
        adjust_indent state 1;
        Some "keyword"
    | Close ->
        adjust_indent state (-1);
        Some "keyword"
    | End ->
        state.current_indent <- state.current_indent - 2;
        Some "keyword"
    | Middle | Keyword -> Some "keyword"
    | Atom -> Some "atom"
    | Member -> Some "variableName.special"
    | Builtin -> Some "builtin"
  in
  match style with
  | Some ("keyword" | "builtin" | "variableName.special")
    when after_dot && word.member && exact ->
      Some "keyword"
  | Some ("keyword" | "builtin") when after_dot -> Some "variable"
  | _ -> style

let token_base vocabulary stream state ~after_dot =
  if Stream.eat_space stream then None
  else
    let line = Stream.string stream in
    let start = Stream.pos stream in
    let ch = ascii_at line start in
    let advance () = Stream.set_pos stream (start + 1) in
    match ch with
    | '\'' ->
        Stream.skip_to_end stream;
        Some "comment"
    | ('0' .. '9' | '.' | '&') when take_number stream state line start ch ->
        Some "number"
    | '"' ->
        advance ();
        (* The whole token is the delimiter, including a preceding dot. *)
        let delimiter =
          if Stream.start stream = start then quoted_delimiter
          else if after_dot then member_delimiter
          else Text.compact (Stream.current stream)
        in
        state.string_delimiter <- Some delimiter;
        token_string stream state delimiter
    | ('<' | '>')
      when match ascii_at line (start + 1) with
           | '=' -> true
           | '>' -> ch = '<'
           | _ -> false ->
        Stream.set_pos stream (start + 2);
        Some "operator"
    | '+' | '-' | '*' | '/' | '&' | '\\' | '^' | '<' | '>' | '=' ->
        advance ();
        Some "operator"
    | '.' | ',' ->
        advance ();
        None
    | '(' | ')' ->
        advance ();
        Some "bracket"
    | 'a' .. 'z' | 'A' .. 'Z' -> (
        match find_word line vocabulary start true with
        | Some (word, stop, exact) ->
            Stream.set_pos stream stop;
            word_style stream state ~after_dot ~exact word
        | None ->
            Stream.set_pos stream (scan line (start + 1) word_char);
            Some "variable")
    | _ ->
        if not (Stream.eol stream) then advance ();
        Some "error"

let token vocabulary stream state =
  if Stream.sol stream then (
    state.skip_indent <- false;
    state.number_scan <- None);
  let lex ~after_dot =
    match state.string_delimiter with
    | None -> token_base vocabulary stream state ~after_dot
    | Some delimiter -> token_string stream state delimiter
  in
  let style = lex ~after_dot:false in
  let start = Stream.start stream in
  let style =
    if
      Stream.pos stream = start + 1
      && ascii_at (Stream.string stream) start = '.'
    then
      match lex ~after_dot:true with
      | Some ("variable" | "variableName.special" | "keyword") as member ->
          member
      | _ -> Some "error"
    else style
  in
  if Stream.eol stream then state.number_scan <- None;
  style

let indent vocabulary state text ~unit_width =
  let rec first_nonspace index =
    if
      index < Text.length text
      && Stream.is_whitespace_code_unit (Text.get text index)
    then first_nonspace (index + 1)
    else index
  in
  let level =
    match find_word text vocabulary (first_nonspace 0) true with
    | Some ({ kind = Close | End | Middle; _ }, _, _) ->
        state.current_indent - 1
    | _ -> max 0 state.current_indent
  in
  Some (level * unit_width)

let create vocabulary =
  Mode.Parser.create ~name:"vbscript" ~start_state ~copy_state
    ~indent:(indent vocabulary) (token vocabulary)

let vb_script = create (fst vocabularies)
let vb_script_asp = create (snd vocabularies)
