(* Ported from @codemirror/legacy-modes mode/haxe.js at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

let code_at text pos =
  if pos < 0 || pos >= Text.length text then -1 else Text.get text pos

let peek stream = code_at (Stream.string stream) (Stream.pos stream)

let eat stream unit =
  let pos = Stream.pos stream in
  if code_at (Stream.string stream) pos <> unit then false
  else (
    Stream.set_pos stream (pos + 1);
    true)

let is_upper unit = unit >= Char.code 'A' && unit <= Char.code 'Z'
let is_lower unit = unit >= Char.code 'a' && unit <= Char.code 'z'
let is_letter unit = is_upper unit || is_lower unit
let is_digit unit = unit >= Char.code '0' && unit <= Char.code '9'
let is_word unit = is_letter unit || is_digit unit || unit = Char.code '_'

let is_hex unit =
  is_digit unit
  || (unit >= Char.code 'A' && unit <= Char.code 'F')
  || (unit >= Char.code 'a' && unit <= Char.code 'f')

let is_type_unit unit =
  is_word unit || unit = Char.code '<' || unit = Char.code '>'

let is_operator = function
  | 43 | 45 | 42 | 38 | 37 | 61 | 60 | 62 | 33 | 63 | 124 -> true
  | _ -> false

let is_regexp_flag = function 103 | 105 | 109 | 115 | 117 -> true | _ -> false

let rec scan_while line test pos =
  if test (code_at line pos) then scan_while line test (pos + 1) else pos

let eat_while stream test =
  Stream.set_pos stream
    (scan_while (Stream.string stream) test (Stream.pos stream))

let scan_unescaped stream delimiter =
  let line = Stream.string stream in
  let length = Text.length line in
  let rec scan pos escaped =
    if pos >= length then (
      Stream.set_pos stream pos;
      false)
    else
      let unit = Text.get line pos in
      if unit = delimiter && not escaped then (
        Stream.set_pos stream (pos + 1);
        true)
      else scan (pos + 1) ((not escaped) && unit = Char.code '\\')
  in
  scan (Stream.pos stream) false

let decimal_tail stream =
  let line = Stream.string stream in
  let whole = scan_while line is_digit (Stream.pos stream) in
  let fraction =
    if code_at line whole <> Char.code '.' then whole
    else
      let stop = scan_while line is_digit (whole + 1) in
      (* The optional fraction's negative lookahead backtracks by one digit
         when the longest fraction would end immediately before a dot. *)
      if code_at line stop <> Char.code '.' then stop
      else if stop > whole + 1 then stop - 1
      else whole
  in
  let stop =
    match code_at line fraction with
    | 69 | 101 ->
        let first =
          match code_at line (fraction + 1) with
          | 43 | 45 -> fraction + 2
          | _ -> fraction + 1
        in
        let last = scan_while line is_digit first in
        if first < last then last else fraction
    | _ -> fraction
  in
  Stream.set_pos stream stop

type operator = Assignment | Wildcard | Update | In | Other

type token =
  | Punct of char
  | Operator of operator
  | Variable of Text.t
  | Type of Text.t
  | Attr
  | Atom
  | Number
  | String
  | Regexp
  | Comment
  | Meta
  | Keyword
  | Test_keyword
  | Body_keyword
  | Flow_keyword
  | New
  | Var
  | Function
  | For
  | Switch
  | Case
  | Default
  | Catch
  | Import
  | Typedef

let style = function
  | Punct _ | Operator (Assignment | Wildcard | Update | Other) -> None
  | Operator In
  | Keyword | Test_keyword | Body_keyword | Flow_keyword | New | Var | Function
  | For | Switch | Case | Default | Catch | Import | Typedef ->
      Some "keyword"
  | Variable _ -> Some "variable"
  | Type _ -> Some "type"
  | Attr -> Some "attribute"
  | Atom -> Some "atom"
  | Number -> Some "number"
  | String -> Some "string"
  | Regexp -> Some "string.special"
  | Comment -> Some "comment"
  | Meta -> Some "meta"

let keywords =
  let table = Array.make 128 [] in
  let add (word, token) =
    let unit = Char.code word.[0] in
    table.(unit) <- (Mode.text word, token) :: table.(unit)
  in
  List.iter add
    [
      ("if", Test_keyword);
      ("while", Test_keyword);
      ("else", Body_keyword);
      ("do", Body_keyword);
      ("try", Body_keyword);
      ("return", Flow_keyword);
      ("break", Flow_keyword);
      ("continue", Flow_keyword);
      ("new", New);
      ("throw", Flow_keyword);
      ("var", Var);
      ("inline", Attr);
      ("static", Attr);
      ("public", Attr);
      ("private", Attr);
      ("using", Import);
      ("import", Import);
      ("function", Function);
      ("catch", Catch);
      ("for", For);
      ("switch", Switch);
      ("case", Case);
      ("default", Default);
      ("in", Operator In);
      ("cast", Keyword);
      ("macro", Keyword);
      ("untyped", Keyword);
      ("callback", Keyword);
      ("never", Keyword);
      ("trace", Keyword);
      ("class", Typedef);
      ("abstract", Typedef);
      ("enum", Typedef);
      ("interface", Typedef);
      ("typedef", Typedef);
      ("extends", Typedef);
      ("implements", Typedef);
      ("dynamic", Typedef);
      ("true", Atom);
      ("false", Atom);
      ("null", Atom);
    ];
  table

let default_types =
  List.map Mode.text
    [ "Int"; "Float"; "String"; "Void"; "Std"; "Bool"; "Dynamic"; "Array" ]

let special_this = Mode.text "this"
let in_keyword = Mode.text "in"

type tokenizer = Base | Quoted of int | Block_comment
type alignment = Unset | Aligned | Unaligned

type indentation =
  | Root
  | Declaration_indent
  | Form_indent
  | Statement_indent
  | Delimiter_indent of char
  | Switch_indent

type lexical = {
  kind : indentation;
  column : int;
  indented : int;
  mutable alignment : alignment;
  previous : lexical option;
}

type lexical_action = Push of indentation | Pop | Leave_scope

type continuation =
  | Lex of lexical_action
  | Enter_scope
  | Statement
  | Expression
  | Maybe_expression
  | Maybe_operator
  | Maybe_attribute
  | Import_def
  | Type_def
  | Maybe_label
  | Property
  | Object_property
  | List_first of continuation * char
  | List_next of continuation * char
  | Expect of char
  | Block
  | Var_def
  | Var_initializer
  | For_binding
  | For_in
  | Function_def
  | Type_use
  | Type_string
  | Type_property
  | Function_arg

type scope = { bindings : Text.t list; enclosing : scope option }

type haxe_state = {
  mutable tokenizer : tokenizer;
  mutable regexp_allowed : bool;
  mutable keyword_allowed : bool;
  mutable continuations : continuation list;
  mutable lexical : lexical;
  mutable use_default_types : bool;
  mutable scope : scope option;
  mutable locals : Text.t list;
  mutable indented : int;
}

let start_haxe unit =
  {
    tokenizer = Base;
    regexp_allowed = true;
    keyword_allowed = true;
    continuations = [];
    lexical =
      {
        kind = Root;
        column = 0;
        indented = -unit;
        alignment = Unaligned;
        previous = None;
      };
    use_default_types = true;
    scope = None;
    locals = [];
    indented = 0;
  }

(* The upstream copy shares lexical frames. The continuation stack and
   scope bindings are immutable, so copying their pointers is sufficient. *)
let copy_haxe state = { state with continuations = state.continuations }

let lex_string stream state quote =
  if scan_unescaped stream quote then state.tokenizer <- Base;
  String

let lex_comment stream state =
  let line = Stream.string stream in
  let length = Text.length line in
  let rec scan pos star =
    if pos >= length then Stream.set_pos stream pos
    else
      match Text.get line pos with
      | 47 when star ->
          Stream.set_pos stream (pos + 1);
          state.tokenizer <- Base
      | unit -> scan (pos + 1) (unit = 42)
  in
  scan (Stream.pos stream) false;
  Comment

let lex_operator stream first =
  let line = Stream.string stream in
  let start = Stream.pos stream in
  let rec scan pos previous update =
    let unit = code_at line pos in
    if is_operator unit then
      scan (pos + 1) unit
        (update || (unit = previous && (unit = 43 || unit = 45)))
    else (
      Stream.set_pos stream pos;
      if update then Update
      else if pos = start && first = Char.code '=' then Assignment
      else if pos = start && first = Char.code '*' then Wildcard
      else Other)
  in
  Operator (scan start first false)

let lex_base stream state =
  let first = peek stream in
  if first >= 0 then Stream.set_pos stream (Stream.pos stream + 1);
  match first with
  | 34 | 39 ->
      state.tokenizer <- Quoted first;
      lex_string stream state first
  | 91 | 93 | 123 | 125 | 40 | 41 | 44 | 59 | 58 | 46 -> Punct (Char.chr first)
  | 48 when eat stream 120 || eat stream 88 ->
      eat_while stream is_hex;
      Number
  | unit when is_digit unit || (unit = 45 && is_digit (peek stream)) ->
      if unit = 45 then Stream.set_pos stream (Stream.pos stream + 1);
      decimal_tail stream;
      Number
  | 126 when state.regexp_allowed && eat stream 47 ->
      ignore (scan_unescaped stream 47);
      eat_while stream is_regexp_flag;
      Regexp
  | 47 ->
      if eat stream 42 then (
        state.tokenizer <- Block_comment;
        lex_comment stream state)
      else if eat stream 47 then (
        Stream.skip_to_end stream;
        Comment)
      else lex_operator stream first
  | 35 ->
      Stream.skip_to_end stream;
      Meta
  | 64 ->
      ignore (eat stream 58);
      eat_while stream is_word;
      Meta
  | unit when is_operator unit -> lex_operator stream first
  | unit when is_upper unit ->
      eat_while stream is_type_unit;
      Type (Stream.current stream)
  | _ ->
      eat_while stream is_word;
      let word = Stream.current stream in
      if state.keyword_allowed && Text.length word > 0 then
        let initial = Text.get word 0 in
        if initial < Array.length keywords then
          match
            List.find_opt
              (fun (keyword, _) -> Text.equal word keyword)
              keywords.(initial)
          with
          | Some (_, token) -> token
          | None -> Variable word
        else Variable word
      else Variable word

let enter_scope state =
  if Option.is_none state.scope then state.locals <- [ special_this ];
  state.scope <- Some { bindings = state.locals; enclosing = state.scope }

let apply_lexical state stream = function
  | Push kind ->
      state.lexical <-
        {
          kind;
          column = Stream.column stream;
          indented = state.indented;
          alignment = Unset;
          previous = Some state.lexical;
        }
  | Pop -> (
      let lexical = state.lexical in
      match lexical.previous with
      | None -> ()
      | Some previous ->
          if lexical.kind = Delimiter_indent ')' then
            state.indented <- lexical.indented;
          state.lexical <- previous)
  | Leave_scope -> (
      match state.scope with
      | None -> ()
      | Some { bindings; enclosing } ->
          state.locals <- bindings;
          state.scope <- enclosing)

let rec contains word = function
  | [] -> false
  | head :: tail -> Text.equal word head || contains word tail

let register state word =
  if Option.is_none state.scope then false
  else (
    if not (contains word state.locals) then
      state.locals <- Text.compact word :: state.locals;
    true)

let push_form = Lex (Push Form_indent)
let push_stat = Lex (Push Statement_indent)
let push_paren = Lex (Push (Delimiter_indent ')'))
let push_brace = Lex (Push (Delimiter_indent '}'))
let push_bracket = Lex (Push (Delimiter_indent ']'))
let pop = Lex Pop
let leave_scope = Lex Leave_scope

let parse_haxe state stream token =
  if state.lexical.alignment = Unset then state.lexical.alignment <- Aligned;
  let rec drain = function
    | Lex action :: rest ->
        apply_lexical state stream action;
        drain rest
    | rest -> rest
  in
  let finish pending marked =
    state.continuations <- drain pending;
    match (marked, token) with
    | Some _, _ -> marked
    | None, Variable name when contains name state.locals ->
        Some "variableName.local"
    | None, Variable name
      when state.use_default_types && contains name default_types ->
        Some "variableName.special"
    | _ -> style token
  in
  let consume pending = finish pending None in
  let definition name pending =
    finish pending (if register state name then Some "def" else None)
  in
  let rec run pending =
    let next, rest =
      match pending with [] -> (Statement, []) | next :: rest -> (next, rest)
    in
    match (next, token) with
    | Lex action, _ ->
        apply_lexical state stream action;
        run rest
    | Enter_scope, _ ->
        enter_scope state;
        run rest
    | Expect wanted, Punct unit when wanted = unit -> consume rest
    | Expect ';', _ -> run rest
    | Expect _, _ -> consume pending
    | Statement, Var ->
        consume
          (Lex (Push Declaration_indent) :: Var_def :: Expect ';' :: pop :: rest)
    | Statement, Test_keyword ->
        consume (push_form :: Expression :: Statement :: pop :: rest)
    | Statement, Body_keyword -> consume (push_form :: Statement :: pop :: rest)
    | Statement, Punct '{' ->
        consume
          (push_brace :: Enter_scope :: Block :: pop :: leave_scope :: rest)
    | Statement, Punct ';' -> consume rest
    | Statement, Attr -> consume (Maybe_attribute :: rest)
    | Statement, Function -> consume (Function_def :: rest)
    | Statement, For ->
        consume
          (push_form :: Expect '(' :: push_paren :: For_binding :: Expect ')'
         :: pop :: Statement :: pop :: rest)
    | Statement, Variable _ -> consume (push_stat :: Maybe_label :: rest)
    | Statement, Switch ->
        consume
          (push_form :: Expression :: Lex (Push Switch_indent) :: Expect '{'
         :: Block :: pop :: pop :: rest)
    | Statement, Case -> consume (Expression :: Expect ':' :: rest)
    | Statement, Default -> consume (Expect ':' :: rest)
    | Statement, Catch ->
        consume
          (push_form :: Enter_scope :: Expect '(' :: Function_arg :: Expect ')'
         :: Statement :: pop :: leave_scope :: rest)
    | Statement, Import -> consume (Import_def :: Expect ';' :: rest)
    | Statement, Typedef -> consume (Type_def :: rest)
    | Statement, _ -> run (push_stat :: Expression :: Expect ';' :: pop :: rest)
    | Expression, (Atom | Number | Variable _ | String | Regexp | Type _) ->
        consume (Maybe_operator :: rest)
    | Expression, Function -> consume (Function_def :: rest)
    | Expression, (Flow_keyword | New) -> consume (Maybe_expression :: rest)
    | Expression, Punct '(' ->
        consume
          (push_paren :: Maybe_expression :: Expect ')' :: pop :: Maybe_operator
         :: rest)
    | Expression, Operator _ -> consume (Expression :: rest)
    | Expression, Punct '[' ->
        consume
          (push_bracket
          :: List_first (Maybe_expression, ']')
          :: pop :: Maybe_operator :: rest)
    | Expression, Punct '{' ->
        consume
          (push_brace
          :: List_first (Object_property, '}')
          :: pop :: Maybe_operator :: rest)
    | Expression, _ -> consume rest
    | Maybe_expression, Punct (';' | '}' | ')' | ']' | ',') -> run rest
    | Maybe_expression, _ -> run (Expression :: rest)
    | Maybe_operator, Operator Update -> consume (Maybe_operator :: rest)
    | Maybe_operator, (Operator _ | Punct ':') -> consume (Expression :: rest)
    | Maybe_operator, Punct '(' ->
        consume
          (push_paren
          :: List_first (Expression, ')')
          :: pop :: Maybe_operator :: rest)
    | Maybe_operator, Punct '.' -> consume (Property :: Maybe_operator :: rest)
    | Maybe_operator, Punct '[' ->
        consume
          (push_bracket :: Expression :: Expect ']' :: pop :: Maybe_operator
         :: rest)
    | Maybe_attribute, Attr -> consume (Maybe_attribute :: rest)
    | Maybe_attribute, Function -> consume (Function_def :: rest)
    | Maybe_attribute, Var -> consume (Var_def :: rest)
    | (Import_def | Type_def), Variable word when is_upper (code_at word 0) ->
        (* The upstream list representation replaces the default array on the
           first registration. Imported-type highlighting only reads arrays. *)
        state.use_default_types <- false;
        consume rest
    | Import_def, (Variable _ | Punct '.' | Operator Wildcard) ->
        consume (Import_def :: rest)
    | Type_def, Type word when is_upper (code_at word 0) -> consume rest
    | Maybe_label, Punct ':' -> consume (pop :: Statement :: rest)
    | Maybe_label, _ -> run (Maybe_operator :: Expect ';' :: pop :: rest)
    | Property, Variable _ -> finish rest (Some "property")
    | Object_property, Variable _ ->
        finish (Expect ':' :: Expression :: rest) (Some "property")
    | Object_property, (Atom | Number | String | Regexp) ->
        consume (Expect ':' :: Expression :: rest)
    | List_first (_, closing), Punct unit when closing = unit -> consume rest
    | List_first (item, closing), _ ->
        run (item :: List_next (item, closing) :: rest)
    | List_next (item, _), Punct ',' -> consume (item :: next :: rest)
    | List_next (_, closing), Punct unit when closing = unit -> consume rest
    | List_next (_, closing), _ -> consume (Expect closing :: rest)
    | Block, Punct '}' -> consume rest
    | Block, _ -> run (Statement :: Block :: rest)
    | Var_def, Variable word ->
        definition word (Type_use :: Var_initializer :: rest)
    | Var_def, _ -> consume rest
    | Var_initializer, Operator Assignment ->
        consume (Expression :: Var_initializer :: rest)
    | Var_initializer, Punct ',' -> consume (Var_def :: rest)
    | For_binding, Variable word ->
        definition word (For_in :: Expression :: rest)
    | For_in, Operator In -> consume rest
    | For_in, Variable word when Text.equal word in_keyword -> consume rest
    | Function_def, (Variable word | Type word) ->
        definition word (Function_def :: rest)
    | Function_def, New -> consume (Function_def :: rest)
    | Function_def, Punct '(' ->
        consume
          (push_paren :: Enter_scope
          :: List_first (Function_arg, ')')
          :: pop :: Type_use :: Statement :: leave_scope :: rest)
    | Type_use, Punct ':' -> consume (Type_string :: rest)
    | Type_string, (Type _ | Variable _) -> consume rest
    | Type_string, Punct '{' ->
        consume (push_brace :: List_first (Type_property, '}') :: pop :: rest)
    | Type_property, Variable _ -> consume (Type_use :: rest)
    | Function_arg, Variable word -> definition word (Type_use :: rest)
    | ( ( Maybe_operator | Maybe_attribute | Import_def | Type_def | Property
        | Object_property | Var_initializer | For_binding | For_in
        | Function_def | Type_use | Type_string | Type_property | Function_arg
          ),
        _ ) ->
        run rest
  in
  run state.continuations

let token_haxe stream state =
  if Stream.sol stream then (
    if state.lexical.alignment = Unset then state.lexical.alignment <- Unaligned;
    state.indented <- Stream.indentation stream);
  if Stream.eat_space stream then None
  else
    let token =
      match state.tokenizer with
      | Base -> lex_base stream state
      | Quoted quote -> lex_string stream state quote
      | Block_comment -> lex_comment stream state
    in
    match token with
    | Comment -> style token
    | _ ->
        state.regexp_allowed <-
          (match token with
          | Operator _ | Flow_keyword | New
          | Punct ('[' | '{' | '}' | '(' | ',' | ';' | ':') ->
              true
          | _ -> false);
        state.keyword_allowed <-
          (match token with Punct '.' -> false | _ -> true);
        parse_haxe state stream token

let is_switch_label text =
  let is_word_prefix word =
    let length = String.length word in
    let rec scan pos =
      if pos = length then not (is_word (code_at text pos))
      else code_at text pos = Char.code word.[pos] && scan (pos + 1)
    in
    scan 0
  in
  is_word_prefix "case" || is_word_prefix "default"

let indent_haxe state text ~unit_width =
  match state.tokenizer with
  | Quoted _ | Block_comment -> Some 0
  | Base ->
      let first = code_at text 0 in
      let lexical = state.lexical in
      let lexical =
        if lexical.kind = Statement_indent && first = 125 then
          Option.value ~default:lexical lexical.previous
        else lexical
      in
      let closing =
        match lexical.kind with
        | Delimiter_indent unit -> first = Char.code unit
        | Switch_indent -> first = 125
        | _ -> false
      in
      Some
        (match lexical.kind with
        | Declaration_indent -> lexical.indented + 4
        | Form_indent when first = 123 -> lexical.indented
        | Statement_indent | Form_indent -> lexical.indented + unit_width
        | Switch_indent when not closing ->
            lexical.indented
            + if is_switch_label text then unit_width else 2 * unit_width
        | _ when lexical.alignment = Aligned ->
            lexical.column + if closing then 0 else 1
        | _ -> lexical.indented + if closing then 0 else unit_width)

let haxe =
  let indent_on_input = Mode.test (Mode.regexp {|^\s*[{}]$|}) in
  let data = Mode.data ~line:"//" ~block:("/*", "*/") ~indent_on_input [] in
  Mode.Parser.create ~name:"haxe" ~start_state:start_haxe ~copy_state:copy_haxe
    ~indent:indent_haxe ~language_data:data token_haxe

type hxml_state = { mutable in_string : bool }

let single_quote = Mode.text "'"

let token_hxml stream state =
  match peek stream with
  | 35 ->
      Stream.skip_to_end stream;
      Some "comment"
  | 45 when Stream.sol stream ->
      Stream.set_pos stream 1;
      let double_dash = eat stream 45 in
      (* The upstream [define] flag is write-only. *)
      let define = eat stream 68 in
      eat_while stream is_letter;
      if define then Some "keyword c"
      else if double_dash then Some "keyword a"
      else Some "variable-2"
  | first ->
      if first = 39 && not state.in_string then (
        state.in_string <- true;
        Stream.set_pos stream (Stream.pos stream + 1));
      if state.in_string then (
        if Stream.skip_to stream single_quote then (
          Stream.set_pos stream (Stream.pos stream + 1);
          state.in_string <- false)
        else Stream.skip_to_end stream;
        Some "string")
      else (
        if first >= 0 then Stream.set_pos stream (Stream.pos stream + 1);
        None)

let hxml =
  Mode.Parser.create ~name:"hxml"
    ~start_state:(fun _ -> { in_string = false })
    ~copy_state:(fun state -> { in_string = state.in_string })
    ~language_data:(Mode.data ~line:"#" []) token_hxml
