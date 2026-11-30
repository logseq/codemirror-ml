(* Ported from @codemirror/legacy-modes 6.5.5, mode/crystal.js,
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

let atom = Some "atom"
let comment = Some "comment"
let definition = Some "def"
let keyword = Some "keyword"
let meta = Some "meta"
let number = Some "number"
let operator = Some "operator"
let property = Some "property"
let property_name = Some "propertyName"
let string_style = Some "string"
let regexp_style = Some "string.special"
let tag = Some "tag"
let variable = Some "variable"

type nesting = { opening : string; closing : int; style : string option }
type macro = Statement | Expression
type phase = Pending | Active

type tokenizer =
  | Nest of nesting * phase
  | Macro of macro * phase
  | Follow_name
  | Follow_type
  | Macro_name
  | Quote of { closing : int; style : string option; embed : bool }
  | Heredoc of { phrase : Text.t; embed : bool }

type blocks = Outside | Block of { parent : blocks; in_lib : bool }
type previous_token = Other | Dot | Backslash | Abstract

type state = {
  mutable tokenizers : tokenizer list;
  mutable blocks : blocks;
  mutable indent : int;
  mutable previous : previous_token;
  mutable expression_allowed : bool;
}

let start_state _ =
  {
    tokenizers = [];
    blocks = Outside;
    indent = 0;
    previous = Other;
    expression_allowed = true;
  }

(* Both stacks are persistent, so a checkpoint copies only the state record. *)
let copy_state { tokenizers; blocks; indent; previous; expression_allowed } =
  { tokenizers; blocks; indent; previous; expression_allowed }

let push state tokenizer = state.tokenizers <- tokenizer :: state.tokenizers

let pop state =
  match state.tokenizers with [] -> () | _ :: rest -> state.tokenizers <- rest

let in_lib = function Outside -> false | Block { in_lib; _ } -> in_lib

let open_block state ~library =
  state.blocks <-
    Block { parent = state.blocks; in_lib = library || in_lib state.blocks };
  state.indent <- state.indent + 1

let close_block state =
  (match state.blocks with
  | Outside -> ()
  | Block { parent; _ } -> state.blocks <- parent);
  state.indent <- state.indent - 1

let code = Char.code

let at text pos =
  if pos < 0 || pos >= Text.length text then -1 else Text.get text pos

let peek stream = at (Stream.string stream) (Stream.pos stream)

let ascii_at text pos =
  let unit = at text pos in
  if unit >= 0 && unit <= 0x7f then Char.chr unit else '\000'

let advance stream length = Stream.set_pos stream (Stream.pos stream + length)
let next stream = if not (Stream.eol stream) then advance stream 1

let eat stream char =
  if peek stream = code char then (
    advance stream 1;
    true)
  else false

let rec literal_at text pos ascii index =
  index = String.length ascii
  || at text (pos + index) = code ascii.[index]
     && literal_at text pos ascii (index + 1)

let starts_with stream literal =
  literal_at (Stream.string stream) (Stream.pos stream) literal 0

let eat_literal stream literal =
  if starts_with stream literal then (
    advance stream (String.length literal);
    true)
  else false

let rec scan_while text pos predicate =
  if predicate (at text pos) then scan_while text (pos + 1) predicate else pos

let between low high unit = unit >= code low && unit <= code high
let lower unit = between 'a' 'z' unit
let upper unit = between 'A' 'Z' unit
let digit unit = between '0' '9' unit
let hex unit = digit unit || between 'a' 'f' unit || between 'A' 'F' unit
let underscore unit = unit = code '_'
let ascii_word unit = lower unit || upper unit || digit unit || underscore unit
let extended unit = unit >= 0x009f
let ident_start unit = lower unit || underscore unit || extended unit
let type_start unit = upper unit || underscore unit || extended unit
let ident_char unit = ascii_word unit || extended unit

let scan_identifier stream first =
  if first (peek stream) then (
    Stream.set_pos stream
      (scan_while (Stream.string stream) (Stream.pos stream + 1) ident_char);
    true)
  else false

let eat_suffix stream = ignore (eat stream '?' || eat stream '!')

let full_token_is stream literal =
  let start = Stream.start stream in
  Stream.pos stream - start = String.length literal
  && literal_at (Stream.string stream) start literal 0

type word =
  | Keyword
  | Atom
  | Def
  | Fun
  | Macro_def
  | Lib
  | Type_def
  | Block_open
  | Expression_open
  | End

let words =
  let buckets = Array.make 128 [] in
  let add word literals =
    List.iter
      (fun literal ->
        let key = code literal.[0] in
        buckets.(key) <- (literal, word) :: buckets.(key))
      literals
  in
  add Keyword
    [
      "abstract";
      "alias";
      "as";
      "asm";
      "break";
      "else";
      "elsif";
      "ensure";
      "extend";
      "include";
      "instance_sizeof";
      "next";
      "of";
      "out";
      "pointerof";
      "private";
      "protected";
      "rescue";
      "return";
      "require";
      "select";
      "sizeof";
      "super";
      "type";
      "typeof";
      "uninitialized";
      "when";
      "with";
      "yield";
      "__DIR__";
      "__END_LINE__";
      "__FILE__";
      "__LINE__";
    ];
  add Atom [ "true"; "false"; "nil"; "self" ];
  add Def [ "def" ];
  add Fun [ "fun" ];
  add Macro_def [ "macro" ];
  add Lib [ "lib" ];
  add Type_def [ "class"; "module"; "struct"; "enum"; "union" ];
  add Block_open [ "do"; "for" ];
  add Expression_open
    [ "if"; "unless"; "case"; "while"; "until"; "begin"; "then" ];
  add End [ "end" ];
  buckets

(* JavaScript's non-Unicode [\b] uses ASCII word characters, even though
   Crystal's identifier scanner accepts UTF-16 code units from U+009F up. *)
let word_at_boundary text start stop literal =
  let after = start + String.length literal in
  after <= stop
  && (after = stop || not (ascii_word (Text.get text after)))
  && literal_at text start literal 0

let token_identifier stream state start stop =
  let line = Stream.string stream in
  let first = at line start in
  if first < 0 || first >= Array.length words then variable
  else
    let rec classify = function
      | [] -> variable
      | (literal, word) :: rest ->
          if word_at_boundary line start stop literal then (
            let exact = stop - start = String.length literal in
            (match word with
            | Def ->
                if (not exact) || state.previous <> Abstract then
                  open_block state ~library:false;
                if exact then push state Follow_name
            | Fun ->
                if (not exact) || not (in_lib state.blocks) then
                  open_block state ~library:false;
                if exact then push state Follow_name
            | Macro_def ->
                open_block state ~library:false;
                if exact then push state Macro_name
            | Lib | Type_def ->
                open_block state ~library:(exact && word = Lib);
                if exact then push state Follow_type
            | Block_open -> open_block state ~library:false
            | Expression_open ->
                if state.expression_allowed then open_block state ~library:false
            | End -> if exact then close_block state
            | Atom | Keyword -> ());
            if word = Atom then atom else keyword)
          else classify rest
    in
    classify words.(first)

let take_operator stream =
  let text = Stream.string stream in
  let pos = Stream.pos stream in
  match ascii_at text pos with
  | '-' | '+' | '/' | '%' | '|' | '&' | '^' ->
      advance stream 1;
      true
  | '*' ->
      advance stream (if at text (pos + 1) = code '*' then 2 else 1);
      true
  | ('<' | '>')
    when let next = ascii_at text (pos + 1) in
         next = '<' || next = '>' ->
      advance stream 2;
      true
  | _ -> false

let take_conditional_operator stream =
  if
    eat_literal stream "=~" || eat_literal stream "!~"
    || eat_literal stream "===" || eat_literal stream "<=>"
  then true
  else
    match ascii_at (Stream.string stream) (Stream.pos stream) with
    | '<' | '>' | '=' | '!' ->
        advance stream 1;
        ignore (eat stream '=');
        true
    | _ -> eat_literal stream "||" || eat_literal stream "&&" || eat stream '~'

let take_indexing_operator stream =
  if eat_literal stream "[]" then (
    ignore (eat stream '?' || eat stream '=');
    true)
  else false

let take_other_operator stream =
  eat_literal stream "..." || eat stream '.' || eat_literal stream "->"
  || eat stream '?' || eat stream ':'

let take_method_operator stream =
  take_operator stream
  || take_conditional_operator stream
  || take_indexing_operator stream

let digit_or_underscore unit = digit unit || underscore unit
let hex_or_underscore unit = hex unit || underscore unit
let octal_or_underscore unit = between '0' '7' unit || underscore unit
let binary_or_underscore unit = between '0' '1' unit || underscore unit

let take_zero stream =
  let digits =
    if eat stream 'x' then hex_or_underscore
    else if eat stream 'o' then octal_or_underscore
    else if eat stream 'b' then binary_or_underscore
    else fun _ -> false
  in
  Stream.set_pos stream
    (scan_while (Stream.string stream) (Stream.pos stream) digits);
  number

let take_number stream =
  let text = Stream.string stream in
  let integer = scan_while text (Stream.pos stream + 1) digit_or_underscore in
  let fraction =
    if at text integer = code '.' && digit_or_underscore (at text (integer + 1))
    then scan_while text (integer + 2) digit_or_underscore
    else integer
  in
  let stop =
    match ascii_at text fraction with
    | 'e' | 'E' ->
        let first_digit =
          match ascii_at text (fraction + 1) with
          | '+' | '-' -> fraction + 2
          | _ -> fraction + 1
        in
        let ending = scan_while text first_digit digit in
        if ending = first_digit then fraction else ending
    | _ -> fraction
  in
  Stream.set_pos stream stop;
  number

let parens = { opening = "("; closing = code ')'; style = None }
let brackets = { opening = "["; closing = code ']'; style = None }
let braces = { opening = "{"; closing = code '}'; style = None }
let annotation = { brackets with style = meta }
let interpolation = { opening = "#{"; closing = code '}'; style = meta }
let macro_opening = function Statement -> "{%" | Expression -> "{{"
let macro_closing = function Statement -> "%}" | Expression -> "}}"

let enter_scope stream state tokenizer opening style =
  advance stream (String.length opening);
  state.indent <- state.indent + 1;
  push state tokenizer;
  style

let enter_macro stream state kind =
  enter_scope stream state (Macro (kind, Active)) (macro_opening kind) meta

let enter_nesting stream state nest =
  enter_scope stream state (Nest (nest, Active)) nest.opening nest.style

let leave_scope state =
  pop state;
  state.indent <- state.indent - 1

let scan_quoted stream state ~closing ~style ~embed =
  let text = Stream.string stream in
  let length = Text.length text in
  let pause pos tokenizer =
    Stream.set_pos stream pos;
    push state tokenizer
  in
  let rec scan pos =
    if pos >= length then Stream.set_pos stream length
    else
      let unit = Text.get text pos in
      if unit = code '{' && at text (pos + 1) = code '%' then
        pause pos (Macro (Statement, Pending))
      else if unit = code '{' && at text (pos + 1) = code '{' then
        pause pos (Macro (Expression, Pending))
      else if embed && unit = code '#' && at text (pos + 1) = code '{' then
        pause pos (Nest (interpolation, Pending))
      else if unit = closing then (
        Stream.set_pos stream (pos + 1);
        pop state)
      else if embed && unit = code '\\' then scan (pos + 2)
      else scan (pos + 1)
  in
  scan (Stream.pos stream);
  style

let enter_quote stream state ~closing ~style ~embed =
  push state (Quote { closing; style; embed });
  scan_quoted stream state ~closing ~style ~embed

let percent_delimiter = function
  | 0x5b -> code ']'
  | 0x7b -> code '}'
  | 0x28 -> code ')'
  | 0x3c -> code '>'
  | unit -> unit

let percent_quote stream state ~style ~embed =
  (* A missing delimiter stays unmatched on later lines, like JS undefined. *)
  let closing = percent_delimiter (peek stream) in
  next stream;
  enter_quote stream state ~closing ~style ~embed

let token_percent stream state =
  advance stream 1;
  if eat stream 'r' then
    percent_quote stream state ~style:regexp_style ~embed:true
  else if eat stream 'w' || eat stream 'q' then
    percent_quote stream state ~style:string_style ~embed:false
  else
    let unit = peek stream in
    if
      unit >= 0
      && not
           (ascii_word unit
           || Stream.is_whitespace_code_unit unit
           || unit = code '=')
    then percent_quote stream state ~style:string_style ~embed:true
    else if scan_identifier stream (fun unit -> upper unit || ident_start unit)
    then meta
    else operator

let heredoc_opening stream =
  let text = Stream.string stream in
  let delimiter = Stream.pos stream + 3 in
  let quoted = at text delimiter = code '\'' in
  let from = if quoted then delimiter + 1 else delimiter in
  if not (upper (at text from)) then None
  else
    let stop = scan_while text (from + 1) ascii_word in
    if quoted && at text stop <> code '\'' then None
    else (
      Stream.set_pos stream (if quoted then stop + 1 else stop);
      (* The phrase may outlive the opener line. *)
      let phrase = Text.compact (Text.sub text from (stop - from)) in
      Some (phrase, not quoted))

let token_heredoc stream state phrase embed =
  let sol = Stream.sol stream in
  if sol then ignore (Stream.eat_space stream);
  let pos = Stream.pos stream in
  let text = Stream.string stream in
  let length = Text.length phrase in
  let rec matches index =
    index = length
    || (at text (pos + index) = Text.get phrase index && matches (index + 1))
  in
  if sol && matches 0 then (
    advance stream length;
    pop state;
    string_style)
  else scan_quoted stream state ~closing:(-1) ~style:string_style ~embed

let token_base stream state =
  let unit = peek stream in
  if Stream.eat_space stream then None
  else if
    unit = code '{' && state.previous <> Backslash && starts_with stream "{%"
  then enter_macro stream state Statement
  else if
    unit = code '{' && state.previous <> Backslash && starts_with stream "{{"
  then enter_macro stream state Expression
  else if unit = code '#' then (
    Stream.skip_to_end stream;
    comment)
  else
    let start = Stream.pos stream in
    if scan_identifier stream ident_start then (
      eat_suffix stream;
      let stop = Stream.pos stream in
      if eat stream ':' then atom
      else if state.previous = Dot then property
      else token_identifier stream state start stop)
    else if eat stream '@' then
      if peek stream = code '[' then enter_nesting stream state annotation
      else (
        ignore (eat stream '@');
        ignore
          (scan_identifier stream ident_start
          || scan_identifier stream type_start);
        property_name)
    else if scan_identifier stream type_start then tag
    else if eat stream ':' then
      if eat stream '"' then
        enter_quote stream state ~closing:(code '"') ~style:atom ~embed:false
      else if
        scan_identifier stream ident_start
        || scan_identifier stream type_start
        || take_method_operator stream
      then atom
      else (
        ignore (eat stream ':');
        operator)
    else if eat stream '"' then
      enter_quote stream state ~closing:(code '"') ~style:string_style
        ~embed:true
    else if unit = code '%' then token_percent stream state
    else
      match
        if unit = code '<' && starts_with stream "<<-" then
          heredoc_opening stream
        else None
      with
      | Some (phrase, embed) ->
          push state (Heredoc { phrase; embed });
          token_heredoc stream state phrase embed
      | None ->
          if eat stream '\'' then (
            (* The first regexp alternative, [^'], already consumes a backslash. *)
            if peek stream <> code '\'' then next stream;
            ignore (eat stream '\'');
            atom)
          else if eat stream '0' then take_zero stream
          else if digit unit then take_number stream
          else if take_operator stream then (
            ignore (eat stream '=');
            operator)
          else if take_conditional_operator stream || take_other_operator stream
          then operator
          else if unit = code '(' then enter_nesting stream state parens
          else if unit = code '[' then enter_nesting stream state brackets
          else if unit = code '{' then enter_nesting stream state braces
          else if eat stream '\\' then (
            next stream;
            meta)
          else (
            next stream;
            None)

let token_nesting stream state nest phase =
  if phase = Pending && starts_with stream nest.opening then (
    pop state;
    enter_nesting stream state nest)
  else
    let style = token_base stream state in
    let start = Stream.start stream in
    if
      Stream.pos stream - start = 1
      && at (Stream.string stream) start = nest.closing
    then (
      leave_scope state;
      nest.style)
    else style

let token_macro stream state kind phase =
  if phase = Pending && starts_with stream (macro_opening kind) then (
    pop state;
    enter_macro stream state kind)
  else if eat_literal stream (macro_closing kind) then (
    leave_scope state;
    meta)
  else token_base stream state

let token_macro_name stream state =
  if Stream.eat_space stream then None
  else
    let start = Stream.pos stream in
    let matched = scan_identifier stream ident_start in
    if
      matched
      && Stream.pos stream - start = 3
      && literal_at (Stream.string stream) start "def" 0
    then keyword
    else (
      if matched then eat_suffix stream;
      pop state;
      definition)

let token_follow_name stream state =
  if Stream.eat_space stream then None
  else (
    if scan_identifier stream ident_start then eat_suffix stream
    else ignore (take_method_operator stream);
    pop state;
    definition)

let token_follow_type stream state =
  if Stream.eat_space stream then None
  else (
    ignore (scan_identifier stream type_start);
    pop state;
    definition)

let token stream state =
  let style =
    match state.tokenizers with
    | [] -> token_base stream state
    | Nest (nest, phase) :: _ -> token_nesting stream state nest phase
    | Macro (kind, phase) :: _ -> token_macro stream state kind phase
    | Follow_name :: _ -> token_follow_name stream state
    | Follow_type :: _ -> token_follow_type stream state
    | Macro_name :: _ -> token_macro_name stream state
    | Quote { closing; style; embed } :: _ ->
        scan_quoted stream state ~closing ~style ~embed
    | Heredoc { phrase; embed } :: _ -> token_heredoc stream state phrase embed
  in
  (match style with
  | None | Some "comment" -> ()
  | Some _ ->
      state.previous <-
        (if full_token_is stream "." then Dot
         else if full_token_is stream "\\" then Backslash
         else if full_token_is stream "abstract" then Abstract
         else Other);
      state.expression_allowed <- style = operator);
  style

let dedent_words = [ "end"; "else"; "elsif"; "rescue"; "ensure" ]

let closing_punctuation unit =
  unit = code ')' || unit = code '}' || unit = code ']'

let indent_on_input input =
  let stop = Text.length input in
  closing_punctuation (at input (stop - 1))
  || List.exists
       (fun word -> literal_at input (stop - String.length word) word 0)
       dedent_words

let rec trim_right text start stop =
  if stop > start && Stream.is_whitespace_code_unit (Text.get text (stop - 1))
  then trim_right text start (stop - 1)
  else stop

let indent state input ~unit_width =
  let start = scan_while input 0 Stream.is_whitespace_code_unit in
  let start =
    if literal_at input start "{%" 0 then
      scan_while input (start + 2) Stream.is_whitespace_code_unit
    else start
  in
  let stop = trim_right input start (Text.length input) in
  let stop =
    if stop - start >= 2 && literal_at input (stop - 2) "%}" 0 then
      trim_right input start (stop - 2)
    else stop
  in
  let dedent =
    (stop = start + 1 && closing_punctuation (Text.get input start))
    || List.exists (word_at_boundary input start stop) dedent_words
  in
  Some (unit_width * (state.indent - if dedent then 1 else 0))

let crystal =
  Mode.Parser.create ~name:"crystal" ~start_state ~copy_state ~indent
    ~language_data:(Mode.data ~line:"#" ~indent_on_input [])
    token
