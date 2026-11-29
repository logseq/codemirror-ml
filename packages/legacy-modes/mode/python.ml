(* Ported from @codemirror/legacy-modes at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text
module Regexp = Codemirror_regexp

type pattern = { regexp : Regexp.t; global : bool }

let pattern ?(flags = "") source =
  { regexp = Mode.regexp ~flags source; global = String.contains flags 'g' }

let regexp_cache = Stream.cache_key ()

let regexp_line stream =
  Stream.memoize_line regexp_cache
    (fun line -> Regexp.Utf16.of_code_units (Text.to_code_units line))
    stream

let matches ?(consume = true) rule stream =
  if not rule.global then
    Option.is_some (Mode.match_regexp ~consume rule.regexp stream)
  else
    (* String.match with [g] omits the match index. StringStream therefore
       accepts the first match anywhere and advances by its length alone. *)
    let pos = Stream.pos stream in
    let line = regexp_line stream in
    let length = Regexp.Utf16.length line in
    let start = if pos < 0 then max 0 (length + pos) else min pos length in
    match fst (Regexp.exec_suffix rule.regexp line ~start) with
    | None -> false
    | Some matched ->
        let { Regexp.start; stop } = Regexp.span matched in
        if consume then Stream.set_pos stream (pos + stop - start);
        true

type delimiter = { quote : int; width : int }

type tokenizer =
  | Base
  | String of delimiter * tokenizer
  | Format of delimiter * tokenizer
  | Expression of int * delimiter * tokenizer

type scope =
  | Python of int
  | Bracket of { close : int; offset : int; align : int option }

type last_token = Other | Declaration | Dot | Continuation | Decorator

type state = {
  mutable tokenizer : tokenizer;
  mutable scopes : scope list;
  mutable indent : int;
  mutable last_token : last_token;
  mutable beginning_of_line : bool;
  mutable lambda : bool;
  mutable dedent : bool;
  mutable error_token : bool;
  mutable cache_line : Text.t option;
  mutable digits_from : int;
  mutable digits_end : int;
  mutable brackets_from : int;
  mutable brackets_end : int;
}

let start_state _ =
  {
    tokenizer = Base;
    scopes = [ Python 0 ];
    indent = 0;
    last_token = Other;
    beginning_of_line = false;
    lambda = false;
    dedent = false;
    error_token = false;
    cache_line = None;
    digits_from = 0;
    digits_end = 0;
    brackets_from = 0;
    brackets_end = 0;
  }

let common_keywords =
  String.split_on_char ' '
    "as assert break class continue def del elif else except finally for from \
     global if import lambda pass raise return try while with yield in False \
     True"

let common_builtins =
  String.split_on_char ' '
    "abs all any bin bool bytearray callable chr classmethod compile complex \
     delattr dict dir divmod enumerate eval filter float format frozenset \
     getattr globals hasattr hash help hex id input int isinstance issubclass \
     iter len list locals map max memoryview min next object oct open ord pow \
     property range repr reversed round set setattr slice sorted staticmethod \
     str sum super tuple type vars zip __import__ NotImplemented Ellipsis \
     __debug__"

let py3_keywords =
  String.split_on_char ' '
    "nonlocal None aiter anext async await breakpoint match case"

let py2_builtins =
  String.split_on_char ' '
    "apply basestring buffer cmp coerce execfile file intern long raw_input \
     reduce reload unichr unicode xrange None"

let cython_keywords =
  String.split_on_char ' '
    "by cdef cimport cpdef ctypedef enum except extern gil include nogil \
     property public readonly struct union DEF IF ELIF ELSE"

let at text index = if index < Text.length text then Text.get text index else -1
let peek stream = at (Stream.string stream) (Stream.pos stream)
let is_digit n = n >= 48 && n <= 57
let is_alpha n = (n >= 65 && n <= 90) || (n >= 97 && n <= 122)
let is_word n = n = 95 || is_alpha n || is_digit n
let is_digit_or_separator n = n = 95 || is_digit n
let lower n = if n >= 65 && n <= 90 then n + 32 else n
let is_space = Stream.is_whitespace_code_unit
let is_line_break = function 10 | 13 | 0x2028 | 0x2029 -> true | _ -> false

let rec scan text predicate pos =
  let n = at text pos in
  if n >= 0 && predicate n then scan text predicate (pos + 1) else pos

let advance stream width = Stream.set_pos stream (Stream.pos stream + width)

let eat_code stream n =
  if peek stream = n then (
    advance stream 1;
    true)
  else false

let starts_with text pos literal =
  let width = String.length literal in
  let rec loop i =
    i = width
    || (Text.get text (pos + i) = Char.code literal.[i] && loop (i + 1))
  in
  pos + width <= Text.length text && loop 0

let is_text text literal =
  Text.length text = String.length literal && starts_with text 0 literal

let literal_words words =
  let buckets = Array.make 128 [] in
  List.iter
    (fun word ->
      let first = Char.code word.[0] in
      buckets.(first) <- word :: buckets.(first))
    words;
  fun stream ->
    let text = Stream.string stream and pos = Stream.pos stream in
    let first = at text pos in
    let rec find = function
      | [] -> false
      | word :: rest ->
          let width = String.length word in
          if starts_with text pos word && not (is_word (at text (pos + width)))
          then (
            advance stream width;
            true)
          else find rest
    in
    first >= 0 && first < Array.length buckets && find buckets.(first)

let word_rule words extra suffix =
  if extra = [] then literal_words (words @ suffix)
  else
    let alternatives = String.concat ")|(" (words @ extra @ suffix) in
    let rule = pattern ("^((" ^ alternatives ^ "))\\b") in
    matches ~consume:true rule

let word_operators = literal_words [ "and"; "or"; "not"; "is" ]
let self_word = literal_words [ "self"; "cls" ]

let default_identifiers py3 ~consume stream =
  let identifier_start n = n = 95 || is_alpha n || (py3 && n >= 0xa1) in
  if identifier_start (peek stream) then (
    if consume then
      Stream.set_pos stream
        (scan (Stream.string stream)
           (fun n -> is_digit n || identifier_start n)
           (Stream.pos stream + 1));
    true)
  else false

let default_operator stream =
  let text = Stream.string stream and pos = Stream.pos stream in
  let width =
    match at text pos with
    | 45 | 43 | 42 | 47 | 37 | 38 | 124 | 94 | 33 ->
        if at text (pos + 1) = 61 then 2 else 1
    | 60 | 62 | 61 ->
        scan text (function 60 | 62 | 61 -> true | _ -> false) (pos + 1) - pos
    | 126 | 64 -> 1
    | 46 when at text (pos + 1) = 46 && at text (pos + 2) = 46 -> 3
    | _ -> 0
  in
  advance stream width;
  width <> 0

let default_delimiter stream =
  match peek stream with
  | 40 | 41 | 91 | 93 | 123 | 125 | 64 | 44 | 58 | 96 | 61 | 59 | 46 | 92 ->
      advance stream 1;
      true
  | _ -> false

let exponent text ~insensitive digits pos =
  let marker = at text pos in
  if marker <> 101 && (marker <> 69 || not insensitive) then pos
  else
    let start = pos + 1 in
    let start = match at text start with 43 | 45 -> start + 1 | _ -> start in
    let stop = scan text digits start in
    if stop = start then pos else stop

let digit_prefix state text pos =
  if pos >= state.digits_from && pos < state.digits_end then state.digits_end
  else
    let stop = scan text is_digit_or_separator pos in
    state.digits_from <- pos;
    state.digits_end <- stop;
    stop

let consume_float state stream =
  let text = Stream.string stream in
  let first () =
    let dot = digit_prefix state text (Stream.pos stream) in
    if at text dot = 46 && is_digit (at text (dot + 1)) then (
      let stop = scan text is_digit (dot + 2) in
      Stream.set_pos stream (exponent text ~insensitive:true is_digit stop);
      true)
    else false
  in
  let second () =
    let pos = Stream.pos stream in
    let dot = digit_prefix state text pos in
    if dot > pos && at text dot = 46 then (
      Stream.set_pos stream (scan text is_digit (dot + 1));
      true)
    else false
  in
  let third () =
    let pos = Stream.pos stream in
    if at text pos = 46 && is_digit (at text (pos + 1)) then (
      Stream.set_pos stream (scan text is_digit (pos + 2));
      true)
    else false
  in
  (* The upstream rules are sequential, so several literals can be consumed
     in one token. Each rule examines the current cursor after earlier rules. *)
  let first = first () in
  let second = second () in
  let third = third () in
  first || second || third

let consume_integer state stream =
  let text = Stream.string stream in
  let base marker digit =
    let pos = Stream.pos stream in
    if at text pos = 48 && lower (at text (pos + 1)) = marker then
      let from = pos + 2 in
      let stop = scan text (fun n -> n = 95 || digit (lower n)) from in
      if stop = from then false
      else (
        Stream.set_pos stream stop;
        true)
    else false
  in
  let hexadecimal = base 120 (fun n -> is_digit n || (n >= 97 && n <= 102)) in
  let binary = base 98 (fun n -> n = 48 || n = 49) in
  let octal = base 111 (fun n -> n >= 48 && n <= 55) in
  let pos = Stream.pos stream in
  let first = at text pos in
  let decimal = first >= 49 && first <= 57 in
  if decimal then (
    Stream.set_pos stream
      (exponent text ~insensitive:false is_digit_or_separator
         (digit_prefix state text pos));
    ignore (eat_code stream 106 || eat_code stream 74));
  let pos = Stream.pos stream in
  let next = at text (pos + 1) in
  let zero = at text pos = 48 && not (is_digit next || lower next = 120) in
  if zero then advance stream 1;
  hexadecimal || binary || octal || decimal || zero

let number state stream =
  let first = peek stream in
  if first <> 46 && not (is_digit first) then false
  else if consume_float state stream then (
    ignore (eat_code stream 106 || eat_code stream 74);
    true)
  else if consume_integer state stream then (
    ignore (eat_code stream 108 || eat_code stream 76);
    true)
  else false

let open_string py3 stream =
  let text = Stream.string stream and pos = Stream.pos stream in
  let first = lower (at text pos) and second = lower (at text (pos + 1)) in
  let quote = function 34 | 39 -> true | _ -> false in
  let prefix =
    if quote first then 0
    else if
      (first = 114 || first = 117 || first = 98 || first = 102) && quote second
    then 1
    else if
      ((first = 98 && second = 114)
      ||
      if py3 then
        (first = 114 && (second = 98 || second = 102))
        || (first = 102 && second = 114)
      else first = 117 && second = 114)
      && quote (at text (pos + 2))
    then 2
    else -1
  in
  if prefix < 0 then None
  else
    let index = pos + prefix in
    let quote = at text index in
    let width =
      if at text (index + 1) = quote && at text (index + 2) = quote then 3
      else 1
    in
    advance stream (prefix + width);
    Some ({ quote; width }, first = 102 || (prefix = 2 && second = 102))

let consume_quote stream { quote; width } =
  let text = Stream.string stream and pos = Stream.pos stream in
  if
    at text pos = quote
    && (width = 1 || (at text (pos + 1) = quote && at text (pos + 2) = quote))
  then (
    advance stream width;
    true)
  else false

let pair stream n =
  let text = Stream.string stream and pos = Stream.pos stream in
  if at text pos = n && at text (pos + 1) = n then (
    advance stream 2;
    true)
  else false

let top state =
  match state.scopes with scope :: _ -> scope | [] -> assert false

let scope_offset = function Python offset | Bracket { offset; _ } -> offset

let push_python stream state =
  let rec at_python = function
    | Bracket _ :: rest -> at_python rest
    | Python offset :: _ as scopes ->
        Python (offset + Stream.indent_unit stream) :: scopes
    | [] -> assert false
  in
  state.scopes <- at_python state.scopes

let dedent stream state =
  let indented = Stream.indentation stream in
  let rec pop = function
    | Python offset :: (_ :: _ as rest) when offset > indented -> pop rest
    | scopes -> scopes
  in
  state.scopes <- pop state.scopes;
  scope_offset (top state) <> indented

let bracket_padding = function 91 | 123 | 40 -> true | n -> is_space n
let beyond_padding text stop = stop = Text.length text || at text stop = 35

let later_clause text pos =
  starts_with text pos "else:"
  || starts_with text pos "elif "
  || starts_with text pos "except "
  || starts_with text pos "finally:"

let is_closing_bracket = function 41 | 93 | 125 -> true | _ -> false

let indent_on_input =
  let rule = Mode.regexp {|^\s*([\}\]\)]|else:|elif |except |finally:)$|} in
  Mode.test rule

let language_data =
  Mode.data ~line:"#" ~indent_on_input
    ~close_brackets:[ "("; "["; "{"; "'"; "\""; "'''"; "\"\"\"" ]
    ~autocomplete:(common_keywords @ common_builtins @ [ "exec"; "print" ])
    []

let error = Some "error"
let string = Some "string"

let make ~py3 ~hanging_indent ~single_line_string_errors ~delimiters ~operators
    ~identifiers ~keywords ~builtins =
  let hanging unit_width = Option.value ~default:unit_width hanging_indent in
  let rec token_inner stream state ~in_format =
    if Stream.eat_space stream then None
    else if (not in_format) && peek stream = 35 then (
      Stream.set_pos stream
        (scan (Stream.string stream)
           (fun n -> not (is_line_break n))
           (Stream.pos stream + 1));
      Some "comment")
    else if number state stream then Some "number"
    else
      match open_string py3 stream with
      | Some (delimiter, format) ->
          let outer = state.tokenizer in
          state.tokenizer <-
            (if format then Format (delimiter, outer)
             else String (delimiter, outer));
          tokenize stream state
      | None ->
          if operators stream then Some "operator"
          else if delimiters stream then Some "punctuation"
          else if state.last_token = Dot && identifiers ~consume:true stream
          then Some "property"
          else if keywords stream || word_operators stream then Some "keyword"
          else if builtins stream then Some "builtin"
          else if self_word stream then Some "self"
          else if identifiers ~consume:true stream then
            if state.last_token = Declaration then Some "def"
            else Some "variable"
          else (
            ignore (Stream.next stream);
            if in_format then None else error)
  and token_string stream state ~format delimiter outer =
    if Stream.eol stream then
      if delimiter.width = 1 && single_line_string_errors then error
      else (
        if delimiter.width = 1 then state.tokenizer <- outer;
        string)
    else
      let ordinary = function
        | 34 | 39 | 92 -> false
        | (123 | 125) when format -> false
        | _ -> true
      in
      Stream.set_pos stream
        (scan (Stream.string stream) ordinary (Stream.pos stream));
      if eat_code stream 92 then (
        ignore (Stream.next stream);
        if delimiter.width = 1 && Stream.eol stream then string
        else token_string stream state ~format delimiter outer)
      else if consume_quote stream delimiter then (
        state.tokenizer <- outer;
        string)
      else if format && pair stream 123 then string
      else if format && peek stream = 123 then (
        state.tokenizer <- Expression (0, delimiter, outer);
        if Stream.pos stream > Stream.start stream then string
        else tokenize stream state)
      else if format && pair stream 125 then string
      else if format && eat_code stream 125 then error
      else (
        if not (Stream.eol stream) then advance stream 1;
        token_string stream state ~format delimiter outer)
  and tokenize stream state =
    match state.tokenizer with
    | String (delimiter, outer) ->
        token_string stream state ~format:false delimiter outer
    | Format (delimiter, outer) ->
        token_string stream state ~format:true delimiter outer
    | Expression (depth, delimiter, outer) ->
        let style = token_inner stream state ~in_format:true in
        (if style = Some "punctuation" then
           let current = Stream.current stream in
           if is_text current "{" then
             state.tokenizer <- Expression (depth + 1, delimiter, outer)
           else if is_text current "}" then
             state.tokenizer <-
               (if depth > 1 then Expression (depth - 1, delimiter, outer)
                else Format (delimiter, outer)));
        style
    | Base -> (
        let sol = Stream.sol stream && state.last_token <> Continuation in
        if sol then state.indent <- Stream.indentation stream;
        match top state with
        | Python scope_offset when sol ->
            if Stream.eat_space stream then (
              let line_offset = Stream.indentation stream in
              if line_offset > scope_offset then push_python stream state
              else if
                line_offset < scope_offset && dedent stream state
                && peek stream <> 35
              then state.error_token <- true;
              None)
            else
              let style = token_inner stream state ~in_format:false in
              if scope_offset > 0 && dedent stream state then
                Some (Option.value ~default:"null" style ^ " error")
              else style
        | _ -> token_inner stream state ~in_format:false)
  in
  let push_bracket stream state close =
    let text = Stream.string stream and pos = Stream.pos stream in
    let stop =
      if pos >= state.brackets_from && pos < state.brackets_end then
        state.brackets_end
      else
        let stop = scan text bracket_padding pos in
        state.brackets_from <- pos;
        state.brackets_end <- stop;
        stop
    in
    let align =
      if beyond_padding text stop then None else Some (Stream.column stream + 1)
    in
    let offset = state.indent + hanging (Stream.indent_unit stream) in
    state.scopes <- Bracket { close; offset; align } :: state.scopes
  in
  let token_lexer stream state =
    if Stream.sol stream then (
      state.beginning_of_line <- true;
      state.dedent <- false);
    let style = tokenize stream state in
    let current = Stream.current stream in
    if state.beginning_of_line && is_text current "@" then
      if identifiers ~consume:false stream then Some "meta"
      else if py3 then Some "operator"
      else error
    else
      let stop = scan current is_space 0 in
      if stop <> Text.length current then state.beginning_of_line <- false;
      let style =
        if
          (style = Some "variable" || style = Some "builtin")
          && state.last_token = Decorator
        then Some "meta"
        else style
      in
      if is_text current "pass" || is_text current "return" then
        state.dedent <- true;
      if is_text current "lambda" then state.lambda <- true;
      (if is_text current ":" && not state.lambda then
         match top state with
         | Python _ ->
             let text = Stream.string stream in
             if beyond_padding text (scan text is_space (Stream.pos stream))
             then push_python stream state
         | Bracket _ -> ());
      let bad_bracket =
        Text.length current = 1
        && (match style with
          | Some ("string" | "comment" | "string error" | "comment error") ->
              false
          | _ -> true)
        &&
        match Text.get current 0 with
        | 91 ->
            push_bracket stream state 93;
            false
        | 40 ->
            push_bracket stream state 41;
            false
        | 123 ->
            push_bracket stream state 125;
            false
        | close when is_closing_bracket close -> (
            match state.scopes with
            | Bracket scope :: rest when scope.close = close ->
                state.scopes <- rest;
                state.indent <-
                  scope.offset - hanging (Stream.indent_unit stream);
                false
            | _ -> true)
        | _ -> false
      in
      if bad_bracket then error
      else (
        (if state.dedent && Stream.eol stream then
           match state.scopes with
           | Python _ :: (_ :: _ as rest) -> state.scopes <- rest
           | _ -> ());
        style)
  in
  let token stream state =
    let line = Stream.string stream in
    (match state.cache_line with
    | Some cached when cached == line -> ()
    | _ ->
        state.cache_line <- Some line;
        state.digits_end <- 0;
        state.brackets_end <- 0);
    let add_error = state.error_token in
    state.error_token <- false;
    let style = token_lexer stream state in
    (match style with
    | None | Some "comment" -> ()
    | Some "meta" -> state.last_token <- Decorator
    | Some "def" -> state.last_token <- Declaration
    | Some ("keyword" | "punctuation") ->
        let current = Stream.current stream in
        state.last_token <-
          (if is_text current "." then Dot
           else if is_text current "\\" then Continuation
           else if is_text current "def" || is_text current "class" then
             Declaration
           else if is_text current "meta" then Decorator
           else Other)
    | Some _ -> state.last_token <- Other);
    if Stream.eol stream then (
      state.lambda <- false;
      state.cache_line <- None);
    if add_error then error
    else if style = Some "punctuation" then None
    else style
  in
  let indent state text ~unit_width =
    match state.tokenizer with
    | String _ | Format _ -> None
    | Expression _ -> Some 0
    | Base -> (
        match top state with
        | Python offset ->
            let closing = (not state.dedent) && later_clause text 0 in
            Some (offset - if closing then hanging unit_width else 0)
        | Bracket { close; offset; align } -> (
            let closing = at text 0 = close in
            match align with
            | Some column -> Some (column - if closing then 1 else 0)
            | None -> Some (offset - if closing then hanging unit_width else 0))
        )
  in
  Mode.Parser.create ~name:"python" ~language_data ~indent ~start_state
    ~copy_state:(fun state -> { state with cache_line = None })
    token

let configured ~cython ?(version = 3.) ?hanging_indent
    ?(single_line_string_errors = false) ?delimiters ?single_delimiters
    ?single_operators ?double_operators ?double_delimiters ?triple_delimiters
    ?operators ?identifiers ?(extra_keywords = []) ?(extra_builtins = []) () =
  let py3 = not (version <> 0. && version < 3.) in
  let hanging_indent =
    match hanging_indent with Some 0 -> None | value -> value
  in
  let delimiters =
    match (delimiters, single_delimiters) with
    | Some rule, _ | None, Some rule -> matches ~consume:true rule
    | None, None -> default_delimiter
  in
  let custom =
    List.filter_map Fun.id
      [
        single_operators; double_operators; double_delimiters; triple_delimiters;
      ]
  in
  let operators =
    let last =
      match operators with
      | None -> default_operator
      | Some rule -> matches ~consume:true rule
    in
    fun stream ->
      List.exists (fun rule -> matches rule stream) custom || last stream
  in
  let identifiers =
    match identifiers with
    | None -> default_identifiers py3
    | Some rule -> fun ~consume -> matches ~consume rule
  in
  let common_keywords =
    if cython then common_keywords @ cython_keywords else common_keywords
  in
  let keywords =
    word_rule common_keywords extra_keywords
      (if py3 then py3_keywords else [ "exec"; "print" ])
  in
  let builtins =
    word_rule common_builtins extra_builtins
      (if py3 then [ "ascii"; "bytes"; "exec"; "print" ] else py2_builtins)
  in
  make ~py3 ~hanging_indent ~single_line_string_errors ~delimiters ~operators
    ~identifiers ~keywords ~builtins

let mk_python = configured ~cython:false
let python = mk_python ()
let cython = configured ~cython:true ()
