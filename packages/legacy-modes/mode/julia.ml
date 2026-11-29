(* Ported from @codemirror/legacy-modes mode/julia at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text
module Regexp = Codemirror_regexp

type delimiter = Backtick | Double_quote | Triple_quote
type tokenizer = Base | Annotation | Comment | Character | String of delimiter
type scope = Array | Generator | Block
type last_token = End | Definition_keyword | Other
type word = Opener | Closer | Keyword | Builtin | Membership

type line_cache = {
  text : Text.t;
  mutable input : Regexp.Utf16.t option;
  mutable no_brace : (int * int) option;
  mutable no_string_quote : (int * int) option;
}

type state = {
  mutable tokenizer : tokenizer;
  mutable scopes : scope list;
  mutable depth : int;
  mutable last_token : last_token;
  mutable leaving_expr : bool;
  mutable is_definition : bool;
  mutable nested_arrays : int;
  mutable nested_comments : int;
  mutable nested_generators : int;
  mutable nested_parameters : int;
  mutable cache : line_cache option;
}

let start_state _ =
  {
    tokenizer = Base;
    scopes = [];
    depth = 0;
    last_token = Other;
    leaving_expr = false;
    is_definition = false;
    nested_arrays = 0;
    nested_comments = 0;
    nested_generators = 0;
    nested_parameters = 0;
    cache = None;
  }

let copy_state state = { state with cache = None }

let cache stream state =
  let text = Stream.string stream in
  match state.cache with
  | Some cached when cached.text == text -> cached
  | _ ->
      let cached =
        { text; input = None; no_brace = None; no_string_quote = None }
      in
      state.cache <- Some cached;
      cached

let regexp_input stream state =
  let cached = cache stream state in
  match cached.input with
  | Some input -> input
  | None ->
      let input =
        Text.to_code_units cached.text |> Regexp.Utf16.of_code_units
      in
      cached.input <- Some input;
      input

(* Sticky rules match at the start of each upstream suffix without converting
   the remaining UTF-16 line on every token. *)
let rule = Mode.regexp ~flags:"y"
let insensitive_rule = Mode.regexp ~flags:"iy"

let matches stream state regexp =
  let last_index = Stream.pos stream in
  let result, stop =
    Regexp.exec ~last_index regexp (regexp_input stream state)
  in
  if Option.is_some result then (
    Stream.set_pos stream stop;
    true)
  else false

let keywords =
  String.split_on_char ' '
    "if else elseif while for begin let end do try catch finally return break \
     continue global local const export import importall using function where \
     macro module baremodule struct type mutable immutable quote typealias \
     abstract primitive bitstype"

let builtins = [ "true"; "false"; "nothing"; "NaN"; "Inf" ]

let words =
  let table = Hashtbl.create 64 in
  let add kind word = Hashtbl.replace table word kind in
  List.iter (add Keyword) keywords;
  List.iter (add Builtin) builtins;
  List.iter (add Opener)
    [
      "begin";
      "function";
      "type";
      "struct";
      "immutable";
      "let";
      "macro";
      "for";
      "while";
      "quote";
      "if";
      "try";
      "do";
    ];
  (* The branch keywords push a scope and immediately pop it. *)
  add Closer "end";
  List.iter (add Membership) [ "in"; "isa" ];
  table

let max_word_length =
  Hashtbl.fold (fun key _ n -> max n (String.length key)) words 0

let operators =
  rule
    {re|(?:[<>]:|[<>=]=|[!=]==|<<=?|>>>?=?|=>?|--?>|<--[->]?|\/\/|[\\%*+\-<>!\/^|&\u00F7\u22BB]=?|\?|\$|~|:|\u00D7|\u2208|\u2209|\u220B|\u220C|\u2218|\u221A|\u221B|\u2229|\u222A|\u2260|\u2264|\u2265|\u2286|\u2288|\u228A|\u22C5)|re}

let prefixed_operators prefix =
  rule
    (prefix
   ^ {re|(?:[<>]:|[<>=]=|<<=?|>>>?=?|=>|--?>|<--[->]?|\/\/|\.{2,3}|[\.\\%*+\-<>!\/^|&]=?|\?|\$|~|:)|re}
    )

let macro_operators = prefixed_operators "@"
let symbol_operators = prefixed_operators ":"

let char_literal =
  rule
    {re|(?:\\[0-7]{1,3}|\\x[A-Fa-f0-9]{1,2}|\\[abefnrtv0%?'"\\]|[^\u0027\u005C\uD800-\uDFFF]|[\uD800-\uDFFF][\uDC00-\uDFFF])'|re}

let unicode_short = insensitive_rule {re|\\u[a-f0-9]{1,4}(?=')|re}
let unicode_long = rule {re|\\U[A-Fa-f0-9]{5,8}(?=')|re}
let invalid_character = rule "[^']+(?=')"
let float_hex = insensitive_rule {re|0x\.[0-9a-f_]+p[+\-]?[_\d]+|re}
let integer_hex = insensitive_rule "0x[0-9a-f_]+"
let integer_binary = insensitive_rule "0b[01_]+"
let integer_octal = insensitive_rule "0o[0-7_]+"

let float_literal =
  insensitive_rule
    {re|(?:(?:\d[_\d]*)?\.(?!\.)(?:\d[_\d]*)?|\d[_\d]*\.(?!\.)(?:\d[_\d]*))?(?:[Eef][+\-]?[_\d]+)?|re}

let decimal = insensitive_rule {re|\d[_\d]*(?:e[+\-]?\d+)?|re}
let imaginary = rule {re|im\b|re}

let number_rules =
  [
    float_hex;
    integer_hex;
    integer_binary;
    integer_octal;
    float_literal;
    decimal;
    imaginary;
  ]

let block_start = Mode.text "#="
let block_end = Mode.text "=#"
let end_word = Mode.text "end"

let definition_keywords =
  List.map Mode.text [ "function"; "macro"; "type"; "struct"; "immutable" ]

let backtick = Mode.text "\x60"
let double_quote = Mode.text "\""
let triple_quote = Mode.text "\"\"\""
let end_index = Mode.text "]"
let end_generator = Mode.text ")"

let peek_at text index =
  if index >= 0 && index < Text.length text then Text.get text index else -1

let peek stream = peek_at (Stream.string stream) (Stream.pos stream)

let peek_ahead stream offset =
  peek_at (Stream.string stream) (Stream.pos stream + offset)

let advance stream =
  if not (Stream.eol stream) then Stream.set_pos stream (Stream.pos stream + 1)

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
let letter code = code lor 0x20 >= 0x61 && code lor 0x20 <= 0x7a
let ascii_word code = letter code || digit code || code = 0x5f
let prefix_start code = letter code || code = 0x5f || code >= 0xa1
let identifier_start code = prefix_start code && code <> 0x2218
let exclamation code = code = 0x21

let identifier stream ~start =
  if not (start (peek stream)) then false
  else (
    advance stream;
    scan_while stream (fun code -> digit code || start code);
    scan_while stream exclamation;
    true)

let prefixed_identifier stream =
  if not (prefix_start (peek_ahead stream 1)) then false
  else (
    advance stream;
    identifier stream ~start:prefix_start)

let lookup_word stream code =
  let start = Stream.pos stream in
  if not (letter code) then (None, start)
  else
    let line = Stream.string stream in
    let limit = start + max_word_length in
    let rec scan index =
      if index <= limit && ascii_word (peek_at line index) then scan (index + 1)
      else index
    in
    let stop = scan (start + 1) in
    let word =
      if stop > limit then None
      else
        let key =
          String.init (stop - start) (fun i ->
              Char.chr (Text.get line (start + i)))
        in
        Hashtbl.find_opt words key
    in
    (word, stop)

let string_delimiter stream state =
  let start = Stream.pos stream in
  let code = peek stream in
  if code = 0x60 then (
    advance stream;
    Some Backtick)
  else if code <> 0x22 && not (prefix_start code) then None
  else
    let cached = cache stream state in
    match cached.no_string_quote with
    | Some (from, stop) when from <= start && start <= stop -> None
    | _ ->
        let rec scan index =
          let code = peek_at cached.text index in
          if prefix_start code then scan (index + 1)
          else if code = 0x22 then
            if
              peek_at cached.text (index + 1) = 0x22
              && peek_at cached.text (index + 2) = 0x22
            then (
              Stream.set_pos stream (index + 3);
              Some Triple_quote)
            else (
              Stream.set_pos stream (index + 1);
              Some Double_quote)
          else (
            (* The prefix includes units such as '∘' that may split later
               identifier tokens. Do not rescan the prefix from each token. *)
            cached.no_string_quote <- Some (start, index);
            None)
        in
        scan start

let push state scope =
  state.scopes <- scope :: state.scopes;
  state.depth <- state.depth + 1

let pop state =
  match state.scopes with
  | [] -> ()
  | _ :: rest ->
      state.scopes <- rest;
      state.depth <- state.depth - 1

let rec pop_through state scope =
  match state.scopes with
  | [] -> ()
  | top :: _ ->
      pop state;
      if top <> scope then pop_through state scope

let operator = Some "operator"
let error = Some "error"
let comment = Some "comment"
let builtin_style = Some "builtin"
let string = Some "string"
let variable = Some "variable"

let token_comment stream state =
  if Stream.match_string stream block_start then
    state.nested_comments <- state.nested_comments + 1;
  let line = Stream.string stream in
  let rec scan index =
    match peek_at line index with
    | -1 | 0x0a | 0x0d | 0x2028 | 0x2029 -> Stream.skip_to_end stream
    | 0x23 when peek_at line (index + 1) = 0x3d -> Stream.set_pos stream index
    | 0x3d when peek_at line (index + 1) = 0x23 -> Stream.set_pos stream index
    | _ -> scan (index + 1)
  in
  scan (Stream.pos stream);
  if Stream.match_string stream block_end then (
    state.nested_comments <- state.nested_comments - 1;
    if state.nested_comments = 0 then state.tokenizer <- Base);
  comment

let annotation_char code =
  match code with
  | 0x2c | 0x3b | 0x7b | 0x7d | 0x28 | 0x29 | 0x3d -> false
  | _ -> not (Stream.is_whitespace_code_unit code)

let scan_to_brace stream state =
  let cached = cache stream state in
  let start = Stream.pos stream in
  match cached.no_brace with
  | Some (from, stop) when from <= start && start <= stop -> false
  | _ ->
      let rec scan index =
        match peek_at cached.text index with
        | 0x7b | 0x7d ->
            Stream.set_pos stream index;
            true
        | -1 | 0x0a | 0x0d | 0x2028 | 0x2029 ->
            (* A failed dot-lookahead leaves the cursor unchanged. Reuse
               the scanned range on later annotation tokens on this line. *)
            cached.no_brace <- Some (start, index);
            false
        | _ -> scan (index + 1)
      in
      scan start

let token_annotation stream state =
  scan_while stream annotation_char;
  if eat stream 0x7b then state.nested_parameters <- state.nested_parameters + 1
  else if eat stream 0x7d && state.nested_parameters > 0 then
    state.nested_parameters <- state.nested_parameters - 1;
  if state.nested_parameters > 0 then (
    if not (scan_to_brace stream state) then advance stream)
  else state.tokenizer <- Base;
  builtin_style

let hex_escape_value stream start =
  let text = Stream.string stream in
  let stop = Stream.pos stream in
  let rec value index acc =
    if index = stop || acc > 0x10ffff then acc
    else
      let code = Text.get text index in
      let digit =
        if code <= 0x39 then code - 0x30 else (code lor 0x20) - 0x57
      in
      value (index + 1) ((acc lsl 4) + digit)
  in
  value (start + 2) 0

let token_char stream state =
  let start = Stream.pos stream in
  let valid =
    if matches stream state char_literal then true
    else if matches stream state unicode_short then
      let value = hex_escape_value stream start in
      (value < 0xd800 || value >= 0xe000) && eat stream 0x27
    else
      matches stream state unicode_long
      && hex_escape_value stream start <= 0x10ffff
      && eat stream 0x27
  in
  if valid then (
    state.leaving_expr <- true;
    state.tokenizer <- Base;
    string)
  else (
    if not (matches stream state invalid_character) then
      Stream.skip_to_end stream;
    if eat stream 0x27 then state.tokenizer <- Base;
    error)

let token_string stream state delimiter =
  let literal =
    match delimiter with
    | Backtick -> backtick
    | Double_quote -> double_quote
    | Triple_quote -> triple_quote
  in
  let escaped = eat stream 0x5c in
  if (not escaped) && Stream.match_string stream literal then (
    state.tokenizer <- Base;
    state.leaving_expr <- true)
  else (
    if escaped || peek stream = 0x60 || peek stream = 0x22 then advance stream;
    scan_while stream (function 0x5c | 0x60 | 0x22 -> false | _ -> true));
  string

let token_dots stream =
  let start = Stream.pos stream in
  scan_while stream (( = ) 0x2e);
  if Stream.pos stream - start >= 4 then error else operator

let update_scopes state = function
  | 0x5b ->
      push state Array;
      state.nested_arrays <- state.nested_arrays + 1
  | 0x28 ->
      push state Generator;
      state.nested_generators <- state.nested_generators + 1
  | 0x5d when state.nested_arrays > 0 ->
      pop_through state Array;
      state.nested_arrays <- state.nested_arrays - 1;
      state.leaving_expr <- true
  | 0x29 when state.nested_generators > 0 ->
      pop_through state Generator;
      state.nested_generators <- state.nested_generators - 1;
      state.leaving_expr <- true
  | _ -> ()

let operator_start = function
  | 0x5c | 0x25 | 0x2a | 0x2b | 0x2d | 0x3c | 0x3d | 0x3e | 0x21 | 0x2f | 0x5e
  | 0x7c | 0x26 | 0x3f | 0x24 | 0x7e | 0x3a | 0x00d7 | 0x00f7 | 0x2208 | 0x2209
  | 0x220b | 0x220c | 0x2218 | 0x221a | 0x221b | 0x2229 | 0x222a | 0x2260
  | 0x2264 | 0x2265 | 0x2286 | 0x2288 | 0x228a | 0x22bb | 0x22c5 ->
      true
  | _ -> false

let follows_call stream stop =
  let line = Stream.string stream in
  let code = peek_at line stop in
  code = 0x28 || (code = 0x2e && peek_at line (stop + 1) = 0x28)

let tokenize_word stream state word stop code =
  match code with
  | 0x3b | 0x2c | 0x28 | 0x29 | 0x5b | 0x5d | 0x7b | 0x7d ->
      advance stream;
      None
  | _ -> (
      match word with
      | Some (Keyword | Opener | Closer) ->
          Stream.set_pos stream stop;
          Some "keyword"
      | Some Builtin ->
          Stream.set_pos stream stop;
          builtin_style
      | _ when identifier stream ~start:identifier_start ->
          if state.is_definition || state.last_token = Definition_keyword then (
            state.is_definition <- peek stream = 0x2e;
            if state.is_definition then variable else Some "def")
          else (
            state.leaving_expr <- true;
            variable)
      | _ ->
          advance stream;
          error)

let token_expression stream state leaving_expr code =
  let word, stop = lookup_word stream code in
  (match word with
  | Some Opener -> push state Block
  | Some Closer -> pop state
  | _ -> ());
  if
    code = 0x3a
    && peek_ahead stream 1 = 0x3a
    && match peek_ahead stream 2 with 0x3a | 0x24 -> false | _ -> true
  then (
    Stream.set_pos stream (Stream.pos stream + 2);
    state.tokenizer <- Annotation;
    token_annotation stream state)
  else if
    code = 0x3a && (not leaving_expr)
    && (prefixed_identifier stream || matches stream state symbol_operators)
  then builtin_style
  else if word = Some Membership && not (follows_call stream stop) then (
    Stream.set_pos stream stop;
    operator)
  else if operator_start code && matches stream state operators then operator
  else if digit code then (
    (* The float rule may match an empty string. Every numeric rule is
       attempted at the cursor left by the preceding one. *)
    List.iter (fun regexp -> ignore (matches stream state regexp)) number_rules;
    state.leaving_expr <- true;
    Some "number")
  else if eat stream 0x27 then (
    state.tokenizer <- Character;
    token_char stream state)
  else
    match string_delimiter stream state with
    | Some delimiter ->
        state.tokenizer <- String delimiter;
        token_string stream state delimiter
    | None ->
        if
          code = 0x40
          && (prefixed_identifier stream || matches stream state macro_operators)
        then Some "meta"
        else tokenize_word stream state word stop code

let token_base stream state =
  let code = peek stream in
  if code = 0x23 && peek_ahead stream 1 = 0x3d then (
    state.tokenizer <- Comment;
    token_comment stream state)
  else
    let leaving_expr = state.leaving_expr && not (Stream.sol stream) in
    state.leaving_expr <- false;
    match code with
    | 0x27 when leaving_expr ->
        scan_while stream (( = ) 0x27);
        operator
    | 0x2e -> token_dots stream
    | code when Stream.is_whitespace_code_unit code ->
        ignore (Stream.eat_space stream);
        None
    | 0x23 ->
        Stream.skip_to_end stream;
        comment
    | _ ->
        update_scopes state code;
        if state.nested_arrays > 0 && state.last_token = End && eat stream 0x3a
        then operator
        else if
          code = 0x65 && state.nested_arrays > 0
          && Stream.match_string stream end_word
        then Some "number"
        else token_expression stream state leaving_expr code

let token stream state =
  (* Drop the previous line even if the new line never needs regular expressions. *)
  (match state.cache with
  | Some cached when cached.text != Stream.string stream -> state.cache <- None
  | _ -> ());
  let style =
    match state.tokenizer with
    | Base -> token_base stream state
    | Comment -> token_comment stream state
    | Annotation -> token_annotation stream state
    | Character -> token_char stream state
    | String delimiter -> token_string stream state delimiter
  in
  let length = Stream.pos stream - Stream.start stream in
  if length > 0 && Option.is_some style then
    state.last_token <-
      (if length = 3 && Text.equal (Stream.current stream) end_word then End
       else if
         length >= 4 && length <= 9
         && List.exists (Text.equal (Stream.current stream)) definition_keywords
       then Definition_keyword
       else Other);
  style

let dedent = Mode.regexp {re|^(?:end\b|else|catch\b|elseif\b|finally)|re}
let indent_on_input = Mode.regexp {re|^\s*(?:end|else|catch|finally)\b$|re}

let indent state after ~unit_width =
  let reduce =
    Text.equal after end_index
    || Text.equal after end_generator
    || Mode.test dedent after
  in
  Some ((state.depth - Bool.to_int reduce) * unit_width)

let julia =
  Mode.Parser.create ~name:"julia" ~start_state ~copy_state ~indent
    ~language_data:
      (Mode.data ~line:"#" ~block:("#=", "=#")
         ~indent_on_input:(Mode.test indent_on_input)
         ~close_brackets:[ "("; "["; "{"; "\"" ]
         ~autocomplete:(keywords @ builtins) [])
    token
