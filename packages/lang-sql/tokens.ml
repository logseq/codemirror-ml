(* Port of @codemirror/lang-sql src/tokens.ts at 62abf00f18da6146b8de63f654a48b0faabd9f7a.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Parser_data.Terms
module Input = Lezer_lr.Token.Input_stream
module Text = Lezer_common.Input.Text

type spec = {
  keywords : string option;
  builtin : string;
  types : string;
  backslash_escapes : bool;
  hash_comments : bool;
  space_after_dashes : bool;
  slash_comments : bool;
  double_quoted_strings : bool;
  double_dollar_quoted_strings : bool;
  unquoted_bit_literals : bool;
  treat_bits_as_bytes : bool;
  char_set_casts : bool;
  plsql_quoting_mechanism : bool;
  operator_chars : string;
  special_var : string;
  identifier_quotes : string;
  case_insensitive_identifiers : bool;
}

type dialect = {
  spec : spec;
  operator_chars : Text.t;
  special_var : Text.t;
  identifier_quotes : Text.t;
  words : (string, int) Hashtbl.t;
  word_order : string list;
}

let default_spec =
  {
    keywords = None;
    builtin = "";
    types = "";
    backslash_escapes = false;
    hash_comments = false;
    space_after_dashes = false;
    slash_comments = false;
    double_quoted_strings = false;
    double_dollar_quoted_strings = false;
    unquoted_bit_literals = false;
    treat_bits_as_bytes = false;
    char_set_casts = false;
    plsql_quoting_mechanism = false;
    operator_chars = "*+-%<>!=&|~^/";
    special_var = "?";
    identifier_quotes = "\"";
    case_insensitive_identifiers = false;
  }

let sql_types =
  "array binary bit boolean char character clob date decimal double float int \
   integer "
  ^ "interval large national nchar nclob numeric object precision real \
     smallint time timestamp " ^ "varchar varying "

let sql_keywords =
  "absolute action add after all allocate alter and any are as asc assertion \
   at authorization "
  ^ "before begin between both breadth by call cascade cascaded case cast \
     catalog check close "
  ^ "collate collation column commit condition connect connection constraint \
     constraints "
  ^ "constructor continue corresponding count create cross cube current \
     current_date "
  ^ "current_default_transform_group current_transform_group_for_type \
     current_path current_role "
  ^ "current_time current_timestamp current_user cursor cycle data day \
     deallocate declare "
  ^ "default deferrable deferred delete depth deref desc describe descriptor \
     deterministic "
  ^ "diagnostics disconnect distinct do domain drop dynamic each else elseif \
     end end-exec "
  ^ "equals escape except exception exec execute exists exit external fetch \
     first for foreign "
  ^ "found from free full function general get global go goto grant group \
     grouping handle "
  ^ "having hold hour identity if immediate in indicator initially inner inout \
     input insert "
  ^ "intersect into is isolation join key language last lateral leading leave \
     left level like "
  ^ "limit local localtime localtimestamp locator loop map match method minute \
     modifies module "
  ^ "month names natural nesting new next no none not of old on only open \
     option or order "
  ^ "ordinality out outer output overlaps pad parameter partial path prepare \
     preserve primary "
  ^ "prior privileges procedure public read reads recursive redo ref \
     references referencing "
  ^ "relative release repeat resignal restrict result return returns revoke \
     right role rollback "
  ^ "rollup routine row rows savepoint schema scroll search second section \
     select session "
  ^ "session_user set sets signal similar size some space specific \
     specifictype sql "
  ^ "sqlexception sqlstate sqlwarning start state static system_user table \
     temporary then "
  ^ "timezone_hour timezone_minute to trailing transaction translation treat \
     trigger under undo "
  ^ "union unique unnest until update usage user using value values view when \
     whenever where " ^ "while with without work write year zone "

let dialect spec =
  let words = Hashtbl.create 319 in
  let order = ref [] in
  let add name term =
    if name <> "" then (
      if not (Hashtbl.mem words name) then order := name :: !order;
      Hashtbl.replace words name term)
  in
  List.iter (fun name -> add name t_Bool) [ "false"; "true" ];
  List.iter (fun name -> add name t_Null) [ "unknown"; "null" ];
  let keywords, types, builtin =
    match spec.keywords with
    | None | Some "" -> (sql_keywords, sql_types, "")
    | Some keywords -> (keywords, spec.types, spec.builtin)
  in
  List.iter (fun name -> add name t_Keyword) (String.split_on_char ' ' keywords);
  List.iter (fun name -> add name t_Type) (String.split_on_char ' ' types);
  List.iter (fun name -> add name t_Builtin) (String.split_on_char ' ' builtin);
  {
    spec;
    operator_chars = Text.of_wtf8 spec.operator_chars;
    special_var = Text.of_wtf8 spec.special_var;
    identifier_quotes = Text.of_wtf8 spec.identifier_quotes;
    words;
    word_order = List.rev !order;
  }

let words d =
  List.map (fun name -> (name, Hashtbl.find d.words name)) d.word_order
  |> Object_keys.in_property_order

let c = Char.code
let between ch lo hi = ch >= c lo && ch <= c hi
let digit ch = between ch '0' '9'
let alphanumeric ch = between ch 'a' 'z' || between ch 'A' 'Z' || digit ch
let hex ch = digit ch || between ch 'a' 'f' || between ch 'A' 'F'
let whitespace = function 32 | 9 | 13 | 10 -> true | _ -> false
let bump input = ignore (Input.advance input)
let skip input n = ignore (Input.advance ~count:n input)

let includes text ch =
  let rec loop i =
    i < Text.length text && (Text.get text i = ch || loop (i + 1))
  in
  loop 0

let consume input test =
  while test (Input.next input) do
    bump input
  done

let read_word input = consume input (fun ch -> ch = c '_' || alphanumeric ch)

let capture_word ?first input =
  let word = Buffer.create 16 in
  Option.iter (fun ch -> Buffer.add_char word (Char.chr ch)) first;
  let rec loop () =
    let ch = Input.next input in
    if ch = c '_' || alphanumeric ch then (
      Buffer.add_char word (Char.chr ch);
      bump input;
      loop ())
  in
  loop ();
  Buffer.contents word

let read_literal input end_quote backslash_escapes =
  let rec loop escaped =
    let next = Input.next input in
    if next >= 0 then (
      bump input;
      if next <> end_quote || escaped then
        loop (backslash_escapes && (not escaped) && next = c '\\'))
  in
  loop false

let read_dollar_literal input tag =
  let rec scan () =
    match Input.next input with
    | -1 -> ()
    | 36 ->
        bump input;
        match_tag 0
    | _ ->
        bump input;
        scan ()
  and match_tag i =
    let next = Input.next input in
    if i = String.length tag then if next = c '$' then bump input else scan ()
    else if next = c tag.[i] then (
      bump input;
      match_tag (i + 1))
    else scan ()
  in
  scan ()

let read_plsql_literal input opening =
  let closing =
    match opening with
    | 91 -> c ']'
    | 123 -> c '}'
    | 60 -> c '>'
    | 40 -> c ')'
    | _ -> opening
  in
  let rec loop () =
    let next = Input.next input in
    if next >= 0 then
      if next = closing && Input.peek input 1 = c '\'' then skip input 2
      else (
        bump input;
        loop ())
  in
  loop ()

let read_block_comment input =
  let rec loop depth =
    let cur = Input.next input in
    if cur >= 0 then (
      bump input;
      if cur = c '*' && Input.next input = c '/' then (
        bump input;
        if depth > 1 then loop (depth - 1))
      else if cur = c '/' && Input.next input = c '*' then (
        bump input;
        loop (depth + 1))
      else loop depth)
  in
  loop 1

let read_word_or_quoted input =
  let quote = Input.next input in
  if quote = c '\'' || quote = c '"' || quote = c '\x60' then (
    bump input;
    read_literal input quote false)
  else read_word input

let read_bits input = consume input (fun ch -> ch = c '0' || ch = c '1')

let read_number input saw_dot =
  consume input digit;
  if (not saw_dot) && Input.next input = c '.' then (
    bump input;
    consume input digit);
  if Input.next input = c 'e' || Input.next input = c 'E' then (
    bump input;
    if Input.next input = c '+' || Input.next input = c '-' then bump input;
    consume input digit)

let tokens_for d =
  let spec = d.spec in
  Lezer_lr.Token.external_ (fun input _ ->
      let first = Input.next input in
      bump input;
      let next = Input.next input in
      let accept = Input.accept_token input in
      let first_is lower =
        first = c lower || first = c (Char.uppercase_ascii lower)
      in
      if whitespace first then (
        consume input whitespace;
        accept t_whitespace)
      else if first = c '$' && spec.double_dollar_quoted_strings then (
        let tag = capture_word input in
        if Input.next input = c '$' then (
          bump input;
          read_dollar_literal input tag;
          accept t_String))
      else if first = c '\'' || (first = c '"' && spec.double_quoted_strings)
      then (
        read_literal input first spec.backslash_escapes;
        accept t_String)
      else if
        (first = c '#' && spec.hash_comments)
        || (first = c '/' && next = c '/' && spec.slash_comments)
        || first = c '-'
           && next = c '-'
           && ((not spec.space_after_dashes) || Input.peek input 1 = c ' ')
      then (
        consume input (fun ch -> ch >= 0 && ch <> c '\n');
        accept t_LineComment)
      else if first = c '/' && next = c '*' then (
        bump input;
        read_block_comment input;
        accept t_BlockComment)
      else if
        (first_is 'e' || (spec.char_set_casts && first_is 'n')) && next = c '\''
      then (
        bump input;
        read_literal input (c '\'') (first_is 'e' || spec.backslash_escapes);
        accept t_String)
      else if first = c '_' && spec.char_set_casts then
        let rec charset count =
          let ch = Input.next input in
          if ch = c '\'' && count > 1 then (
            bump input;
            read_literal input (c '\'') spec.backslash_escapes;
            accept t_String)
          else if alphanumeric ch then (
            bump input;
            charset (count + 1))
        in
        charset 0
      else if
        spec.plsql_quoting_mechanism && first_is 'q'
        && next = c '\''
        && Input.peek input 1 > 0
        && not (whitespace (Input.peek input 1))
      then (
        let opening = Input.peek input 1 in
        skip input 2;
        read_plsql_literal input opening;
        accept t_String)
      else if includes d.identifier_quotes first then (
        read_literal input (if first = c '[' then c ']' else first) false;
        accept t_QuotedIdentifier)
      else if first = c '(' then accept t_ParenL
      else if first = c ')' then accept t_ParenR
      else if first = c '{' then accept t_BraceL
      else if first = c '}' then accept t_BraceR
      else if first = c '[' then accept t_BracketL
      else if first = c ']' then accept t_BracketR
      else if first = c ';' then accept t_Semi
      else if spec.unquoted_bit_literals && first = c '0' && next = c 'b' then (
        bump input;
        read_bits input;
        accept t_Bits)
      else if first_is 'b' && (next = c '\'' || next = c '"') then (
        bump input;
        if spec.treat_bits_as_bytes then (
          read_literal input next spec.backslash_escapes;
          accept t_Bytes)
        else (
          read_bits input;
          if Input.next input = next then bump input;
          accept t_Bits))
      else if
        (first = c '0' && (next = c 'x' || next = c 'X'))
        || (first_is 'x' && next = c '\'')
      then (
        bump input;
        consume input hex;
        if next = c '\'' && Input.next input = c '\'' then bump input;
        accept t_Number)
      else if first = c '.' then
        if digit next then (
          read_number input true;
          accept t_Number)
        else accept t_Dot
      else if digit first then (
        read_number input false;
        accept t_Number)
      else if includes d.operator_chars first then (
        consume input (includes d.operator_chars);
        accept t_Operator)
      else if includes d.special_var first then (
        if next = first then bump input;
        read_word_or_quoted input;
        accept t_SpecialVar)
      else if first = c ':' || first = c ',' then accept t_Punctuation
      else if alphanumeric first then
        let word = capture_word ~first input in
        if
          Input.next input = c '.'
          || Input.peek input (-String.length word - 1) = c '.'
        then accept t_Identifier
        else
          let lowercase = String.lowercase_ascii word in
          accept
            (Option.value
               (Hashtbl.find_opt d.words lowercase)
               ~default:t_Identifier))

let tokens = tokens_for (dialect default_spec)
