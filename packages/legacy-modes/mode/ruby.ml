(* Ported from @codemirror/legacy-modes mode/ruby.js at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type keyword = Ordinary | Definition | Open | Close | Conditional | Do

let keywords =
  [
    ("alias", Ordinary);
    ("and", Ordinary);
    ("BEGIN", Ordinary);
    ("begin", Open);
    ("break", Ordinary);
    ("case", Open);
    ("class", Definition);
    ("def", Definition);
    ("defined?", Ordinary);
    ("do", Do);
    ("else", Ordinary);
    ("elsif", Ordinary);
    ("END", Ordinary);
    ("end", Close);
    ("ensure", Ordinary);
    ("false", Ordinary);
    ("for", Open);
    ("if", Conditional);
    ("in", Ordinary);
    ("module", Open);
    ("next", Ordinary);
    ("not", Ordinary);
    ("or", Ordinary);
    ("redo", Ordinary);
    ("rescue", Ordinary);
    ("retry", Ordinary);
    ("return", Ordinary);
    ("self", Ordinary);
    ("super", Ordinary);
    ("then", Ordinary);
    ("true", Ordinary);
    ("undef", Ordinary);
    ("unless", Conditional);
    ("until", Open);
    ("when", Ordinary);
    ("while", Open);
    ("yield", Ordinary);
    ("nil", Ordinary);
    ("raise", Ordinary);
    ("throw", Ordinary);
    ("catch", Open);
    ("fail", Ordinary);
    ("loop", Open);
    ("callcc", Ordinary);
    ("caller", Ordinary);
    ("lambda", Ordinary);
    ("proc", Open);
    ("public", Ordinary);
    ("protected", Ordinary);
    ("private", Ordinary);
    ("require", Ordinary);
    ("load", Ordinary);
    ("require_relative", Ordinary);
    ("extend", Ordinary);
    ("autoload", Ordinary);
    ("__END__", Ordinary);
    ("__FILE__", Ordinary);
    ("__LINE__", Ordinary);
    ("__dir__", Ordinary);
  ]

module Word_table = Hashtbl.Make (struct
  type t = Text.t

  let equal = Text.equal

  let hash word =
    let result = ref 0 in
    for pos = 0 to Text.length word - 1 do
      result := (31 * !result) + Text.get word pos
    done;
    !result land 0x3fffffff
end)

let max_keyword_length, keyword_table =
  let table = Word_table.create (List.length keywords) in
  let max_length =
    List.fold_left
      (fun max_length (word, kind) ->
        Word_table.add table (Mode.text word) kind;
        max max_length (String.length word))
      0 keywords
  in
  (max_length, table)

type quote = { delimiter : int; style : string; embed : bool; unescaped : bool }

type tokenizer =
  | Quoted of quote
  | Here_doc of Text.t
  | Block_comment
  | In_braces of int
  | Once of bool ref

type context_kind = Block | Bracket of char

type context =
  | Top of int
  | Context of context_kind * int * context
  | Paused_quote of context

type previous_token = Other | Keyword of keyword | Punc of char
type lexeme = Unstyled | Styled of string | Word | Punctuation of char

type regexp_cache = {
  line : Text.t;
  from : int;
  closes : (int, unit) Hashtbl.t;
}

type state = {
  mutable tokenize : tokenizer list;
  mutable indented : int;
  mutable context : context;
  mutable continued_line : bool;
  mutable last_token : previous_token;
  mutable var_list : bool;
  mutable regexp_cache : regexp_cache option;
}

let code = Char.code
let is char unit = code char = unit
let ascii unit = if unit >= 0 && unit <= 0x7f then Char.chr unit else '\000'

let get line pos =
  (* [pos] can be beyond the last character in compound lookaheads. *)
  if pos >= 0 && pos < Text.length line then Text.get line pos else -1

let peek stream = get (Stream.string stream) (Stream.pos stream)

let take stream =
  let unit = peek stream in
  if unit >= 0 then Stream.set_pos stream (Stream.pos stream + 1);
  unit

let eat stream predicate =
  let unit = peek stream in
  if unit >= 0 && predicate unit then (
    Stream.set_pos stream (Stream.pos stream + 1);
    true)
  else false

let rec scan line pos predicate =
  if pos < Text.length line && predicate (Text.get line pos) then
    scan line (pos + 1) predicate
  else pos

let eat_while stream predicate =
  let start = Stream.pos stream in
  let stop = scan (Stream.string stream) start predicate in
  Stream.set_pos stream stop;
  start < stop

let between low high unit = code low <= unit && unit <= code high
let digit = between '0' '9'
let upper = between 'A' 'Z'
let alpha unit = upper unit || between 'a' 'z' unit
let ascii_word_start unit = alpha unit || is '_' unit
let ascii_word unit = ascii_word_start unit || digit unit
let wide_word unit = unit >= 0xa1
let word_start unit = ascii_word_start unit || wide_word unit
let word_unit unit = ascii_word unit || wide_word unit
let symbol_start unit = word_start unit || is '$' unit || is '@' unit
let symbol_unit unit = word_unit unit || is '$' unit
let numeric_unit unit = digit unit || is '_' unit
let hex unit = digit unit || between 'a' 'f' unit || between 'A' 'F' unit
let binary = between '0' '1'
let octal = between '0' '7'
let suffix unit = is '?' unit || is '!' unit
let symbol_suffix unit = suffix unit || is '=' unit
let angle unit = is '<' unit || is '>' unit

let symbol_operator unit =
  match ascii unit with
  | '+' | '-' | '*' | '/' | '&' | '|' | ':' | '!' -> true
  | _ -> false

let operator unit =
  match ascii unit with
  | '=' | '+' | '-' | '/' | '*' | ':' | '.' | '^' | '%' | '<' | '>' | '~' | '|'
    ->
      true
  | _ -> false

let opening = function '[' -> ']' | '{' -> '}' | '(' -> ')' | char -> char
let is_open = function '[' | '{' | '(' -> true | _ -> false
let is_close = function ']' | '}' | ')' -> true | _ -> false

type pending_slash =
  | No_slash
  | Slash of { depth : int; pos : int; previous : pending_slash }

let regexp_candidates line from =
  (* A closing slash resolves all slash starts at the same depth. A closing
     bracket discards the starts that can no longer see a slash at their depth. *)
  let closes = Hashtbl.create 16 in
  let pending = ref No_slash in
  let depth = ref 0 in
  let escaped = ref false in
  let rec resolve ~matched = function
    | Slash slash when slash.depth = !depth ->
        if matched then Hashtbl.replace closes slash.pos ();
        resolve ~matched slash.previous
    | pending -> pending
  in
  for pos = from to Text.length line - 1 do
    let char = ascii (Text.get line pos) in
    if char = '/' then (
      if not !escaped then pending := resolve ~matched:true !pending;
      pending := Slash { depth = !depth; pos; previous = !pending })
    else if not !escaped then
      if is_open char then incr depth
      else if is_close char then (
        pending := resolve ~matched:false !pending;
        decr depth);
    escaped := (not !escaped) && char = '\\'
  done;
  { line; from; closes }

let regexp_ahead state stream =
  let line = Stream.string stream in
  let from = Stream.pos stream - 1 in
  match state.regexp_cache with
  | Some cache when cache.line == line && from >= cache.from ->
      Hashtbl.mem cache.closes from
  | _ ->
      (* Common short patterns need no scratch space. An adversarial series of
         failed, overlapping lookaheads builds a suffix index only once. *)
      let limit = min (Text.length line) (from + 64) in
      let rec search pos depth escaped =
        if pos = Text.length line then false
        else if pos >= limit then (
          let cache = regexp_candidates line from in
          state.regexp_cache <- Some cache;
          Hashtbl.mem cache.closes from)
        else
          let char = ascii (Text.get line pos) in
          if escaped then search (pos + 1) depth false
          else if is_open char then search (pos + 1) (depth + 1) false
          else if is_close char then
            depth > 0 && search (pos + 1) (depth - 1) false
          else if char = '/' && depth = 0 then true
          else search (pos + 1) depth (char = '\\')
      in
      search (from + 1) 0 false

let numeric_tail stream =
  let line = Stream.string stream in
  let integer = scan line (Stream.pos stream) numeric_unit in
  let fraction =
    if is '.' (get line integer) && numeric_unit (get line (integer + 1)) then
      scan line (integer + 1) numeric_unit
    else integer
  in
  let stop =
    match ascii (get line fraction) with
    | 'e' | 'E' ->
        let exponent_start = fraction + 1 in
        let digits =
          match ascii (get line exponent_start) with
          | '+' | '-' -> exponent_start + 1
          | _ -> exponent_start
        in
        if numeric_unit (get line digits) then scan line digits numeric_unit
        else fraction
    | _ -> fraction
  in
  Stream.set_pos stream stop

let character_literal stream =
  let line = Stream.string stream in
  let rec modifiers pos =
    if
      is '\\' (get line pos)
      && (is 'C' (get line (pos + 1)) || is 'M' (get line (pos + 1)))
      && is '-' (get line (pos + 2))
    then modifiers (pos + 3)
    else pos
  in
  Stream.set_pos stream (modifiers (Stream.pos stream));
  if eat stream (is '\\') then ignore (eat_while stream ascii_word)
  else ignore (take stream)

let heredoc_start stream =
  let line = Stream.string stream in
  let from = Stream.pos stream in
  let optional_quote pos =
    match ascii (get line pos) with '`' | '"' | '\'' -> pos + 1 | _ -> pos
  in
  if not (is '<' (get line from)) then None
  else
    match ascii (get line (from + 1)) with
    | '-' | '~' ->
        let start = optional_quote (from + 2) in
        let unit = get line start in
        if not (ascii_word_start unit || is '?' unit) then None
        else
          let stop = scan line (start + 1) ascii_word in
          let end_marker = optional_quote stop in
          let next = get line end_marker in
          if next < 0 || is ';' next then (
            Stream.set_pos stream
              (if next < 0 then end_marker else end_marker + 1);
            Some (Text.compact (Text.sub line start (stop - start))))
          else None
    | _ -> None

let begin_comment = Mode.text "=begin"
let end_comment = Mode.text "=end"
let push state tokenizer = state.tokenize <- tokenizer :: state.tokenize

let pop state =
  match state.tokenize with [] -> () | _ :: rest -> state.tokenize <- rest

let push_context state kind =
  state.context <- Context (kind, state.indented, state.context)

let pop_context state =
  match state.context with
  | Top _ -> ()
  | Context (_, _, previous) | Paused_quote previous ->
      state.context <- previous

let is_deeper_than_context state =
  match state.context with
  | Top n | Context (_, n, _) -> n < state.indented
  | Paused_quote _ -> false

let rec tokenize stream state =
  match state.tokenize with
  | [] -> token_base stream state
  | Quoted quote :: _ -> read_quoted stream state quote
  | Here_doc phrase :: _ ->
      ignore (Stream.eat_space stream);
      if Stream.match_string stream phrase then pop state
      else Stream.skip_to_end stream;
      Styled "string"
  | Block_comment :: _ ->
      if
        Stream.sol stream
        && Stream.match_string stream end_comment
        && Stream.eol stream
      then pop state;
      Stream.skip_to_end stream;
      Styled "comment"
  | In_braces depth :: rest -> (
      match ascii (peek stream) with
      | '}' when depth = 1 ->
          state.tokenize <- rest;
          tokenize stream state
      | char ->
          if char = '}' then state.tokenize <- In_braces (depth - 1) :: rest
          else if char = '{' then
            state.tokenize <- In_braces (depth + 1) :: rest;
          token_base stream state)
  | Once called :: rest ->
      if !called then (
        state.tokenize <- rest;
        tokenize stream state)
      else (
        called := true;
        token_base stream state)

and read_quoted stream state quote =
  (match state.context with
  | Paused_quote previous ->
      state.context <- previous;
      ignore (eat stream (is '}'))
  | _ -> ());
  let line = Stream.string stream in
  let rec read pos escaped =
    if pos >= Text.length line then pos
    else
      let unit = Text.get line pos in
      let next = pos + 1 in
      if unit = quote.delimiter && (quote.unescaped || not escaped) then (
        pop state;
        next)
      else if quote.embed && (not escaped) && is '#' unit then
        match ascii (get line next) with
        | '{' ->
            if is '}' quote.delimiter then
              state.context <- Paused_quote state.context;
            push state (In_braces 1);
            next + 1
        | '@' | '$' ->
            push state (Once (ref false));
            next
        | _ -> read next false
      else read next ((not escaped) && is '\\' unit)
  in
  Stream.set_pos stream (read (Stream.pos stream) false);
  Styled quote.style

and start_quote stream state ?(unescaped = false) ~style ~embed delimiter =
  let quote = { delimiter; style; embed; unescaped } in
  push state (Quoted quote);
  read_quoted stream state quote

and token_base stream state =
  if
    Stream.sol stream
    && Stream.match_string stream begin_comment
    && Stream.eol stream
  then (
    push state Block_comment;
    Styled "comment")
  else if Stream.eat_space stream then Unstyled
  else
    let unit = take stream in
    match ascii unit with
    | ('`' | '\'' | '"') as char ->
        start_quote stream state ~style:"string" ~embed:(char <> '\'') unit
    | '/' ->
        if regexp_ahead state stream then
          start_quote stream state ~style:"string.special" ~embed:true unit
        else Styled "operator"
    | '%' -> percent_quote stream state
    | '#' ->
        Stream.skip_to_end stream;
        Styled "comment"
    | '<' -> (
        match heredoc_start stream with
        | Some phrase ->
            push state (Here_doc phrase);
            tokenize stream state
        | None -> operator_token stream unit)
    | '0' ->
        if eat stream (is 'x') then ignore (eat_while stream hex)
        else if eat stream (is 'b') then ignore (eat_while stream binary)
          (* Upstream tests a nullable pattern against one code unit here. *)
        else if eat stream (is '.') then ignore (take stream)
        else ignore (eat_while stream octal);
        Styled "number"
    | _ when digit unit ->
        numeric_tail stream;
        Styled "number"
    | '?' ->
        character_literal stream;
        Styled "string"
    | ':' -> symbol stream state
    | '@' ->
        let line = Stream.string stream in
        let pos = Stream.pos stream in
        let name_pos = if is '@' (get line pos) then pos + 1 else pos in
        if word_start (get line name_pos) then (
          Stream.set_pos stream (name_pos + 1);
          ignore (eat stream (is '@'));
          ignore (eat_while stream word_unit);
          Styled "propertyName")
        else Unstyled
    | '$' ->
        if eat stream ascii_word_start then ignore (eat_while stream ascii_word)
        else if eat stream digit then ignore (eat stream digit)
        else ignore (take stream);
        Styled "variableName.special"
    (* On an exhausted stream, the upstream identifier regexp tests
       JavaScript's string coercion of undefined. *)
    | _ when unit < 0 || word_start unit ->
        ignore (eat_while stream word_unit);
        ignore (eat stream suffix);
        if eat stream (is ':') then Styled "atom" else Word
    | '|'
      when state.var_list
           || state.last_token = Punc '{'
           || state.last_token = Keyword Do ->
        Punctuation '|'
    | ('(' | ')' | '[' | ']' | '{' | '}' | '\\' | ';') as char ->
        Punctuation char
    | '-' when eat stream (is '>') -> Styled "operator"
    | _ when operator unit -> operator_token stream unit
    | _ -> Unstyled

and percent_quote stream state =
  let style, embed =
    match ascii (peek stream) with
    | 's' ->
        ignore (take stream);
        ("atom", true)
    | 'W' | 'Q' ->
        ignore (take stream);
        ("string", true)
    | 'r' ->
        ignore (take stream);
        ("string.special", true)
    | 'w' | 'x' | 'q' ->
        ignore (take stream);
        ("string", false)
    | _ -> ("string", true)
  in
  let delimiter = peek stream in
  if
    delimiter < 0 || ascii_word delimiter || is '=' delimiter
    || Stream.is_whitespace_code_unit delimiter
  then Styled "operator"
  else (
    ignore (take stream);
    let char = ascii delimiter in
    let delimiter = if is_open char then code (opening char) else delimiter in
    start_quote stream state ~unescaped:true ~style ~embed delimiter)

and symbol stream state =
  if eat stream (is '\'') then
    start_quote stream state ~style:"atom" ~embed:false (code '\'')
  else if eat stream (is '"') then
    start_quote stream state ~style:"atom" ~embed:true (code '"')
  else if eat stream angle then (
    ignore (eat stream angle);
    Styled "atom")
  else if eat stream symbol_operator then Styled "atom"
  else if eat stream symbol_start then (
    ignore (eat_while stream symbol_unit);
    ignore (eat stream symbol_suffix);
    Styled "atom")
  else Styled "operator"

and operator_token stream unit =
  let more = eat_while stream operator in
  if is '.' unit && not more then Punctuation '.' else Styled "operator"

let start_state indent_unit =
  {
    tokenize = [];
    indented = 0;
    context = Top (-indent_unit);
    continued_line = false;
    last_token = Other;
    var_list = false;
    regexp_cache = None;
  }

let copy_state state =
  (* Immutable stack cells act like the upstream array slice. The mutable
     one-token callback flag remains shared, as with the upstream closure. *)
  { state with regexp_cache = None }

let token stream state =
  if Stream.sol stream then (
    state.indented <- Stream.indentation stream;
    state.regexp_cache <- None);
  let style, current =
    match tokenize stream state with
    | Unstyled -> (None, Other)
    | Styled style -> (Some style, Other)
    | Punctuation '.' -> (Some "operator", Punc '.')
    | Punctuation char -> (None, Punc char)
    | Word -> (
        if state.last_token = Punc '.' then (Some "property", Other)
        else
          let start = Stream.start stream in
          let length = Stream.pos stream - start in
          let kind =
            if length <= max_keyword_length then
              Word_table.find_opt keyword_table (Stream.current stream)
            else None
          in
          match kind with
          | Some kind -> (Some "keyword", Keyword kind)
          | None when upper (get (Stream.string stream) start) ->
              (Some "tag", Other)
          | None when state.last_token = Keyword Definition || state.var_list ->
              (Some "def", Other)
          | None -> (Some "variable", Other))
  in
  if current <> Other || (style <> None && style <> Some "comment") then
    state.last_token <- current;
  (match current with
  | Punc '|' -> state.var_list <- not state.var_list
  | Punc char when is_open char -> push_context state (Bracket char)
  | Punc char when is_close char -> pop_context state
  | Keyword (Definition | Open) -> push_context state Block
  | Keyword Close -> pop_context state
  | Keyword Conditional when Stream.column stream = Stream.indentation stream ->
      push_context state Block
  | Keyword Do when is_deeper_than_context state -> push_context state Block
  | _ -> ());
  if Stream.eol stream then (
    state.continued_line <- current = Punc '\\' || style = Some "operator";
    state.regexp_cache <- None);
  style

let prefix line start word =
  let length = String.length word in
  let rec matches offset =
    offset = length
    || is word.[offset] (Text.get line (start + offset))
       && matches (offset + 1)
  in
  start + length <= Text.length line && matches 0

let indent_outdents = [ "end"; "until"; "else"; "elsif"; "when"; "rescue" ]

let indent state after ~unit_width =
  let offset = if state.continued_line then unit_width else 0 in
  let column base closed =
    Some (base + offset + if closed then 0 else unit_width)
  in
  match (state.tokenize, state.context) with
  | _ :: _, _ -> None
  | [], Paused_quote _ ->
      (* A malformed interpolation can leave the marker at the top when the
         stack returns to base. JavaScript evaluates the missing indent to NaN. *)
      None
  | [], Top base -> column base false
  | [], Context (Bracket char, base, _) ->
      column base (is (opening char) (get after 0))
  | [], Context (Block, base, _) ->
      let closed =
        List.exists
          (fun word ->
            prefix after 0 word
            && not (ascii_word (get after (String.length word))))
          indent_outdents
      in
      column base closed

let trigger_words = [ "end"; "rescue"; "elsif"; "else"; "}" ]

let indent_number state after ~unit_width =
  match state.tokenize, state.context with
  | [], Paused_quote _ -> Some nan
  | _ -> Option.map float_of_int (indent state after ~unit_width)

let indent_on_input line =
  let start = scan line 0 Stream.is_whitespace_code_unit in
  let remaining = Text.length line - start in
  List.exists
    (fun word -> String.length word = remaining && prefix line start word)
    trigger_words

let ruby =
  Mode.Parser.create ~name:"ruby" ~start_state ~copy_state ~indent ~indent_number
    ~language_data:
      (Mode.data ~line:"#" ~indent_on_input
         ~autocomplete:(List.map fst keywords) [])
    token
