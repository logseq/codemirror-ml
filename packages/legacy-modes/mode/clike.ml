(* Port of CodeMirror Legacy Modes 6.5.5 mode/clike.js.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others, MIT license. *)

module Stream = Mode.Stream
module Text = Mode.Text
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

type context_kind = Top | Statement | Delimiter of int
type previous_token = Style of string | Punctuation of int | New_statement

type context = {
  kind : context_kind;
  indented : int;
  column : int;
  alignment : bool option;
  info : Text.t option;
  parent : context option;
}

type dart_string = { quote : int; raw : bool; triple : bool }

type state = {
  mutable scanner : scanner;
  mutable context : context;
  mutable indented : int;
  mutable start_of_line : bool;
  mutable previous : previous_token option;
  mutable type_at_eol : bool;
  mutable ceylon_resume : bool option;
  mutable dart_resume : dart_string list;
}

and scanner =
  | Base
  | Quoted of int
  | Block_comment of int
  | Preprocessor
  | Raw_cpp of Text.t
  | Verbatim
  | Triple
  | Kotlin_string of bool
  | Ceylon_string of bool
  | Dart_string of dart_string
  | Dart_interpolation
  | Dart_identifier
  | Custom of (Stream.t -> state -> string option)

type tokenizer = Stream.t -> state -> string option
type hook_result = Continue | Token of string option
type char_hook = Stream.t -> state -> hook_result

let context_kind (context : context) = context.kind
let context_indentation (context : context) = context.indented
let context_column (context : context) = context.column
let context_alignment (context : context) = context.alignment
let context_token (context : context) = context.info
let parent_context (context : context) = context.parent
let state_context state = state.context
let state_indentation state = state.indented
let at_start_of_line state = state.start_of_line
let previous_token state = state.previous

let set_tokenizer state = function
  | None -> state.scanner <- Base
  | Some f -> state.scanner <- Custom f

let code = Char.code
let length = Text.length
let whitespace = Stream.is_whitespace_code_unit
let digit ch = ch >= code '0' && ch <= code '9'
let lower ch = if ch >= code 'A' && ch <= code 'Z' then ch + 32 else ch

let hex ch =
  digit ch
  ||
  let ch = lower ch in
  ch >= code 'a' && ch <= code 'f'

let binary ch = ch = code '0' || ch = code '1'

let word ch =
  digit ch
  || ch = code '_'
  ||
  let ch = lower ch in
  ch >= code 'a' && ch <= code 'z'

let annotation_char ch = word ch || ch = code '$'
let identifier_char ch = annotation_char ch || ch >= 0xa1

let one_of chars =
  let table = Array.make 128 false in
  String.iter (fun ch -> table.(code ch) <- true) chars;
  fun ch -> ch >= 0 && ch < Array.length table && table.(ch)

let punctuation = one_of "[]{}(),;:."
let operator = one_of "+-*&%=<>!?|/"
let number_start ch = digit ch || ch = code '.'
let quote ch = ch = code '"' || ch = code '\''
let line_break ch = ch = 10 || ch = 13 || ch = 0x2028 || ch = 0x2029

let unit_at text pos =
  if pos >= 0 && pos < length text then Text.get text pos else -1

let peek stream = unit_at (Stream.string stream) (Stream.pos stream)
let peek_next stream = unit_at (Stream.string stream) (Stream.pos stream + 1)
let advance stream count = Stream.set_pos stream (Stream.pos stream + count)

let next stream =
  let ch = peek stream in
  if ch >= 0 then advance stream 1;
  ch

let eat stream ch =
  if peek stream <> ch then false
  else (
    advance stream 1;
    true)

let rec skip_while stream predicate =
  let ch = peek stream in
  if ch >= 0 && predicate ch then (
    advance stream 1;
    skip_while stream predicate)

let ascii_at input start word =
  let len = String.length word in
  let rec loop i =
    i = len || (Text.get input (start + i) = code word.[i] && loop (i + 1))
  in
  start >= 0 && start <= length input - len && loop 0

let is_ascii text word =
  length text = String.length word && ascii_at text 0 word

let consume_ascii stream word =
  if ascii_at (Stream.string stream) (Stream.pos stream) word then (
    advance stream (String.length word);
    true)
  else false

module Words = Hashtbl.Make (struct
  type t = Text.t

  let equal = Text.equal

  let hash text =
    let hash = ref 0 in
    for i = 0 to length text - 1 do
      hash := ((!hash * 31) + Text.get text i) land 0x3fffffff
    done;
    !hash
end)

type vocabulary = { contains : Text.t -> bool; completions : string list }

let words entries =
  let table = Words.create (List.length entries) in
  let max_length = ref 0 in
  let completions =
    List.filter
      (fun entry ->
        let key = Mode.text entry in
        if Words.mem table key then false
        else (
          max_length := max !max_length (length key);
          Words.add table key ();
          true))
      entries
  in
  let max_length = !max_length in
  {
    contains = (fun key -> length key <= max_length && Words.mem table key);
    completions;
  }

let recognize contains = { contains; completions = [] }
let empty_words = recognize (fun _ -> false)
let word_list entries = words (String.split_on_char ' ' entries)

type numeric =
  | Default
  | Java_number
  | Kotlin_number
  | Ceylon_number
  | Dart_number
  | Regexp of Codemirror_regexp.t

type config = {
  name : string;
  statement_indent_unit : int option;
  dont_align_calls : bool;
  keywords : vocabulary;
  types : vocabulary;
  builtin : vocabulary;
  block_keywords : vocabulary;
  def_keywords : vocabulary;
  atoms : vocabulary;
  hooks : char_hook option array;
  extra_hooks : (int * char_hook) list;
  token_hook : Stream.t -> state -> string option -> hook_result;
  indent_hook : state -> context -> Text.t -> int -> int option;
  multi_line_strings : bool;
  indent_statements : bool;
  indent_switch : bool;
  namespace_separator : Text.t option;
  is_punctuation_char : int -> bool;
  number_start : int -> bool;
  number : numeric;
  is_operator_char : int -> bool;
  is_identifier_char : int -> bool;
  is_reserved_identifier : Text.t -> bool;
  type_first_definitions : bool;
  dont_indent_statements : Text.t -> bool;
  allman_indentation : bool;
  style_defs : bool;
  language_data : Mode.metadata;
}

let config ~name ?statement_indent_unit ?(dont_align_calls = false)
    ?(keywords = empty_words) ?(types = empty_words) ?(builtin = empty_words)
    ?(block_keywords = empty_words) ?(def_keywords = empty_words)
    ?(atoms = empty_words) ?(hooks = []) ?(token_hook = fun _ _ _ -> Continue)
    ?(indent_hook = fun _ _ _ _ -> None) ?(multi_line_strings = false)
    ?(indent_statements = true) ?(indent_switch = true) ?namespace_separator
    ?(is_punctuation_char = punctuation) ?(number_start = number_start) ?number
    ?(is_operator_char = operator) ?(is_identifier_char = identifier_char)
    ?(is_reserved_identifier = fun _ -> false) ?(type_first_definitions = false)
    ?(dont_indent_statements = fun _ -> false) ?(allman_indentation = false)
    ?(style_defs = true) ?(language_data = []) () =
  if Option.exists (fun text -> length text = 0) namespace_separator then
    invalid_arg "Clike.config: empty namespace separator";
  let ascii_hooks = Array.make 128 None in
  let extra_hooks =
    List.fold_left
      (fun extra (ch, hook) ->
        if ch < 0 || ch > 0xffff then
          invalid_arg "Clike.config: invalid hook key";
        if ch < Array.length ascii_hooks then (
          ascii_hooks.(ch) <- Some hook;
          extra)
        else (ch, hook) :: extra)
      [] hooks
  in
  {
    name;
    statement_indent_unit;
    dont_align_calls;
    keywords;
    types;
    builtin;
    block_keywords;
    def_keywords;
    atoms;
    hooks = ascii_hooks;
    extra_hooks;
    token_hook;
    indent_hook;
    multi_line_strings;
    indent_statements;
    indent_switch;
    namespace_separator;
    is_punctuation_char;
    number_start;
    number = (match number with None -> Default | Some re -> Regexp re);
    is_operator_char;
    is_identifier_char;
    is_reserved_identifier;
    type_first_definitions;
    dont_indent_statements;
    allman_indentation;
    style_defs;
    language_data;
  }

let with_underscore predicate ch = ch = code '_' || predicate ch

let prefixed_digits stream prefix digits =
  let text = Stream.string stream in
  let start = Stream.pos stream in
  if
    lower (unit_at text (start + 1)) = code prefix
    && peek stream = code '0'
    && digits (unit_at text (start + 2))
  then (
    advance stream 3;
    skip_while stream digits;
    true)
  else false

let exponent stream digits =
  let start = Stream.pos stream in
  if lower (peek stream) = code 'e' then (
    advance stream 1;
    if not (eat stream (code '+')) then ignore (eat stream (code '-'));
    if digits (peek stream) then skip_while stream digits
    else Stream.set_pos stream start)

let decimal stream ~integer ~fraction ~required_fraction ~exp =
  if integer (peek stream) then (
    skip_while stream integer;
    if
      peek stream = code '.'
      && ((not required_fraction) || fraction (peek_next stream))
    then (
      advance stream 1;
      skip_while stream fraction);
    exponent stream exp;
    true)
  else if peek stream = code '.' && fraction (peek_next stream) then (
    advance stream 1;
    skip_while stream fraction;
    exponent stream exp;
    true)
  else false

let numeric_suffix stream ~kotlin =
  match lower (peek stream) with
  | 0x75 ->
      advance stream 1;
      if kotlin && lower (peek stream) = code 'l' then advance stream 1
  | 0x6c ->
      advance stream 1;
      if (not kotlin) && lower (peek stream) = code 'l' then advance stream 1
  | 0x66 -> advance stream 1
  | _ -> ()

let ceylon_suffix =
  let suffix = one_of "kmgtpunf" in
  fun ch -> suffix (lower ch)

let scan_number kind stream =
  let digits_with_separator = with_underscore digit in
  match kind with
  | Regexp re -> Option.is_some (Mode.match_regexp re stream)
  | Ceylon_number ->
      (* The integer branch precedes the decimal branch, and the final branch
         matches the empty string. *)
      let ch = peek stream in
      if ch = code '#' && with_underscore hex (peek_next stream) then (
        advance stream 1;
        skip_while stream (with_underscore hex))
      else if ch = code '$' && with_underscore binary (peek_next stream) then (
        advance stream 1;
        skip_while stream (with_underscore binary))
      else if digits_with_separator ch then (
        skip_while stream digits_with_separator;
        if ceylon_suffix (peek stream) then advance stream 1);
      true
  | Dart_number ->
      prefixed_digits stream 'x' (with_underscore hex)
      || decimal stream ~integer:digits_with_separator
           ~fraction:digits_with_separator ~required_fraction:false
           ~exp:digits_with_separator
  | Default | Java_number | Kotlin_number ->
      let kotlin = kind = Kotlin_number in
      let integer, hex, binary =
        if kind = Default then (digit, hex, binary)
        else (digits_with_separator, with_underscore hex, with_underscore binary)
      in
      let found =
        prefixed_digits stream 'x' hex
        || prefixed_digits stream 'b' binary
        || decimal stream ~integer ~fraction:digit ~required_fraction:kotlin
             ~exp:integer
      in
      if found then numeric_suffix stream ~kotlin;
      found

let closing_delimiter = function
  | 0x7b -> Some (code '}')
  | 0x5b -> Some (code ']')
  | 0x28 -> Some (code ')')
  | _ -> None

let parent ctx = Option.value ctx.parent ~default:ctx

let push state column kind info =
  let current = state.context in
  let indented =
    match (current.kind, kind) with
    | Statement, Delimiter _ -> current.indented
    | _ -> state.indented
  in
  state.context <-
    { kind; indented; column; alignment = None; info; parent = Some current }

let pop state =
  let ctx = state.context in
  (match ctx.kind with
  | Delimiter _ -> state.indented <- ctx.indented
  | _ -> ());
  state.context <- parent ctx

let rec pop_statements state =
  if state.context.kind = Statement then (
    pop state;
    pop_statements state)

let has_info ctx word = Option.exists (fun info -> is_ascii info word) ctx.info

let rec is_top_scope ctx =
  match ctx.kind with
  | Top -> true
  | Delimiter 0x7d when not (has_info (parent ctx) "namespace") -> false
  | Statement | Delimiter _ -> is_top_scope (parent ctx)

let rec before_space input offset =
  if offset >= 0 && whitespace (Text.get input offset) then
    before_space input (offset - 1)
  else offset

let type_before stream state pos =
  match state.previous with
  | Some (Style ("variable" | "type")) -> true
  | _ ->
      let input = Stream.string stream in
      let last = before_space input (pos - 1) in
      let preceding idx =
        let ch = unit_at input idx in
        ch >= 0 && not (whitespace ch)
      in
      unit_at input (pos - 1) = code '*'
      || (match unit_at input last with
        | 0x2a | 0x5d -> preceding (last - 1)
        | 0x3e ->
            let ch = unit_at input (last - 1) in
            ch <> code '-' && ch <> code ' ' && preceding (last - 2)
        | _ -> false)
      || (state.type_at_eol && Stream.column stream = Stream.indentation stream)

let maybe_eol config stream state =
  if
    config.type_first_definitions && Stream.eol stream
    && is_top_scope state.context
  then state.type_at_eol <- type_before stream state (Stream.pos stream)

let starts_comment stream =
  peek stream = code '/'
  &&
  let ch = peek_next stream in
  ch = code '/' || ch = code '*'

let scan_preprocessor stream state =
  let rec scan () =
    let ch = peek stream in
    if ch < 0 || starts_comment stream then state.scanner <- Base
    else if
      ch = code '\\' && Stream.pos stream + 1 = length (Stream.string stream)
    then (
      advance stream 1;
      state.scanner <- Preprocessor)
    else (
      advance stream 1;
      scan ())
  in
  if state.start_of_line then (
    scan ();
    Some "meta")
  else None

let scan_quoted stream state quote multiline =
  let rec scan escaped =
    let ch = next stream in
    if ch = quote && not escaped then state.scanner <- Base
    else if ch < 0 then (
      if not (escaped || multiline) then state.scanner <- Base)
    else scan ((not escaped) && ch = code '\\')
  in
  scan false;
  Some "string"

let scan_comment stream state depth =
  let rec scan depth =
    match next stream with
    | -1 -> state.scanner <- Block_comment depth
    | 0x2a when eat stream (code '/') ->
        if depth <= 1 then state.scanner <- Base else scan (depth - 1)
    | 0x2f when depth > 0 && eat stream (code '*') -> scan (depth + 1)
    | _ -> scan depth
  in
  scan depth;
  Some "comment"

let scan_cpp_raw stream state delimiter =
  let input = Stream.string stream in
  let close_at pos =
    let rec equal i =
      i = length delimiter
      || (unit_at input (pos + i) = Text.get delimiter i && equal (i + 1))
    in
    unit_at input (pos + length delimiter) = code '"' && equal 0
  in
  let rec scan () =
    let ch = next stream in
    if ch = code ')' && close_at (Stream.pos stream) then (
      advance stream (length delimiter + 1);
      state.scanner <- Base)
    else if line_break ch then Stream.skip_to_end stream
    else if ch >= 0 then scan ()
  in
  scan ();
  Some "string"

let scan_verbatim stream state =
  let rec scan () =
    match next stream with
    | -1 -> ()
    | 0x22 when not (eat stream (code '"')) -> state.scanner <- Base
    | _ -> scan ()
  in
  scan ();
  Some "string"

let scan_triple stream state =
  let rec scan escaped =
    if (not escaped) && consume_ascii stream "\"\"\"" then state.scanner <- Base
    else if not (Stream.eol stream) then
      scan (next stream = code '\\' && not escaped)
  in
  scan false;
  Some "string"

let scan_kotlin stream state triple =
  let ending = if triple then "\"\"\"" else "\"" in
  let rec scan escaped =
    if (not escaped) && consume_ascii stream ending then state.scanner <- Base
    else if Stream.eol stream then (if not triple then state.scanner <- Base)
    else
      let ch = next stream in
      if (not escaped) && ch = code '$' && eat stream (code '{') then
        (* skipTo leaves the cursor unchanged when the delimiter is absent. *)
        ignore (Stream.skip_to stream (Text.from_code_point (code '}')));
      scan ((not escaped) && ch = code '\\' && not triple)
  in
  scan false;
  Some "string"

let scan_ceylon stream state triple =
  let rec scan escaped =
    if
      (not escaped)
      && eat stream (code '"')
      && ((not triple) || consume_ascii stream "\"\"")
    then state.scanner <- Base
    else if (not escaped) && consume_ascii stream "``" then (
      state.ceylon_resume <- Some triple;
      state.scanner <- Base)
    else if not (Stream.eol stream) then
      scan (next stream = code '\\' && (not triple) && not escaped)
  in
  scan false;
  Some "string"

let resume_dart state =
  match state.dart_resume with
  | [] -> state.scanner <- Base
  | head :: tail ->
      state.dart_resume <- tail;
      state.scanner <- Dart_string head

let scan_dart stream state ({ quote; raw; triple } as string) =
  let rec scan escaped =
    if Stream.eol stream then ()
    else if (not raw) && (not escaped) && peek stream = code '$' then (
      state.dart_resume <- string :: state.dart_resume;
      state.scanner <- Dart_interpolation)
    else
      let ch = next stream in
      let closes =
        ch = quote && (not escaped)
        && ((not triple)
           || peek stream = quote
              && peek_next stream = quote
              &&
              (advance stream 2;
               true))
      in
      if closes then state.scanner <- Base
      else scan ((not raw) && (not escaped) && ch = code '\\')
  in
  scan false;
  Some "string"

let style name = (Some name, None, false)

let base_token config stream state =
  let ch = next stream in
  let hook =
    if ch >= 0 && ch < Array.length config.hooks then config.hooks.(ch)
    else List.assoc_opt ch config.extra_hooks
  in
  match match hook with Some hook -> hook stream state | None -> Continue with
  | Token result -> (result, None, false)
  | Continue ->
      if quote ch then (
        state.scanner <- Quoted ch;
        (scan_quoted stream state ch config.multi_line_strings, None, false))
      else
        let number =
          ch >= 0 && config.number_start ch
          &&
          (Stream.back_up stream 1;
           if scan_number config.number stream then true
           else (
             ignore (next stream);
             false))
        in
        if number then style "number"
        else if ch >= 0 && config.is_punctuation_char ch then
          (None, Some (Punctuation ch), false)
        else if ch = code '/' && eat stream (code '*') then
          (scan_comment stream state 0, None, false)
        else if ch = code '/' && eat stream (code '/') then (
          Stream.skip_to_end stream;
          style "comment")
        else if ch >= 0 && config.is_operator_char ch then (
          skip_while stream (fun ch ->
              (not (starts_comment stream)) && config.is_operator_char ch);
          style "operator")
        else (
          skip_while stream config.is_identifier_char;
          let rec qualify separator =
            if Stream.match_string stream separator then (
              skip_while stream config.is_identifier_char;
              qualify separator)
          in
          Option.iter qualify config.namespace_separator;
          let current = Stream.current stream in
          let block () =
            if config.block_keywords.contains current then Some New_statement
            else None
          in
          if config.keywords.contains current then
            (Some "keyword", block (), config.def_keywords.contains current)
          else if config.types.contains current then style "type"
          else if
            config.builtin.contains current
            || config.is_reserved_identifier current
          then (Some "builtin", block (), false)
          else if config.atoms.contains current then style "atom"
          else style "variable")

let scan config stream state =
  match state.scanner with
  | Base -> base_token config stream state
  | scanner ->
      let result =
        match scanner with
        | Base -> assert false
        | Quoted ch -> scan_quoted stream state ch config.multi_line_strings
        | Block_comment depth -> scan_comment stream state depth
        | Preprocessor -> scan_preprocessor stream state
        | Raw_cpp delimiter -> scan_cpp_raw stream state delimiter
        | Verbatim -> scan_verbatim stream state
        | Triple -> scan_triple stream state
        | Kotlin_string triple -> scan_kotlin stream state triple
        | Ceylon_string triple -> scan_ceylon stream state triple
        | Dart_string string -> scan_dart stream state string
        | Dart_interpolation ->
            ignore (eat stream (code '$'));
            state.scanner <-
              (if eat stream (code '{') then Base else Dart_identifier);
            None
        | Dart_identifier ->
            skip_while stream word;
            resume_dart state;
            Some "variable"
        | Custom tokenizer -> tokenizer stream state
      in
      (result, None, false)

let rec after_space text offset =
  if whitespace (unit_at text offset) then after_space text (offset + 1)
  else offset

let comma_ends_line stream =
  let text = Stream.string stream in
  let offset = after_space text (Stream.pos stream) in
  if offset = length text then true
  else if ascii_at text offset "//" then
    let rec at_end i =
      i = length text || ((not (line_break (Text.get text i))) && at_end (i + 1))
    in
    at_end (offset + 2)
  else false

let update_context config stream state ctx punctuation =
  match punctuation with
  | Some (Punctuation (0x3b | 0x3a)) -> pop_statements state
  | Some (Punctuation 0x2c) when comma_ends_line stream -> pop_statements state
  | Some (Punctuation 0x7d) ->
      pop_statements state;
      if state.context.kind = Delimiter 0x7d then pop state;
      pop_statements state
  | Some (Punctuation ch) when closing_delimiter ch <> None ->
      Option.iter
        (fun closer ->
          push state (Stream.column stream) (Delimiter closer) None)
        (closing_delimiter ch)
  | Some (Punctuation ch) when ctx.kind = Delimiter ch -> pop state
  | _
    when config.indent_statements
         && (ctx.kind = Top || ctx.kind = Delimiter 0x7d
            || (ctx.kind = Statement && punctuation = Some New_statement)) ->
      push state (Stream.column stream) Statement
        (Some (Text.compact (Stream.current stream)))
  | _ -> ()

let start_state unit_width =
  {
    scanner = Base;
    context =
      {
        kind = Top;
        indented = -unit_width;
        column = 0;
        alignment = Some false;
        info = None;
        parent = None;
      };
    indented = 0;
    start_of_line = true;
    previous = None;
    type_at_eol = false;
    ceylon_resume = None;
    dart_resume = [];
  }

let copy_state state = { state with scanner = state.scanner }

let token config stream state =
  if Stream.sol stream then (
    if state.context.alignment = None then
      state.context <- { state.context with alignment = Some false };
    state.indented <- Stream.indentation stream;
    state.start_of_line <- true);
  if Stream.eat_space stream then (
    maybe_eol config stream state;
    None)
  else
    let ctx = state.context in
    let result, punctuation, is_def_keyword = scan config stream state in
    match result with
    | Some ("comment" | "meta") -> result
    | _ ->
        if ctx.alignment = None && state.context == ctx then
          state.context <- { ctx with alignment = Some true };
        update_context config stream state ctx punctuation;
        let result =
          if
            result = Some "variable"
            && (state.previous = Some (Style "def")
               || config.type_first_definitions
                  && type_before stream state (Stream.start stream)
                  && is_top_scope state.context
                  && unit_at (Stream.string stream)
                       (after_space (Stream.string stream) (Stream.pos stream))
                     = code '(')
          then Some "def"
          else result
        in
        let result =
          match config.token_hook stream state result with
          | Continue -> result
          | Token result -> result
        in
        let result =
          if result = Some "def" && not config.style_defs then Some "variable"
          else result
        in
        state.start_of_line <- false;
        state.previous <-
          (if is_def_keyword then Some (Style "def")
           else
             match result with
             | Some "" | None -> punctuation
             | Some s -> Some (Style s));
        maybe_eol config stream state;
        result

let case_or_default text =
  (ascii_at text 0 "case" && not (word (unit_at text 4)))
  || (ascii_at text 0 "default" && not (word (unit_at text 7)))

let indent config state after ~unit_width =
  if state.scanner <> Base || (state.type_at_eol && is_top_scope state.context)
  then None
  else
    let first = unit_at after 0 in
    let closing = state.context.kind = Delimiter first in
    let initial =
      if state.context.kind = Statement && first = code '}' then
        parent state.context
      else state.context
    in
    let rec skip ctx =
      if
        ctx.kind = Statement
        && Option.exists config.dont_indent_statements ctx.info
      then skip (parent ctx)
      else ctx
    in
    let ctx = skip initial in
    match config.indent_hook state ctx after unit_width with
    | Some _ as result -> result
    | None ->
        let statement_width =
          match config.statement_indent_unit with
          | Some width when width <> 0 -> width
          | _ -> unit_width
        in
        let rec allman ctx =
          match ctx.kind with
          | Top | Delimiter 0x7d -> ctx.indented
          | _ -> allman (parent ctx)
        in
        let indent =
          if config.allman_indentation && (first = code '{' || first = code '(')
          then allman ctx
          else if ctx.kind = Statement then
            ctx.indented + if first = code '{' then 0 else statement_width
          else if
            ctx.alignment = Some true
            && ((not config.dont_align_calls) || ctx.kind <> Delimiter 0x29)
          then ctx.column + if closing then 0 else 1
          else if ctx.kind = Delimiter 0x29 && not closing then
            ctx.indented + statement_width
          else
            let switch =
              Option.exists (fun prev -> has_info prev "switch") ctx.parent
            in
            ctx.indented
            + (if closing then 0 else unit_width)
            +
            if (not closing) && switch && not (case_or_default after) then
              unit_width
            else 0
        in
        Some indent

let switch_input = Mode.regexp {|^\s*(?:case .*?:|default:|\{\}?|\})$|}
let brace_input = Mode.regexp {|^\s*[{}]$|}

let clike config =
  let autocomplete =
    config.keywords.completions @ config.types.completions
    @ config.builtin.completions @ config.atoms.completions
  in
  let default =
    Mode.data ~line:"//" ~block:("/*", "*/") ~autocomplete
      ~indent_on_input:
        (Mode.test (if config.indent_switch then switch_input else brace_input))
      []
  in
  let overridden (Data.Value (key, _)) =
    List.exists
      (fun (Data.Value (other, _)) -> Key.id key = Key.id other)
      config.language_data
  in
  let language_data =
    config.language_data
    @ List.filter (fun entry -> not (overridden entry)) default
  in
  Mode.Parser.create ~name:config.name ~start_state ~copy_state
    ~indent:(indent config) ~language_data (token config)

let hook ch callback = (code ch, callback)
let handled style = Token style

let annotate predicate stream _ =
  skip_while stream predicate;
  handled (Some "meta")

let annotation = annotate annotation_char

let cpp_directive stream state =
  if state.start_of_line then handled (scan_preprocessor stream state)
  else Continue

let cpp_pointer _ state =
  if state.previous = Some (Style "type") then handled (Some "type")
  else Continue

let lowercase_changes ch =
  if ch <= 0x7f then ch >= code 'A' && ch <= code 'Z'
  else
    let original = Text.from_code_point ch in
    not (Text.equal original (Codemirror_unicode.Case.to_lowercase original))

let c_reserved token =
  let ch = unit_at token 1 in
  unit_at token 0 = code '_'
  && (ch = code '_' || (ch >= 0 && lowercase_changes ch))

let basic_c_types =
  word_list "int long char short double float unsigned signed void bool"

let basic_objc_types = word_list "SEL instancetype id Class Protocol BOOL"

let c_type token =
  let len = length token in
  basic_c_types.contains token
  || len >= 3
     && ascii_at token (len - 2) "_t"
     && not (line_break (Text.get token (len - 3)))

let objc_type token = c_type token || basic_objc_types.contains token
let cpp_literal_char = one_of ".'"

let cpp_literal stream _ =
  skip_while stream (fun ch -> word ch || cpp_literal_char ch);
  handled (Some "number")

let cpp_string stream state =
  Stream.back_up stream 1;
  let raw_prefix =
    consume_ascii stream "R" || consume_ascii stream "u8R"
    || consume_ascii stream "uR" || consume_ascii stream "UR"
    || consume_ascii stream "LR"
  in
  if raw_prefix then (
    let input = Stream.string stream in
    let start = Stream.pos stream + 1 in
    let rec delimiter_end pos =
      let ch = unit_at input pos in
      if ch = code '(' then Some pos
      else if
        ch < 0
        || pos - start = 16
        || whitespace ch
        || ch = code '\\'
        || ch = code ')'
      then None
      else delimiter_end (pos + 1)
    in
    match if peek stream = code '"' then delimiter_end start else None with
    | None -> Continue
    | Some stop ->
        let delimiter = Text.compact (Text.sub input start (stop - start)) in
        Stream.set_pos stream (stop + 1);
        state.scanner <- Raw_cpp delimiter;
        handled (scan_cpp_raw stream state delimiter))
  else if
    consume_ascii stream "u8" || consume_ascii stream "u"
    || consume_ascii stream "U" || consume_ascii stream "L"
  then if quote (peek stream) then handled (Some "string") else Continue
  else (
    ignore (next stream);
    Continue)

let cpp_constructor token =
  let rec word_start pos =
    if word (unit_at token (pos - 1)) then word_start (pos - 1) else pos
  in
  let finish = length token in
  let name = word_start finish in
  let sep = name - if unit_at token (name - 1) = code '~' then 3 else 2 in
  if name = finish || not (ascii_at token sep "::") then false
  else
    let namespace = word_start sep in
    let rec equal i =
      i = finish - name
      || Text.get token (namespace + i) = Text.get token (name + i)
         && equal (i + 1)
    in
    sep - namespace = finish - name && equal 0

let cpp_token stream state style =
  if
    style = Some "variable"
    && peek stream = code '('
    && (match state.previous with
      | None | Some (Punctuation (0x3b | 0x7d)) -> true
      | _ -> false)
    && cpp_constructor (Stream.current stream)
  then handled (Some "def")
  else Continue

let c_hooks = [ hook '#' cpp_directive; hook '*' cpp_pointer ]

let cpp_hooks =
  List.map (fun ch -> hook ch cpp_string) [ 'u'; 'U'; 'L'; 'R' ]
  @ List.init 10 (fun i -> (code '0' + i, cpp_literal))
  @ c_hooks

let triple_hook ~at_eol stream state =
  let remaining = length (Stream.string stream) - Stream.pos stream in
  if ((not at_eol) || remaining = 2) && consume_ascii stream "\"\"" then (
    state.scanner <- Triple;
    handled (scan_triple stream state))
  else Continue

let java_annotation stream state =
  if ascii_at (Stream.string stream) (Stream.pos stream) "interface" then
    Continue
  else annotation stream state

let csharp_annotation stream state =
  if eat stream (code '"') then (
    state.scanner <- Verbatim;
    handled (scan_verbatim stream state))
  else annotation stream state

let char_or_atom char_style stream _ =
  let text = Stream.string stream in
  let start = Stream.pos stream in
  let first = unit_at text start in
  let rec escaped_end pos =
    let ch = unit_at text pos in
    if ch < 0 || whitespace ch || ch = code '\'' then pos
    else escaped_end (pos + 1)
  in
  let pos =
    if first = code '\\' then
      let stop = escaped_end (start + 1) in
      if stop > start + 1 then stop else -1
    else if first >= 0 && first <> code '\'' then start + 1
    else -1
  in
  if unit_at text pos = code '\'' then (
    Stream.set_pos stream (pos + 1);
    handled (Some char_style))
  else (
    skip_while stream identifier_char;
    handled (Some "atom"))

let scala_arrow stream state =
  let ctx = state.context in
  if
    ctx.kind = Delimiter 0x7d && ctx.alignment = Some true
    && eat stream (code '>')
  then (
    state.context <- { ctx with alignment = None };
    handled (Some "operator"))
  else Continue

let nested_comment stream state =
  if eat stream (code '*') then handled (scan_comment stream state 1)
  else Continue

let has_brace_context state = state.context.kind = Delimiter 0x7d

let kotlin_star _ state =
  handled
    (Some
       (if state.previous = Some (Punctuation 0x2e) then "variable"
        else "operator"))

let kotlin_quote stream state =
  let triple = consume_ascii stream "\"\"" in
  state.scanner <- Kotlin_string triple;
  handled (scan_kotlin stream state triple)

let kotlin_indent state (ctx : context) after unit_width =
  let first = unit_at after 0 in
  let after_closer =
    match state.previous with
    | Some (Punctuation (0x7d | 0x29)) -> true
    | _ -> false
  in
  if after_closer && length after = 0 then Some state.indented
  else if
    state.previous = Some (Style "operator")
    && (not (is_ascii after "}"))
    && not (has_brace_context state)
    || (state.previous = Some (Style "variable") || after_closer)
       && first = code '.'
  then Some ((2 * unit_width) + ctx.indented)
  else if ctx.alignment = Some true && ctx.kind = Delimiter 0x7d then
    Some
      (ctx.indented
      + if state.context.kind = Delimiter first then 0 else unit_width)
  else None

let uppercase_changes ch =
  (* Titlecase units have both an uppercase and a lowercase mapping. *)
  ch = 0x01c5 || ch = 0x01c8 || ch = 0x01cb || ch = 0x01f2
  || (ch >= 0x1f88 && ch <= 0x1faf && ch land 0xf >= 8)
  || ch = 0x1fbc || ch = 0x1fcc || ch = 0x1ffc

let ceylon_type token =
  let ch = unit_at token 0 in
  ch >= 0 && (not (uppercase_changes ch)) && lowercase_changes ch

let ceylon_quote stream state =
  let triple = consume_ascii stream "\"\"" in
  state.scanner <- Ceylon_string triple;
  handled (scan_ceylon stream state triple)

let ceylon_backtick stream state =
  match state.ceylon_resume with
  | Some triple when eat stream (code '`') ->
      state.scanner <- Ceylon_string triple;
      state.ceylon_resume <- None;
      handled (scan_ceylon stream state triple)
  | _ -> Continue

let ceylon_token _ state style =
  if
    state.previous = Some (Punctuation 0x2e)
    && (style = Some "variable" || style = Some "type")
  then handled (Some "variableName.special")
  else Continue

let dart_annotation = annotate (fun ch -> annotation_char ch || ch = code '.')

let dart_quote quote ~raw stream state =
  let doubled = eat stream quote in
  let triple = doubled && eat stream quote in
  if doubled && not triple then handled (Some "string")
  else
    let string = { quote; raw; triple } in
    state.scanner <- Dart_string string;
    handled (scan_dart stream state string)

let dart_raw stream state =
  if quote (peek stream) then dart_quote (next stream) ~raw:true stream state
  else Continue

let dart_brace _ state =
  match state.dart_resume with
  | [] -> Continue
  | _ ->
      resume_dart state;
      handled None

let dart_token stream _ style =
  if style <> Some "variable" then Continue
  else
    let token = Stream.current stream in
    let rec prefix i =
      match unit_at token i with 0x5f | 0x24 -> prefix (i + 1) | ch -> (i, ch)
    in
    let pos, ch = prefix 0 in
    let rec suffix i =
      i = length token || (annotation_char (Text.get token i) && suffix (i + 1))
    in
    if ch >= code 'A' && ch <= code 'Z' && suffix (pos + 1) then
      handled (Some "type")
    else Continue

let triple_brackets =
  Mode.data ~close_brackets:[ "("; "["; "{"; "'"; "\""; "\"\"\"" ] []

let c =
  clike
    (config ~name:"c"
       ~keywords:
         (word_list
            "auto if break case register continue return default do sizeof \
             static else struct switch extern typedef union for goto while \
             enum const volatile inline restrict asm fortran")
       ~block_keywords:
         (word_list "case do else for if switch while struct enum union")
       ~def_keywords:(word_list "struct enum union")
       ~atoms:(word_list "NULL true false")
       ~types:(recognize c_type) ~type_first_definitions:true
       ~is_reserved_identifier:c_reserved ~hooks:c_hooks ())

let cpp =
  clike
    (config ~name:"cpp"
       ~keywords:
         (word_list
            "auto if break case register continue return default do sizeof \
             static else struct switch extern typedef union for goto while \
             enum const volatile inline restrict asm fortran alignas alignof \
             and and_eq audit axiom bitand bitor catch class compl concept \
             constexpr const_cast decltype delete dynamic_cast explicit export \
             final friend import module mutable namespace new noexcept not \
             not_eq operator or or_eq override private protected public \
             reinterpret_cast requires static_assert static_cast template this \
             thread_local throw try typeid typename using virtual xor xor_eq")
       ~block_keywords:
         (word_list
            "case do else for if switch while struct enum union class try catch")
       ~def_keywords:(word_list "struct enum union class namespace")
       ~atoms:(word_list "true false NULL nullptr")
       ~types:(recognize c_type) ~type_first_definitions:true
       ~is_reserved_identifier:c_reserved
       ~dont_indent_statements:(fun token -> is_ascii token "template")
       ~is_identifier_char:(fun ch -> identifier_char ch || ch = code '~')
       ~hooks:cpp_hooks ~token_hook:cpp_token
       ~namespace_separator:(Mode.text "::") ())

let java =
  let config =
    config ~name:"java"
      ~keywords:
        (word_list
           "abstract assert break case catch class const continue default do \
            else enum extends final finally for goto if implements import \
            instanceof interface native new package private protected public \
            return static strictfp super switch synchronized this throw throws \
            transient try volatile while @interface")
      ~types:
        (word_list
           "var byte short int long float double boolean char void Boolean \
            Byte Character Double Float Integer Long Number Object Short \
            String StringBuffer StringBuilder Void")
      ~block_keywords:
        (word_list "catch class do else finally for if switch try while")
      ~def_keywords:(word_list "class interface enum @interface")
      ~atoms:(word_list "true false null")
      ~type_first_definitions:true
      ~hooks:[ hook '@' java_annotation; hook '"' (triple_hook ~at_eol:true) ]
      ()
  in
  clike { config with number = Java_number }

let csharp =
  clike
    (config ~name:"csharp"
       ~keywords:
         (word_list
            "abstract as async await base break case catch checked class const \
             continue default delegate do else enum event explicit extern \
             finally fixed for foreach goto if implicit in init interface \
             internal is lock namespace new operator out override params \
             private protected public readonly record ref required return \
             sealed sizeof stackalloc static struct switch this throw try \
             typeof unchecked unsafe using virtual void volatile while add \
             alias ascending descending dynamic from get global group into \
             join let orderby partial remove select set value var yield")
       ~types:
         (word_list
            "Action Boolean Byte Char DateTime DateTimeOffset Decimal Double \
             Func Guid Int16 Int32 Int64 Object SByte Single String Task \
             TimeSpan UInt16 UInt32 UInt64 bool byte char decimal double short \
             int long object sbyte float string ushort uint ulong")
       ~block_keywords:
         (word_list
            "catch class do else finally for foreach if struct switch try while")
       ~def_keywords:(word_list "class interface namespace record struct var")
       ~atoms:(word_list "true false null")
       ~type_first_definitions:true
       ~hooks:[ hook '@' csharp_annotation ]
       ())

let scala =
  clike
    (config ~name:"scala"
       ~keywords:
         (word_list
            "abstract case catch class def do else extends final finally for \
             forSome if implicit import lazy match new null object override \
             package private protected return sealed super this throw trait \
             try type val var while with yield _ assert assume require print \
             println printf readLine readBoolean readByte readShort readChar \
             readInt readLong readFloat readDouble")
       ~types:
         (word_list
            "AnyVal App Application Array BufferedIterator BigDecimal BigInt \
             Char Console Either Enumeration Equiv Error Exception Fractional \
             Function IndexedSeq Int Integral Iterable Iterator List Map \
             Numeric Nil NotNull Option Ordered Ordering PartialFunction \
             PartialOrdering Product Proxy Range Responder Seq Serializable \
             Set Specializable Stream StringBuilder StringContext Symbol \
             Throwable Traversable TraversableOnce Tuple Unit Vector Boolean \
             Byte Character CharSequence Class ClassLoader Cloneable \
             Comparable Compiler Double Float Integer Long Math Number Object \
             Package Pair Process Runtime Runnable SecurityManager Short \
             StackTraceElement StrictMath String StringBuffer System Thread \
             ThreadGroup ThreadLocal Triple Void")
       ~block_keywords:
         (word_list
            "catch class enum do else finally for forSome if match switch try \
             while")
       ~def_keywords:
         (word_list "class enum def object package trait type val var")
       ~atoms:(word_list "true false null")
       ~multi_line_strings:true ~indent_statements:false ~indent_switch:false
       ~is_operator_char:(one_of "+-*&%=<>!?|/#:@")
       ~hooks:
         [
           hook '@' annotation;
           hook '"' (triple_hook ~at_eol:false);
           hook '\'' (char_or_atom "character");
           hook '=' scala_arrow;
           hook '/' nested_comment;
         ]
       ~language_data:triple_brackets ())

(* Upstream spells the switch option intendSwitch, leaving the default enabled. *)
let kotlin =
  let config =
    config ~name:"kotlin"
      ~keywords:
        (word_list
           "package as typealias class interface this super val operator var \
            fun for is in This throw return annotation break continue object \
            if else while do try when !in !is as? file import where by get set \
            abstract enum open inner override private public internal \
            protected catch finally out final vararg reified dynamic companion \
            constructor init sealed field property receiver param sparam \
            lateinit data inline noinline tailrec external crossinline const \
            infix suspend actual expect setparam")
      ~types:
        (word_list
           "Boolean Byte Character CharSequence Class ClassLoader Cloneable \
            Comparable Compiler Double Exception Float Integer Long Math \
            Number Object Package Pair Process Runtime Runnable \
            SecurityManager Short StackTraceElement StrictMath String \
            StringBuffer System Thread ThreadGroup ThreadLocal Throwable \
            Triple Void Annotation Any BooleanArray ByteArray Char CharArray \
            DeprecationLevel DoubleArray Enum FloatArray Function Int IntArray \
            Lazy LazyThreadSafetyMode LongArray Nothing ShortArray Unit")
      ~block_keywords:
        (word_list "catch class do else finally for if where try while enum")
      ~def_keywords:(word_list "class val var object interface fun")
      ~atoms:(word_list "true false null this")
      ~indent_statements:false ~multi_line_strings:true
      ~hooks:
        [
          hook '@' annotation;
          hook '*' kotlin_star;
          hook '"' kotlin_quote;
          hook '/' nested_comment;
        ]
      ~indent_hook:kotlin_indent ~language_data:triple_brackets ()
  in
  clike { config with number = Kotlin_number }

let shader =
  clike
    (config ~name:"shader" ~indent_switch:false
       ~keywords:
         (word_list
            "sampler1D sampler2D sampler3D samplerCube sampler1DShadow \
             sampler2DShadow const attribute uniform varying break continue \
             discard return for while do if else struct in out inout")
       ~types:
         (word_list
            "float int bool void vec2 vec3 vec4 ivec2 ivec3 ivec4 bvec2 bvec3 \
             bvec4 mat2 mat3 mat4")
       ~builtin:
         (word_list
            "radians degrees sin cos tan asin acos atan pow exp log exp2 sqrt \
             inversesqrt abs sign floor ceil fract mod min max clamp mix step \
             smoothstep length distance dot cross normalize ftransform \
             faceforward reflect refract matrixCompMult lessThan lessThanEqual \
             greaterThan greaterThanEqual equal notEqual any all not texture1D \
             texture1DProj texture1DLod texture1DProjLod texture2D \
             texture2DProj texture2DLod texture2DProjLod texture3D \
             texture3DProj texture3DLod texture3DProjLod textureCube \
             textureCubeLod shadow1D shadow2D shadow1DProj shadow2DProj \
             shadow1DLod shadow2DLod shadow1DProjLod shadow2DProjLod dFdx dFdy \
             fwidth noise1 noise2 noise3 noise4")
       ~block_keywords:(word_list "for while do if else struct")
       ~atoms:
         (word_list
            "true false gl_FragColor gl_SecondaryColor gl_Normal gl_Vertex \
             gl_MultiTexCoord0 gl_MultiTexCoord1 gl_MultiTexCoord2 \
             gl_MultiTexCoord3 gl_MultiTexCoord4 gl_MultiTexCoord5 \
             gl_MultiTexCoord6 gl_MultiTexCoord7 gl_FogCoord gl_PointCoord \
             gl_Position gl_PointSize gl_ClipVertex gl_FrontColor gl_BackColor \
             gl_FrontSecondaryColor gl_BackSecondaryColor gl_TexCoord \
             gl_FogFragCoord gl_FragCoord gl_FrontFacing gl_FragData \
             gl_FragDepth gl_ModelViewMatrix gl_ProjectionMatrix \
             gl_ModelViewProjectionMatrix gl_TextureMatrix gl_NormalMatrix \
             gl_ModelViewMatrixInverse gl_ProjectionMatrixInverse \
             gl_ModelViewProjectionMatrixInverse gl_TextureMatrixTranspose \
             gl_ModelViewMatrixInverseTranspose \
             gl_ProjectionMatrixInverseTranspose \
             gl_ModelViewProjectionMatrixInverseTranspose \
             gl_TextureMatrixInverseTranspose gl_NormalScale gl_DepthRange \
             gl_ClipPlane gl_Point gl_FrontMaterial gl_BackMaterial \
             gl_LightSource gl_LightModel gl_FrontLightModelProduct \
             gl_BackLightModelProduct gl_TextureColor gl_EyePlaneS \
             gl_EyePlaneT gl_EyePlaneR gl_EyePlaneQ gl_FogParameters \
             gl_MaxLights gl_MaxClipPlanes gl_MaxTextureUnits \
             gl_MaxTextureCoords gl_MaxVertexAttribs \
             gl_MaxVertexUniformComponents gl_MaxVaryingFloats \
             gl_MaxVertexTextureImageUnits gl_MaxTextureImageUnits \
             gl_MaxFragmentUniformComponents gl_MaxCombineTextureImageUnits \
             gl_MaxDrawBuffers")
       ~hooks:[ hook '#' cpp_directive ]
       ())

let nes_c =
  clike
    (config ~name:"nesc"
       ~keywords:
         (word_list
            "auto if break case register continue return default do sizeof \
             static else struct switch extern typedef union for goto while \
             enum const volatile inline restrict asm fortran as atomic async \
             call command component components configuration event generic \
             implementation includes interface module new norace nx_struct \
             nx_union post provides signal task uses abstract extends")
       ~block_keywords:
         (word_list "case do else for if switch while struct enum union")
       ~atoms:(word_list "null true false")
       ~types:(recognize c_type)
       ~hooks:[ hook '#' cpp_directive ]
       ())

let objective_c =
  clike
    (config ~name:"objectivec"
       ~keywords:
         (word_list
            "auto if break case register continue return default do sizeof \
             static else struct switch extern typedef union for goto while \
             enum const volatile inline restrict asm fortran bycopy byref in \
             inout oneway out self super atomic nonatomic retain copy \
             readwrite readonly strong weak assign typeof nullable nonnull \
             null_resettable _cmd @interface @implementation @end @protocol \
             @encode @property @synthesize @dynamic @class @public @package \
             @private @protected @required @optional @try @catch @finally \
             @import @selector @defs @synchronized @autoreleasepool \
             @compatibility_alias @available")
       ~builtin:
         (word_list
            "FOUNDATION_EXPORT FOUNDATION_EXTERN NS_INLINE NS_FORMAT_FUNCTION  \
             NS_RETURNS_RETAINEDNS_ERROR_ENUM NS_RETURNS_NOT_RETAINED \
             NS_RETURNS_INNER_POINTER NS_DESIGNATED_INITIALIZER NS_ENUM \
             NS_OPTIONS NS_REQUIRES_NIL_TERMINATION NS_ASSUME_NONNULL_BEGIN \
             NS_ASSUME_NONNULL_END NS_SWIFT_NAME NS_REFINED_FOR_SWIFT")
       ~block_keywords:
         (word_list
            "case do else for if switch while struct enum union @synthesize \
             @try @catch @finally @autoreleasepool @synchronized")
       ~def_keywords:
         (word_list
            "struct enum union @interface @implementation @protocol @class")
       ~atoms:(word_list "YES NO NULL Nil nil true false nullptr")
       ~types:(recognize objc_type) ~type_first_definitions:true
       ~dont_indent_statements:(fun token -> unit_at token 0 = code '@')
       ~is_reserved_identifier:c_reserved ~hooks:c_hooks ())

let objective_cpp =
  clike
    (config ~name:"objectivecpp"
       ~keywords:
         (word_list
            "auto if break case register continue return default do sizeof \
             static else struct switch extern typedef union for goto while \
             enum const volatile inline restrict asm fortran bycopy byref in \
             inout oneway out self super atomic nonatomic retain copy \
             readwrite readonly strong weak assign typeof nullable nonnull \
             null_resettable _cmd @interface @implementation @end @protocol \
             @encode @property @synthesize @dynamic @class @public @package \
             @private @protected @required @optional @try @catch @finally \
             @import @selector @defs @synchronized @autoreleasepool \
             @compatibility_alias @available alignas alignof and and_eq audit \
             axiom bitand bitor catch class compl concept constexpr const_cast \
             decltype delete dynamic_cast explicit export final friend import \
             module mutable namespace new noexcept not not_eq operator or \
             or_eq override private protected public reinterpret_cast requires \
             static_assert static_cast template this thread_local throw try \
             typeid typename using virtual xor xor_eq")
       ~builtin:
         (word_list
            "FOUNDATION_EXPORT FOUNDATION_EXTERN NS_INLINE NS_FORMAT_FUNCTION  \
             NS_RETURNS_RETAINEDNS_ERROR_ENUM NS_RETURNS_NOT_RETAINED \
             NS_RETURNS_INNER_POINTER NS_DESIGNATED_INITIALIZER NS_ENUM \
             NS_OPTIONS NS_REQUIRES_NIL_TERMINATION NS_ASSUME_NONNULL_BEGIN \
             NS_ASSUME_NONNULL_END NS_SWIFT_NAME NS_REFINED_FOR_SWIFT")
       ~block_keywords:
         (word_list
            "case do else for if switch while struct enum union @synthesize \
             @try @catch @finally @autoreleasepool @synchronized class try \
             catch")
       ~def_keywords:
         (word_list
            "struct enum union @interface @implementation @protocol @class \
             class namespace")
       ~atoms:(word_list "YES NO NULL Nil nil true false nullptr")
       ~types:(recognize objc_type) ~type_first_definitions:true
       ~dont_indent_statements:(fun token ->
         unit_at token 0 = code '@' || is_ascii token "template")
       ~is_reserved_identifier:c_reserved ~hooks:cpp_hooks ~token_hook:cpp_token
       ~namespace_separator:(Mode.text "::") ())

let squirrel =
  clike
    (config ~name:"squirrel"
       ~keywords:
         (word_list
            "base break clone continue const default delete enum extends \
             function in class foreach local resume return this throw typeof \
             yield constructor instanceof static")
       ~block_keywords:
         (word_list "case catch class else for foreach if switch try while")
       ~def_keywords:(word_list "function local class")
       ~atoms:(word_list "true false null")
       ~types:(recognize c_type) ~type_first_definitions:true
       ~hooks:[ hook '#' cpp_directive ]
       ())

let ceylon =
  let config =
    config ~name:"ceylon"
      ~keywords:
        (word_list
           "abstracts alias assembly assert assign break case catch class \
            continue dynamic else exists extends finally for function given if \
            import in interface is let module new nonempty object of out outer \
            package return satisfies super switch then this throw try value \
            void while")
      ~builtin:
        (word_list
           "abstract actual aliased annotation by default deprecated doc final \
            formal late license native optional sealed see serializable shared \
            suppressWarnings tagged throws variable")
      ~block_keywords:
        (word_list
           "case catch class dynamic else finally for function if interface \
            module new object switch try while")
      ~def_keywords:
        (word_list
           "class dynamic function interface module object package value")
      ~atoms:(word_list "true false null larger smaller equal empty finished")
      ~types:(recognize ceylon_type) ~is_punctuation_char:(one_of "[]{}(),;:.`")
      ~is_operator_char:(one_of "+-*&%=<>!?|^~:/")
      ~number_start:(fun ch -> digit ch || ch = code '#' || ch = code '$')
      ~multi_line_strings:true ~type_first_definitions:true ~indent_switch:false
      ~style_defs:false
      ~hooks:
        [
          hook '@' annotation;
          hook '"' ceylon_quote;
          hook '`' ceylon_backtick;
          hook '\'' (char_or_atom "string.special");
        ]
      ~token_hook:ceylon_token ~language_data:triple_brackets ()
  in
  clike { config with number = Ceylon_number }

let dart =
  let config =
    config ~name:"dart"
      ~keywords:
        (word_list
           "this super static final const abstract class extends external \
            factory implements mixin get native set typedef with enum throw \
            rethrow assert break case continue default in return new deferred \
            async await covariant try catch finally do else for if switch \
            while import library export part of show hide is as extension on \
            yield late required sealed base interface when inline")
      ~builtin:
        (word_list "void bool num int double dynamic var String Null Never")
      ~block_keywords:
        (word_list "try catch finally do else for if switch while")
      ~atoms:(word_list "true false null")
      ~hooks:
        [
          hook '@' dart_annotation;
          hook '\'' (dart_quote (code '\'') ~raw:false);
          hook '"' (dart_quote (code '"') ~raw:false);
          hook 'r' dart_raw;
          hook '}' dart_brace;
          hook '/' nested_comment;
        ]
      ~token_hook:dart_token ()
  in
  clike { config with number = Dart_number }
