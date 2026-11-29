(* Ported from CodeMirror Legacy Modes 6.5.5, mode/javascript.js, at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module S = Mode.Stream
module Text = Mode.Text
module Re = Codemirror_regexp

type dialect = Javascript | Typescript | Json | Jsonld
type tokenizer = Base | String of int | Comment | Quasi

type kind =
  | Sof
  | Unknown
  | Punct of char
  | Arrow
  | Spread
  | Operator
  | Incdec
  | Number
  | String_token
  | Regexp
  | Quasi_token
  | Comment_token
  | Meta
  | Variable
  | Atom
  | Jsonld_keyword
  | Keyword_a
  | Keyword_b
  | Keyword_c
  | Keyword_d
  | If
  | New
  | Debugger
  | Var
  | Function
  | Catch
  | For
  | Switch
  | Case
  | Default
  | This
  | Class
  | Export
  | Import
  | Async

type token = { kind : kind; style : string option; value : Text.t }
type alignment = Pending | Aligned | Unaligned
type lexical_kind = Block | Stat | Form | Vardef | Close of char
type declaration = Var_decl | Let_decl | Const_decl

type lexical_info =
  | Plain
  | Else
  | Switch_body
  | Interface
  | Declaration of declaration

type lexical = {
  indented : int;
  column : int;
  lex_kind : lexical_kind;
  info : lexical_info;
  mutable align : alignment;
  outer : lexical option;
}

type continuation =
  | Statement
  | Block_body
  | Paren_expr
  | Maybe_expression
  | Expression of bool
  | Maybe_operator of bool
  | Arrow_body of bool
  | Maybe_target of bool
  | Target of bool
  | Maybe_label
  | Property
  | Object_property
  | Getter_setter
  | After_property
  | Template of bool
  | Continue_template of bool
  | Array_literal
  | Maybe_type
  | Maybe_type_or_in
  | Maybe_return_type
  | Is_keyword
  | Type_expr
  | Function_result_type
  | Type_properties
  | Type_property
  | Type_arg
  | After_type
  | Maybe_type_args
  | Type_param
  | Maybe_type_default
  | Var_def
  | Pattern
  | Prop_pattern
  | Element_pattern
  | Maybe_assign
  | Var_def_cont
  | Maybe_else
  | For_spec
  | For_spec1
  | For_spec2
  | Function_def of bool
  | Type_name
  | Function_arg
  | Class_expression
  | Class_name
  | Class_name_after
  | Class_body
  | Class_field
  | After_export
  | Export_field
  | After_import
  | Import_spec
  | Maybe_more_imports
  | Maybe_as
  | Maybe_from
  | Enum_def
  | Enum_member
  | Maybe_catch_binding
  | Sep_first of continuation * char
  | Sep_item of continuation * char
  | Sep_next of continuation * char
  | Expect of kind
  | Push_lex of lexical_kind * lexical_info
  | Pop_lex
  | Push_scope of bool
  | Pop_scope

type scope = { previous : scope option; vars : Text.t list; block : bool }

type line_cache = {
  line : Text.t;
  mutable regex_input : Re.Utf16.t option;
  mutable arrow_from : int;
  mutable next_arrow : int option;
}

type state = {
  mutable tokenizer : tokenizer;
  mutable last_kind : kind;
  mutable continuations : continuation list;
  mutable lexical : lexical;
  mutable locals : Text.t list;
  mutable scope : scope option;
  mutable indented : int;
  mutable fat_arrow_at : int option;
  mutable cache : line_cache option;
}

type context = {
  state : state;
  stream : S.t;
  dialect : dialect;
  token : token;
  mutable marked : string option;
}

let number_style = Some "number"
let string_style = Some "string"
let special_style = Some "string.special"
let keyword_style = Some "keyword"
let comment_style = Some "comment"
let operator_style = Some "operator"
let variable_style = Some "variable"
let property_style = Some "property"
let meta_style = Some "meta"
let atom_style = Some "atom"
let make_token kind style = { kind; style; value = Text.empty }
let unknown = make_token Unknown None

let is_json = function
  | Json | Jsonld -> true
  | Javascript | Typescript -> false

let code text i = if i < 0 || i >= Text.length text then -1 else Text.get text i
let char c = Char.code c
let digit n = n >= 48 && n <= 57
let ascii_alpha n = (n >= 65 && n <= 90) || (n >= 97 && n <= 122)
let ascii_word n = digit n || ascii_alpha n || n = 95
let word n = ascii_word n || n = 36 || n >= 0xa1
let whitespace = S.is_whitespace_code_unit
let one_of units n = n >= 0 && n <= 127 && String.contains units (Char.chr n)
let operator_unit = one_of "+-*&%=<>!?|~^@"

let rec skip_while text i predicate =
  if predicate (code text i) then skip_while text (i + 1) predicate else i

let matches_at text i literal =
  let size = String.length literal in
  let rec equal j =
    j = size || (Text.get text (i + j) = char literal.[j] && equal (j + 1))
  in
  i >= 0 && i <= Text.length text - size && equal 0

let value_is token literal =
  Text.length token.value = String.length literal
  && matches_at token.value 0 literal

let ends_with text literal =
  matches_at text (Text.length text - String.length literal) literal

let peek stream = code (S.string stream) (S.pos stream)

let eat stream unit =
  if peek stream = unit then (
    S.set_pos stream (S.pos stream + 1);
    true)
  else false

let eat_literal stream literal =
  let at = S.pos stream in
  if matches_at (S.string stream) at literal then (
    S.set_pos stream (at + String.length literal);
    true)
  else false

let cache state text =
  match state.cache with
  | Some cache when cache.line == text -> cache
  | _ ->
      let cache =
        { line = text; regex_input = None; arrow_from = -1; next_arrow = None }
      in
      state.cache <- Some cache;
      cache

let regex_input cache =
  match cache.regex_input with
  | Some input -> input
  | None ->
      let input = Text.to_code_units cache.line |> Re.Utf16.of_code_units in
      cache.regex_input <- Some input;
      input

(* These were anchored on the remaining suffix upstream. Sticky matching leaves
   the prepared input shared by all lookahead rules on the line. *)
let sticky = Mode.regexp ~flags:"y"
let decimal_tail = sticky {|[\d_]*(?:n|(?:\.[\d_]*)?(?:[eE][+\-]?[\d_]+)?)?|}
let fraction = sticky {|\d[\d_]*(?:[eE][+\-]?[\d_]+)?|}
let prefixed_number = sticky {|(?:x[\dA-Fa-f_]+|o[0-7_]+|b[01_]+)n?|}

let jsonld_keyword =
  sticky
    {|@(context|id|value|language|type|container|list|set|reverse|index|base|vocab|graph)"|}

let after_async = sticky {|(\s|/\*([^*]|\*(?!/))*?\*/)*[\[\(\w]|}
let typed_call = sticky {|([^<>]|<[^<>]*>)*>\s*\(|}
let type_predicate = sticky {|\s*\w+\s+is\b|}

let arrow_return_type =
  Mode.regexp {|:\s*(?:\w+(?:<[^>]*>|\[\])?|\{[^}]*\})\s*$|}

let regex_end state stream re =
  let input = regex_input (cache state (S.string stream)) in
  let matched, stop = Re.exec ~last_index:(S.pos stream) re input in
  if Option.is_some matched then Some stop else None

let regex_eat state stream re =
  match regex_end state stream re with
  | None -> false
  | Some stop ->
      S.set_pos stream stop;
      true

let keywords =
  let table = Array.make 26 [] in
  let add kind style words =
    List.iter
      (fun word ->
        let i = char word.[0] - char 'a' in
        table.(i) <- (Mode.text word, kind, style) :: table.(i))
      words
  in
  let kw kind words = add kind keyword_style words in
  kw If [ "if" ];
  kw Keyword_a [ "while"; "with" ];
  kw Keyword_b [ "else"; "do"; "try"; "finally" ];
  kw Keyword_d [ "return"; "break"; "continue" ];
  kw Keyword_c [ "delete"; "void"; "throw"; "yield"; "extends"; "await" ];
  kw New [ "new" ];
  kw Debugger [ "debugger" ];
  kw Var [ "var"; "const"; "let" ];
  kw Function [ "function" ];
  kw Catch [ "catch" ];
  kw For [ "for" ];
  kw Switch [ "switch" ];
  kw Case [ "case" ];
  kw Default [ "default" ];
  kw Operator [ "in"; "typeof"; "instanceof" ];
  add Atom atom_style [ "true"; "false"; "null"; "undefined" ];
  kw This [ "this" ];
  kw Class [ "class" ];
  kw Atom [ "super" ];
  kw Export [ "export" ];
  kw Import [ "import" ];
  table

let nan = Mode.text "NaN"
let infinity = Mode.text "Infinity"
let async = Mode.text "async"

let word_token state stream value =
  let first = code value 0 in
  let rec classify = function
    | (keyword, kind, style) :: rest ->
        if Text.equal keyword value then { kind; style; value }
        else classify rest
    | []
      when Text.equal async value
           && Option.is_some (regex_end state stream after_async) ->
        { kind = Async; style = keyword_style; value }
    | [] -> { kind = Variable; style = variable_style; value }
  in
  if state.last_kind = Punct '.' then
    { kind = Variable; style = variable_style; value }
  else if first >= char 'a' && first <= char 'z' then
    classify keywords.(first - char 'a')
  else if Text.equal nan value || Text.equal infinity value then
    { kind = Atom; style = atom_style; value }
  else classify []

let expression_allowed state stream =
  let allowed =
    match state.last_kind with
    | Operator | Sof | Keyword_b | Keyword_c | Keyword_d | Case | New | Export
    | Default | Spread | Arrow
    | Punct ('[' | '{' | '}' | '(' | ',' | ';' | ':') ->
        true
    | _ -> false
  in
  (state.tokenizer = Base && allowed)
  || state.last_kind = Quasi_token
     &&
     let line = S.string stream in
     let rec last_nonspace i =
       let n = code line i in
       if whitespace n then last_nonspace (i - 1) else n
     in
     last_nonspace (S.pos stream - 2) = char '{'

let read_regexp stream =
  let line = S.string stream in
  let rec read i escaped in_set =
    let n = code line i in
    if n = -1 then i
    else if (not escaped) && (not in_set) && n = char '/' then i + 1
    else
      let in_set =
        if escaped then in_set
        else if n = char '[' then true
        else in_set && n <> char ']'
      in
      read (i + 1) ((not escaped) && n = char '\\') in_set
  in
  let ending = read (S.pos stream) false false in
  (* The upstream expression accepts a run of distinct flags bounded by
     non-word characters. In particular, duplicate flags are left unconsumed. *)
  let rec flags i seen =
    let bit =
      match code line i with
      | 103 -> 1
      | 105 -> 2
      | 109 -> 4
      | 121 -> 8
      | 117 -> 16
      | 115 -> 32
      | _ -> 0
    in
    if bit = 0 then
      if seen <> 0 && not (ascii_word (code line i)) then i else ending
    else if bit land seen <> 0 then ending
    else flags (i + 1) (bit lor seen)
  in
  S.set_pos stream (flags ending 0)

let scan_string dialect stream state quote =
  if
    dialect = Jsonld
    && peek stream = char '@'
    && regex_eat state stream jsonld_keyword
  then (
    state.tokenizer <- Base;
    make_token Jsonld_keyword meta_style)
  else
    let line = S.string stream in
    let rec read i escaped =
      let n = code line i in
      if n = -1 then (i, escaped)
      else if (not escaped) && n = quote then (i + 1, false)
      else read (i + 1) ((not escaped) && n = char '\\')
    in
    let stop, escaped = read (S.pos stream) false in
    S.set_pos stream stop;
    if not escaped then state.tokenizer <- Base;
    make_token String_token string_style

let scan_comment stream state =
  let line = S.string stream in
  let rec read i star =
    let n = code line i in
    if n = -1 then i
    else if star && n = char '/' then (
      state.tokenizer <- Base;
      i + 1)
    else read (i + 1) (n = char '*')
  in
  S.set_pos stream (read (S.pos stream) false);
  make_token Comment_token comment_style

let scan_quasi stream state =
  let line = S.string stream in
  let rec read i escaped =
    let n = code line i in
    if n = -1 then i
    else if (not escaped) && n = char '\x60' then (
      state.tokenizer <- Base;
      i + 1)
    else if (not escaped) && n = char '$' && code line (i + 1) = char '{' then (
      state.tokenizer <- Base;
      i + 2)
    else read (i + 1) ((not escaped) && n = char '\\')
  in
  S.set_pos stream (read (S.pos stream) false);
  { kind = Quasi_token; style = special_style; value = S.current stream }

let scan_base dialect stream state stale =
  let line = S.string stream in
  let at = S.pos stream in
  let n = code line at in
  if n >= 0 then S.set_pos stream (at + 1);
  if n = char '"' || n = char '\'' then (
    state.tokenizer <- String n;
    scan_string dialect stream state n)
  else if n = char '.' && digit (peek stream) && regex_eat state stream fraction
  then make_token Number number_style
  else if n = char '.' && eat_literal stream ".." then
    make_token Spread meta_style
  else if one_of "[]{}(),;:." n then make_token (Punct (Char.chr n)) None
  else if n = char '=' && eat stream (char '>') then
    make_token Arrow operator_style
  else if
    n = char '0'
    && one_of "xob" (peek stream)
    && regex_eat state stream prefixed_number
  then make_token Number number_style
  else if digit n then (
    if one_of "0123456789_n.eE" (peek stream) then
      ignore (regex_eat state stream decimal_tail);
    make_token Number number_style)
  else if n = char '/' then
    if eat stream (char '*') then (
      state.tokenizer <- Comment;
      scan_comment stream state)
    else if eat stream (char '/') then (
      S.skip_to_end stream;
      make_token Comment_token comment_style)
    else if expression_allowed state stream then (
      read_regexp stream;
      make_token Regexp special_style)
    else (
      ignore (eat stream (char '='));
      { kind = Operator; style = operator_style; value = S.current stream })
  else if n = char '\x60' then (
    state.tokenizer <- Quasi;
    scan_quasi stream state)
  else if n = char '#' && peek stream = char '!' then (
    S.skip_to_end stream;
    make_token Meta meta_style)
  else if n = char '#' && word (peek stream) then (
    S.set_pos stream (skip_while line (S.pos stream) word);
    make_token Variable property_style)
  else if
    (n = char '<' && eat_literal stream "!--")
    || n = char '-'
       && eat_literal stream "->"
       && skip_while line 0 whitespace >= S.start stream
  then (
    S.skip_to_end stream;
    make_token Comment_token comment_style)
  else if operator_unit n then (
    if n <> char '>' || state.lexical.lex_kind <> Close '>' then
      if eat stream (char '=') then (
        if n = char '!' || n = char '=' then ignore (eat stream (char '=')))
      else if one_of "<>*+-|&?" n then (
        ignore (eat stream n);
        if n = char '>' then ignore (eat stream n));
    if n = char '?' && eat stream (char '.') then make_token (Punct '.') None
    else { kind = Operator; style = operator_style; value = S.current stream })
  else if word n then (
    S.set_pos stream (skip_while line (S.pos stream) word);
    word_token state stream (S.current stream))
  else { stale with style = None }

let next_arrow cache from =
  let from = max 0 from in
  if
    from >= cache.arrow_from && cache.arrow_from >= 0
    && match cache.next_arrow with None -> true | Some next -> from <= next
  then cache.next_arrow
  else
    let rec search i =
      if i + 1 >= Text.length cache.line then None
      else if
        Text.get cache.line i = char '='
        && Text.get cache.line (i + 1) = char '>'
      then Some i
      else search (i + 1)
    in
    let next = search from in
    cache.arrow_from <- from;
    cache.next_arrow <- next;
    next

(* The upstream same-line lookahead heuristically treats patterns before an
   arrow as parameters. It scans backwards, skipping nested brackets and
   quoted material, and can intentionally fail on noisy delimiters. *)
let find_fat_arrow dialect stream state =
  if state.fat_arrow_at <> Some 0 then state.fat_arrow_at <- None;
  let line = S.string stream in
  let start = S.start stream in
  let cache = cache state line in
  match next_arrow cache start with
  | None -> ()
  | Some arrow ->
      let arrow =
        if dialect <> Typescript then arrow
        else
          let input = Re.Utf16.sub (regex_input cache) ~start ~stop:arrow in
          match fst (Re.exec arrow_return_type input) with
          | None -> arrow
          | Some matched -> (Re.span matched).start
      in
      let finish i depth saw =
        if saw && depth = 0 then state.fat_arrow_at <- Some i
      in
      let rec scan i depth saw =
        if i < 0 then finish i depth saw
        else
          let n = code line i in
          if one_of "([{" n then
            if depth = 0 then finish (i + 1) depth saw
            else if depth = 1 then finish i 0 (saw || n = char '(')
            else scan (i - 1) (depth - 1) saw
          else if one_of "}])" n then scan (i - 1) (depth + 1) saw
          else if word n then scan (i - 1) depth true
          else if one_of "\"'/\x60" n then skip_quote i n depth saw
          else if saw && depth = 0 then finish (i + 1) depth saw
          else scan (i - 1) depth saw
      and skip_quote i delimiter depth saw =
        if i > 0 then
          if code line (i - 1) = delimiter && code line (i - 2) <> char '\\'
          then scan (i - 2) depth saw
          else skip_quote (i - 1) delimiter depth saw
      in
      scan (arrow - 1) 0 false

let push kind = Push_lex (kind, Plain)
let close c = push (Close c)
let expect c = Expect (Punct c)
let expression = Expression false
let expression_no_comma = Expression true
let maybe_operator = Maybe_operator false
let sep item ending = Sep_first (item, ending)
let at_scope name vars = List.exists (Text.equal name) vars

let rec in_scope name = function
  | None -> false
  | Some scope -> at_scope name scope.vars || in_scope name scope.previous

let rec register_var_scoped name = function
  | None -> None
  | Some scope as current ->
      if scope.block then
        match register_var_scoped name scope.previous with
        | None -> None
        | inner when inner == scope.previous -> current
        | inner -> Some { scope with previous = inner }
      else if at_scope name scope.vars then current
      else Some { scope with vars = name :: scope.vars }

let register cx =
  let state = cx.state in
  let name = cx.token.value in
  cx.marked <- Some "def";
  match state.scope with
  | None -> ()
  | Some scope when state.lexical.info = Declaration Var_decl && scope.block ->
      let updated = register_var_scoped (Text.compact name) state.scope in
      if Option.is_some updated then state.scope <- updated
  | Some _ ->
      if not (at_scope name state.locals) then
        state.locals <- Text.compact name :: state.locals

let default_vars = [ Mode.text "this"; Mode.text "arguments" ]

let run_action cx = function
  | Push_lex (lex_kind, info) ->
      let state = cx.state in
      let rec indentation indent current =
        if current.lex_kind = Close ')' && current.align = Aligned then
          match current.outer with
          | Some outer -> indentation current.indented outer
          | None -> current.indented
        else indent
      in
      let indented =
        if state.lexical.lex_kind = Stat then state.lexical.indented
        else indentation state.indented state.lexical
      in
      state.lexical <-
        {
          indented;
          column = S.column cx.stream;
          lex_kind;
          info;
          align = Pending;
          outer = Some state.lexical;
        }
  | Pop_lex -> (
      let state = cx.state in
      match state.lexical.outer with
      | None -> ()
      | Some outer ->
          if state.lexical.lex_kind = Close ')' then
            state.indented <- state.lexical.indented;
          state.lexical <- outer)
  | Push_scope block ->
      let state = cx.state in
      state.scope <- Some { previous = state.scope; vars = state.locals; block };
      state.locals <- (if block then [] else default_vars)
  | Pop_scope -> (
      let state = cx.state in
      match state.scope with
      | Some scope ->
          state.locals <- scope.vars;
          state.scope <- scope.previous
      | None -> ())
  | _ -> assert false

let is_action = function
  | Push_lex _ | Pop_lex | Push_scope _ | Pop_scope -> true
  | _ -> false

let is_atomic = function
  | Atom | Number | Variable | String_token | Regexp | This | Import
  | Jsonld_keyword ->
      true
  | _ -> false

let is_closing = function Punct ('}' | ')' | ']') -> true | _ -> false

let expression_end kind =
  is_closing kind || kind = Punct ';' || kind = Punct ','

let is_modifier value =
  value "public" || value "private" || value "protected" || value "abstract"
  || value "readonly"

let after_space stream =
  let line = S.string stream in
  code line (skip_while line (S.pos stream) whitespace)

let parsed cx current =
  let state = cx.state in
  let token = cx.token in
  let stream = cx.stream in
  let ts = cx.dialect = Typescript in
  let value = value_is token in
  let kind = token.kind in
  let schedule steps = state.continuations <- steps @ state.continuations in
  let pass steps =
    schedule steps;
    false
  in
  let cont steps =
    schedule steps;
    true
  in
  let mark style = cx.marked <- style in
  let at_ending c = kind = Punct c || (c = '>' && value ">") in
  let continue_sep item ending tail =
    cont (close ending :: sep item ending :: Pop_lex :: tail)
  in
  match current with
  | Statement -> (
      match kind with
      | Var ->
          let declaration =
            if value "var" then Var_decl
            else if value "let" then Let_decl
            else Const_decl
          in
          cont
            [
              Push_lex (Vardef, Declaration declaration);
              Var_def;
              expect ';';
              Pop_lex;
            ]
      | Keyword_a -> cont [ push Form; Paren_expr; Statement; Pop_lex ]
      | Keyword_b -> cont [ push Form; Statement; Pop_lex ]
      | Keyword_d ->
          if after_space stream = -1 then true
          else cont [ push Stat; Maybe_expression; expect ';'; Pop_lex ]
      | Debugger -> cont [ expect ';' ]
      | Punct '{' ->
          cont [ close '}'; Push_scope true; Block_body; Pop_lex; Pop_scope ]
      | Punct ';' -> true
      | If ->
          (match state.continuations with
          | Pop_lex :: rest when state.lexical.info = Else ->
              state.continuations <- rest;
              run_action cx Pop_lex
          | _ -> ());
          cont [ push Form; Paren_expr; Statement; Pop_lex; Maybe_else ]
      | Function -> cont [ Function_def true ]
      | For ->
          cont
            [
              push Form;
              Push_scope true;
              For_spec;
              Statement;
              Pop_scope;
              Pop_lex;
            ]
      | _ when kind = Class || (ts && value "interface") ->
          mark keyword_style;
          let info = if kind = Class then Plain else Interface in
          cont [ Push_lex (Form, info); Class_name; Pop_lex ]
      | Variable ->
          if ts && (value "declare" || value "abstract") then (
            mark keyword_style;
            cont [ Statement ])
          else if
            ts
            && (value "module" || value "enum" || value "type")
            && ascii_word (after_space stream)
          then (
            mark keyword_style;
            if value "enum" then cont [ Enum_def ]
            else if value "type" then
              cont [ Type_name; Expect Operator; Type_expr; expect ';' ]
            else
              cont
                [
                  push Form;
                  Pattern;
                  expect '{';
                  close '}';
                  Block_body;
                  Pop_lex;
                  Pop_lex;
                ])
          else if ts && value "namespace" then (
            mark keyword_style;
            cont [ push Form; expression; Statement; Pop_lex ])
          else cont [ push Stat; Maybe_label ]
      | Switch ->
          cont
            [
              push Form;
              Paren_expr;
              expect '{';
              Push_lex (Close '}', Switch_body);
              Push_scope true;
              Block_body;
              Pop_lex;
              Pop_lex;
              Pop_scope;
            ]
      | Case -> cont [ expression; expect ':' ]
      | Default -> cont [ expect ':' ]
      | Catch ->
          cont
            [
              push Form;
              Push_scope false;
              Maybe_catch_binding;
              Statement;
              Pop_lex;
              Pop_scope;
            ]
      | Export -> cont [ push Stat; After_export; Pop_lex ]
      | Import -> cont [ push Stat; After_import; Pop_lex ]
      | Async -> cont [ Statement ]
      | _ when value "@" -> cont [ expression; Statement ]
      | _ -> pass [ push Stat; expression; expect ';'; Pop_lex ])
  | Block_body ->
      if kind = Punct '}' then true else pass [ Statement; Block_body ]
  | Paren_expr ->
      kind = Punct '('
      && cont [ close ')'; Maybe_expression; expect ')'; Pop_lex ]
  | Maybe_expression ->
      if expression_end kind then false else pass [ expression ]
  | Expression no_comma -> (
      let expr = current in
      let op = Maybe_operator no_comma in
      let body = Arrow_body no_comma in
      let fat_arrow = state.fat_arrow_at = Some (S.start stream) in
      if fat_arrow && kind = Punct '(' then
        cont
          [
            Push_scope false;
            close ')';
            sep Function_arg ')';
            Pop_lex;
            Expect Arrow;
            body;
            Pop_scope;
          ]
      else if fat_arrow && kind = Variable then
        pass [ Push_scope false; Pattern; Expect Arrow; body; Pop_scope ]
      else if is_atomic kind then cont [ op ]
      else
        match kind with
        | Function -> cont [ Function_def true; op ]
        | _ when kind = Class || (ts && value "interface") ->
            mark keyword_style;
            cont [ push Form; Class_expression; Pop_lex ]
        | Keyword_c | Async | Operator | Spread -> cont [ expr ]
        | Punct '(' ->
            cont [ close ')'; Maybe_expression; expect ')'; Pop_lex; op ]
        | Punct '[' -> cont [ close ']'; Array_literal; Pop_lex; op ]
        | Punct '{' -> continue_sep Object_property '}' [ op ]
        | Quasi_token -> pass [ Template false; op ]
        | New -> cont [ Maybe_target no_comma ]
        | _ -> true)
  | Maybe_operator no_comma -> (
      let expr = Expression no_comma in
      match kind with
      | Punct ',' when not no_comma -> cont [ Maybe_expression ]
      | Arrow -> cont [ Push_scope false; Arrow_body no_comma; Pop_scope ]
      | Operator ->
          let contains_pair c =
            let text = token.value in
            let rec scan i =
              i + 1 < Text.length text
              && ((Text.get text i = c && Text.get text (i + 1) = c)
                 || scan (i + 1))
            in
            scan 0
          in
          if
            contains_pair (char '+')
            || contains_pair (char '-')
            || (ts && value "!")
          then cont [ current ]
          else if
            ts && value "<"
            && Option.is_some (regex_end state stream typed_call)
          then cont [ close '>'; sep Type_expr '>'; Pop_lex; current ]
          else if value "?" then cont [ expression; expect ':'; expr ]
          else cont [ expr ]
      | Quasi_token -> pass [ Template false; current ]
      | Punct ';' -> false
      | Punct '(' -> continue_sep expression_no_comma ')' [ current ]
      | Punct '.' -> cont [ Property; current ]
      | Punct '[' ->
          cont [ close ']'; Maybe_expression; expect ']'; Pop_lex; current ]
      | _ when ts && value "as" ->
          mark keyword_style;
          cont [ Type_expr; current ]
      | Regexp ->
          state.last_kind <- Operator;
          mark operator_style;
          S.set_pos stream (S.start stream + 1);
          cont [ expr ]
      | _ -> false)
  | Template typed ->
      if kind <> Quasi_token then false
      else if ends_with token.value "$\x7b" then
        cont
          [
            (if typed then Type_expr else Maybe_expression);
            Continue_template typed;
          ]
      else cont [ current ]
  | Continue_template typed ->
      if kind <> Punct '}' then false
      else (
        mark special_style;
        state.tokenizer <- Quasi;
        cont [ Template typed ])
  | Arrow_body no_comma ->
      find_fat_arrow cx.dialect stream state;
      pass [ (if kind = Punct '{' then Statement else Expression no_comma) ]
  | Maybe_target no_comma ->
      if kind = Punct '.' then cont [ Target no_comma ]
      else if kind = Variable && ts then
        cont [ Maybe_type_args; Maybe_operator no_comma ]
      else pass [ Expression no_comma ]
  | Target no_comma ->
      if not (value "target") then false
      else (
        mark keyword_style;
        cont [ Maybe_operator no_comma ])
  | Maybe_label ->
      if kind = Punct ':' then cont [ Pop_lex; Statement ]
      else pass [ maybe_operator; expect ';'; Pop_lex ]
  | Property ->
      if kind <> Variable then false
      else (
        mark property_style;
        true)
  | Object_property -> (
      match kind with
      | Async ->
          mark property_style;
          cont [ current ]
      | _ when kind = Variable || token.style = keyword_style ->
          mark property_style;
          if value "get" || value "set" then cont [ Getter_setter ]
          else (
            (* Accounts for typed properties whose value starts with an arrow's
               parameter under the same-line lookahead heuristic. *)
            (if ts && state.fat_arrow_at = Some (S.start stream) then
               let line = S.string stream in
               let colon = skip_while line (S.pos stream) whitespace in
               if code line colon = char ':' then
                 state.fat_arrow_at <-
                   Some (skip_while line (colon + 1) whitespace));
            cont [ After_property ])
      | Number | String_token ->
          mark
            (if cx.dialect = Jsonld then property_style
             else if token.style = number_style then Some "number property"
             else if token.style = string_style then Some "string property"
             else Some "undefined property");
          cont [ After_property ]
      | Jsonld_keyword -> cont [ After_property ]
      | _ when ts && is_modifier value ->
          mark keyword_style;
          cont [ current ]
      | Punct '[' -> cont [ expression; Maybe_type; expect ']'; After_property ]
      | Spread -> cont [ expression_no_comma; After_property ]
      | _ when value "*" ->
          mark keyword_style;
          cont [ current ]
      | Punct ':' -> pass [ After_property ]
      | _ -> false)
  | Getter_setter ->
      if kind <> Variable then pass [ After_property ]
      else (
        mark property_style;
        cont [ Function_def true ])
  | After_property ->
      if kind = Punct ':' then cont [ expression_no_comma ]
      else kind = Punct '(' && pass [ Function_def true ]
  | Sep_first (item, ending) ->
      if at_ending ending then true else pass [ item; Sep_next (item, ending) ]
  | Sep_item (item, ending) -> if at_ending ending then false else pass [ item ]
  | Sep_next (item, ending) ->
      if kind = Punct ',' then cont [ Sep_item (item, ending); current ]
      else if at_ending ending then true
      else cont [ expect ending ]
  | Array_literal ->
      if kind = Punct ']' then true else pass [ sep expression_no_comma ']' ]
  | Maybe_type ->
      if ts && kind = Punct ':' then cont [ Type_expr ]
      else ts && value "?" && cont [ current ]
  | Maybe_type_or_in ->
      ts && (kind = Punct ':' || value "in") && cont [ Type_expr ]
  | Maybe_return_type ->
      ts && kind = Punct ':'
      &&
      if Option.is_some (regex_end state stream type_predicate) then
        cont [ expression; Is_keyword; Type_expr ]
      else cont [ Type_expr ]
  | Is_keyword ->
      if not (value "is") then false
      else (
        mark keyword_style;
        true)
  | Type_expr -> (
      if value "keyof" || value "typeof" || value "infer" || value "readonly"
      then (
        mark keyword_style;
        cont [ (if value "typeof" then expression_no_comma else Type_expr) ])
      else if kind = Variable || value "void" then (
        mark (Some "type");
        cont [ After_type ])
      else if value "|" || value "&" then cont [ current ]
      else
        match kind with
        | String_token | Number | Atom -> cont [ After_type ]
        | Punct '[' ->
            cont [ close ']'; sep Type_expr ']'; Pop_lex; After_type ]
        | Punct '{' -> cont [ close '}'; Type_properties; Pop_lex; After_type ]
        | Punct '(' ->
            cont [ sep Type_arg ')'; Function_result_type; After_type ]
        | Punct '<' -> cont [ sep Type_expr '>'; Type_expr ]
        | Quasi_token -> pass [ Template true; After_type ]
        | _ -> false)
  | Function_result_type -> kind = Arrow && cont [ Type_expr ]
  | Type_properties ->
      if is_closing kind then true
      else if kind = Punct ',' || kind = Punct ';' then cont [ current ]
      else pass [ Type_property; current ]
  | Type_property ->
      if kind = Variable || token.style = keyword_style then (
        mark property_style;
        cont [ current ])
      else if value "?" || kind = Number || kind = String_token then
        cont [ current ]
      else if kind = Punct ':' then cont [ Type_expr ]
      else if kind = Punct '[' then
        cont [ Expect Variable; Maybe_type_or_in; expect ']'; current ]
      else if kind = Punct '(' then pass [ Function_def false; current ]
      else not (expression_end kind)
  | Type_arg ->
      if (kind = Variable && one_of "?:" (after_space stream)) || value "?" then
        cont [ current ]
      else if kind = Punct ':' then cont [ Type_expr ]
      else if kind = Spread then cont [ current ]
      else pass [ Type_expr ]
  | After_type ->
      if value "<" then cont [ close '>'; sep Type_expr '>'; Pop_lex; current ]
      else if value "|" || kind = Punct '.' || value "&" then cont [ Type_expr ]
      else if kind = Punct '[' then cont [ Type_expr; expect ']'; current ]
      else if value "extends" || value "implements" then (
        mark keyword_style;
        cont [ Type_expr ])
      else value "?" && cont [ Type_expr; expect ':'; Type_expr ]
  | Maybe_type_args ->
      value "<" && cont [ close '>'; sep Type_expr '>'; Pop_lex; After_type ]
  | Type_param -> pass [ Type_expr; Maybe_type_default ]
  | Maybe_type_default -> value "=" && cont [ Type_expr ]
  | Var_def ->
      if value "enum" then (
        mark keyword_style;
        cont [ Enum_def ])
      else pass [ Pattern; Maybe_type; Maybe_assign; Var_def_cont ]
  | Pattern ->
      if ts && is_modifier value then (
        mark keyword_style;
        cont [ current ])
      else if kind = Variable then (
        register cx;
        true)
      else if kind = Spread then cont [ current ]
      else if kind = Punct '[' then continue_sep Element_pattern ']' []
      else kind = Punct '{' && continue_sep Prop_pattern '}' []
  | Prop_pattern ->
      if kind = Variable && after_space stream <> char ':' then (
        register cx;
        cont [ Maybe_assign ])
      else (
        if kind = Variable then mark property_style;
        if kind = Spread then cont [ Pattern ]
        else if kind = Punct '}' then false
        else if kind = Punct '[' then
          cont [ expression; expect ']'; expect ':'; current ]
        else cont [ expect ':'; Pattern; Maybe_assign ])
  | Element_pattern -> pass [ Pattern; Maybe_assign ]
  | Maybe_assign -> value "=" && cont [ expression_no_comma ]
  | Var_def_cont -> kind = Punct ',' && cont [ Var_def ]
  | Maybe_else ->
      kind = Keyword_b && value "else"
      && cont [ Push_lex (Form, Else); Statement; Pop_lex ]
  | For_spec ->
      if value "await" then cont [ current ]
      else kind = Punct '(' && cont [ close ')'; For_spec1; Pop_lex ]
  | For_spec1 ->
      if kind = Var then cont [ Var_def; For_spec2 ]
      else if kind = Variable then cont [ For_spec2 ]
      else pass [ For_spec2 ]
  | For_spec2 ->
      if kind = Punct ')' then true
      else if kind = Punct ';' then cont [ current ]
      else if value "in" || value "of" then (
        mark keyword_style;
        cont [ expression; current ])
      else pass [ expression; current ]
  | Function_def body ->
      if value "*" then (
        mark keyword_style;
        cont [ current ])
      else if kind = Variable then (
        register cx;
        cont [ current ])
      else if kind = Punct '(' then
        let tail = if body then [ Statement; Pop_scope ] else [ Pop_scope ] in
        cont
          (Push_scope false :: close ')' :: sep Function_arg ')' :: Pop_lex
         :: Maybe_return_type :: tail)
      else
        ts && value "<"
        && cont [ close '>'; sep Type_param '>'; Pop_lex; current ]
  | Type_name ->
      if kind = Variable then (
        mark (Some "type");
        cont [ current ])
      else value "<" && cont [ close '>'; sep Type_param '>'; Pop_lex ]
  | Function_arg ->
      if value "@" then schedule [ expression; current ];
      if kind = Spread then cont [ current ]
      else if ts && is_modifier value then (
        mark keyword_style;
        cont [ current ])
      else if ts && kind = This then cont [ Maybe_type; Maybe_assign ]
      else pass [ Pattern; Maybe_type; Maybe_assign ]
  | Class_expression ->
      if kind = Variable then (
        register cx;
        cont [ Class_name_after ])
      else pass [ Class_name_after ]
  | Class_name ->
      if kind <> Variable then false
      else (
        register cx;
        cont [ Class_name_after ])
  | Class_name_after ->
      if value "<" then cont [ close '>'; sep Type_param '>'; Pop_lex; current ]
      else if value "extends" || value "implements" || (ts && kind = Punct ',')
      then (
        if value "implements" then mark keyword_style;
        cont [ (if ts then Type_expr else expression); current ])
      else kind = Punct '{' && cont [ close '}'; Class_body; Pop_lex ]
  | Class_body -> (
      let modifier_followed_by_name () =
        if not (whitespace (peek stream)) then false
        else
          let line = S.string stream in
          let at = skip_while line (S.pos stream) whitespace in
          let at = if code line at = char '#' then at + 1 else at in
          word (code line at)
      in
      if
        kind = Async
        || kind = Variable
           && (value "static" || value "get" || value "set"
              || (ts && is_modifier value))
           && modifier_followed_by_name ()
      then (
        mark keyword_style;
        cont [ current ])
      else if kind = Variable || token.style = keyword_style then (
        mark property_style;
        cont [ Class_field; current ])
      else
        match kind with
        | Number | String_token -> cont [ Class_field; current ]
        | Punct '[' ->
            cont [ expression; Maybe_type; expect ']'; Class_field; current ]
        | _ when value "*" ->
            mark keyword_style;
            cont [ current ]
        | Punct '(' when ts -> pass [ Function_def false; current ]
        | Punct (';' | ',') -> cont [ current ]
        | Punct '}' -> true
        | _ when value "@" -> cont [ expression; current ]
        | _ -> false)
  | Class_field ->
      if value "!" || value "?" then cont [ current ]
      else if kind = Punct ':' then cont [ Type_expr; Maybe_assign ]
      else if value "=" then cont [ expression_no_comma ]
      else
        let has_body =
          match state.lexical.outer with
          | Some { info = Interface; _ } -> false
          | _ -> true
        in
        pass [ Function_def has_body ]
  | After_export ->
      if value "*" then (
        mark keyword_style;
        cont [ Maybe_from; expect ';' ])
      else if value "default" then (
        mark keyword_style;
        cont [ expression; expect ';' ])
      else if kind = Punct '{' then
        cont [ sep Export_field '}'; Maybe_from; expect ';' ]
      else pass [ Statement ]
  | Export_field ->
      if value "as" then (
        mark keyword_style;
        cont [ Expect Variable ])
      else kind = Variable && pass [ expression_no_comma; current ]
  | After_import ->
      if kind = String_token then true
      else if kind = Punct '(' then pass [ expression ]
      else if kind = Punct '.' then pass [ maybe_operator ]
      else pass [ Import_spec; Maybe_more_imports; Maybe_from ]
  | Import_spec ->
      if kind = Punct '{' then continue_sep current '}' []
      else (
        if kind = Variable then register cx;
        if value "*" then mark keyword_style;
        cont [ Maybe_as ])
  | Maybe_more_imports -> kind = Punct ',' && cont [ Import_spec; current ]
  | Maybe_as ->
      if not (value "as") then false
      else (
        mark keyword_style;
        cont [ Import_spec ])
  | Maybe_from ->
      if not (value "from") then false
      else (
        mark keyword_style;
        cont [ expression ])
  | Enum_def ->
      pass
        [
          push Form;
          Pattern;
          expect '{';
          close '}';
          sep Enum_member '}';
          Pop_lex;
          Pop_lex;
        ]
  | Enum_member -> pass [ Pattern; Maybe_assign ]
  | Maybe_catch_binding -> kind = Punct '(' && cont [ Function_arg; expect ')' ]
  | Expect wanted ->
      if kind = wanted then true
      else if wanted = Punct ';' || is_closing kind then false
      else cont [ current ]
  | Push_lex _ | Pop_lex | Push_scope _ | Pop_scope ->
      run_action cx current;
      false

let parse state stream dialect token =
  let cx = { state; stream; dialect; token; marked = None } in
  if state.lexical.align = Pending then state.lexical.align <- Aligned;
  let rec run () =
    let step =
      match state.continuations with
      | next :: rest ->
          state.continuations <- rest;
          next
      | [] -> if is_json dialect then expression else Statement
    in
    if not (parsed cx step) then run ()
  in
  let rec finish () =
    match state.continuations with
    | step :: rest when is_action step ->
        state.continuations <- rest;
        run_action cx step;
        finish ()
    | _ -> ()
  in
  run ();
  finish ();
  match cx.marked with
  | Some _ as marked -> marked
  | None
    when token.kind = Variable
         && (at_scope token.value state.locals
            || in_scope token.value state.scope) ->
      Some "variableName.local"
  | None -> token.style

let start_state indent_unit =
  {
    tokenizer = Base;
    last_kind = Sof;
    continuations = [];
    lexical =
      {
        indented = -indent_unit;
        column = 0;
        lex_kind = Block;
        info = Plain;
        align = Unaligned;
        outer = None;
      };
    locals = [];
    scope = None;
    indented = 0;
    fat_arrow_at = None;
    cache = None;
  }

(* The upstream default copy shares lexical nodes. In particular, it shares
   pending alignment when the caller copies in the middle of a line. *)
let copy_state state = { state with cache = None }

let token dialect stale stream state =
  if S.sol stream then (
    if state.lexical.align = Pending then state.lexical.align <- Unaligned;
    state.indented <- S.indentation stream;
    find_fat_arrow dialect stream state);
  if state.tokenizer <> Comment && S.eat_space stream then None
  else
    let token =
      match state.tokenizer with
      | Base -> scan_base dialect stream state !stale
      | String quote -> scan_string dialect stream state quote
      | Comment -> scan_comment stream state
      | Quasi -> scan_quasi stream state
    in
    stale := token;
    if token.kind = Comment_token then token.style
    else (
      state.last_kind <-
        (if token.kind = Operator && (value_is token "++" || value_is token "--")
         then Incdec
         else token.kind);
      parse state stream dialect token)

let indent state text ~unit_width =
  let is_word_at word start =
    matches_at text start word
    && not (ascii_word (code text (start + String.length word)))
  in
  match state.tokenizer with
  | Comment | Quasi -> None
  | String _ -> Some 0
  | Base ->
      let first = code text 0 in
      let last_operator =
        state.last_kind = Operator || state.last_kind = Punct ','
      in
      let pop lexical = Option.value lexical.outer ~default:lexical in
      let rec skip_pending lexical = function
        | Pop_lex :: rest -> skip_pending (pop lexical) rest
        | (Maybe_else | Pop_scope) :: rest -> skip_pending lexical rest
        | _ -> lexical
      in
      let lexical =
        if is_word_at "else" (skip_while text 0 whitespace) then state.lexical
        else skip_pending state.lexical state.continuations
      in
      let done_with_expression =
        match state.continuations with
        | Maybe_operator _ :: _ -> not (one_of ",.=+-*:?[\x28" first)
        | _ -> false
      in
      let rec finish_statement lexical =
        match (lexical.lex_kind, lexical.outer) with
        | (Form | Stat), Some outer
          when first = char '}' || done_with_expression ->
            finish_statement outer
        | _ -> lexical
      in
      let lexical = finish_statement lexical in
      let closing =
        match lexical.lex_kind with Close c -> first = char c | _ -> false
      in
      Some
        (match lexical.lex_kind with
        | Vardef ->
            let extra =
              match lexical.info with
              | Declaration (Var_decl | Let_decl) when last_operator -> 4
              | Declaration Const_decl when last_operator -> 6
              | _ -> 0
            in
            lexical.indented + extra
        | Form when first = char '{' -> lexical.indented
        | Form -> lexical.indented + unit_width
        | Stat ->
            let continued =
              last_operator || operator_unit first || one_of ",." first
            in
            lexical.indented + if continued then unit_width else 0
        | _ when lexical.info = Switch_body && not closing ->
            let levels =
              if is_word_at "case" 0 || is_word_at "default" 0 then 1 else 2
            in
            lexical.indented + (levels * unit_width)
        | _ when lexical.align = Aligned ->
            lexical.column + if closing then 0 else 1
        | _ -> lexical.indented + if closing then 0 else unit_width)

let indent_input = Mode.regexp {|^\s*(?:case .*?:|default:|\{|\})$|}

let make dialect name =
  (* Upstream remembers the last lexer type/value in each mode instance when
     confronted with a code unit outside every token rule. *)
  let stale = ref unknown in
  let language_data =
    let indent_on_input = Mode.test indent_input in
    let close_brackets = [ "("; "["; "{"; "'"; "\""; "\x60" ] in
    let line = if is_json dialect then None else Some "//" in
    let block = if is_json dialect then None else Some ("/*", "*/") in
    Mode.data ?line ?block ~indent_on_input ~close_brackets ~word_chars:"$" []
  in
  Mode.Parser.create ~name ~start_state ~copy_state ~indent ~language_data
    (token dialect stale)

let javascript = make Javascript "javascript"
let json = make Json "json"
let jsonld = make Jsonld "json"
let typescript = make Typescript "typescript"
