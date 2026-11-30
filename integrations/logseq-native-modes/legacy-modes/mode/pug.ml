(* Ported from @codemirror/legacy-modes mode/pug.js at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2022 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text
module Regexp = Codemirror_regexp

let code text index =
  if index < 0 || index >= Text.length text then -1 else Text.get text index

let peek stream = code (Stream.string stream) (Stream.pos stream)
let advance stream = Stream.set_pos stream (Stream.pos stream + 1)

let ascii_word unit =
  (unit >= 48 && unit <= 57)
  || (unit >= 65 && unit <= 90)
  || unit = 95
  || (unit >= 97 && unit <= 122)

let closing = function
  | 40 -> Some 41
  | 91 -> Some 93
  | 123 -> Some 125
  | _ -> None

let ascii_equal text literal =
  let length = String.length literal in
  let rec loop index =
    index = length
    || (Text.get text index = Char.code literal.[index] && loop (index + 1))
  in
  Text.length text = length && loop 0

(* The upstream boundary probe parses an accumulated [var x <attribute>]
   function body. Track its expression prefix incrementally. Styles come from
   the JavaScript mode, which also resolves slash as division or regexp. *)
module Attribute_value = struct
  type phase =
    | Empty
    | Operand
    | Comma of bool
    | Value
    | Method_name
    | Member
    | New
    | New_target
    | Import
    | Assignment_operator
    | Arrow
    | Arrow_body
    | Function_head
    | Function_body
    | Class_head
    | Invalid

  type expression = { phase : phase; conditional : int }

  type group =
    | Parens
    | Arguments
    | Array
    | Index
    | Object
    | Body
    | Parameters
    | Template

  type quote = { unit : int; escape : bool }
  type comment = None_open | Block | Line
  type declaration = Fresh | Uninitialized | Initialized

  type t = {
    declaration : declaration;
    expression : expression;
    groups : (group * int * expression) list;
    quote : quote option;
    comment : comment;
  }

  let empty = { phase = Empty; conditional = 0 }

  let start =
    {
      declaration = Fresh;
      expression = empty;
      groups = [];
      quote = None;
      comment = None_open;
    }

  let phase state phase =
    { state with expression = { state.expression with phase } }

  let needs_operand = function
    | Empty | Operand | Comma _ | Arrow_body | New -> true
    | _ -> false

  let is_value = function Value | Method_name -> true | _ -> false

  let in_group group state =
    match state.groups with
    | (current, _, _) :: _ -> current = group
    | [] -> false

  let complete state =
    state.groups = [] && state.quote = None && state.comment <> Block
    && state.expression.conditional = 0
    &&
    match state.expression.phase with
    | Empty -> state.declaration <> Initialized
    | Value | Comma true -> true
    | _ -> false

  let open_group state group close =
    {
      state with
      groups = (group, close, state.expression) :: state.groups;
      expression = empty;
    }

  let close_group state unit =
    match state.groups with
    | (group, close, outer) :: groups when close = unit ->
        let inner = state.expression in
        let next =
          match (group, inner.phase) with
          | _, _ when outer.phase = Invalid -> Invalid
          | Body, _ -> Value
          | _, _ when inner.conditional <> 0 -> Invalid
          | Parameters, (Empty | Value | Comma _) -> Function_body
          | Parens, (Empty | Comma true) -> Arrow
          | Array, (Empty | Value | Comma _) -> Value
          | (Object | Arguments), (Empty | Value | Method_name | Comma true) ->
              Value
          | (Parens | Index), Value -> Value
          | Template, Value -> Operand
          | _ -> Invalid
        in
        let quote =
          if group = Template then Some { unit = 96; escape = false } else None
        in
        { state with groups; expression = { outer with phase = next }; quote }
    | _ -> phase state Invalid

  let atom state =
    match state.expression.phase with
    | Empty | Operand | Comma _ | Member | Arrow_body | New | Method_name ->
        phase state Value
    | Function_head | Class_head | Invalid -> state
    | _ -> phase state Invalid

  let scan_quote state quote token from =
    let length = Text.length token in
    let rec loop index escape =
      if index = length then { state with quote = Some { quote with escape } }
      else
        match Text.get token index with
        | _ when escape -> loop (index + 1) false
        | 92 -> loop (index + 1) true
        | unit when unit = quote.unit ->
            let state = { state with quote = None } in
            if index + 1 = length then atom state else phase state Invalid
        | 36 when quote.unit = 96 && code token (index + 1) = 123 ->
            open_group { state with quote = None } Template 125
        | _ -> loop (index + 1) false
    in
    loop from quote.escape

  let block_ends token from =
    let length = Text.length token in
    length - from >= 2
    && code token (length - 2) = 42
    && code token (length - 1) = 47

  let regexp_closed token =
    let length = Text.length token in
    let rec scan index escape in_class =
      index < length
      &&
      match Text.get token index with
      | _ when escape -> scan (index + 1) false in_class
      | 92 -> scan (index + 1) true in_class
      | 91 -> scan (index + 1) false true
      | 93 -> scan (index + 1) false false
      | 47 when not in_class -> true
      | _ -> scan (index + 1) false in_class
    in
    scan 1 false false

  let valid_number token =
    let digit =
      match (code token 0, code token 1) with
      | 48, (88 | 120) ->
          fun n ->
            (n >= 48 && n <= 57) || (n >= 65 && n <= 70) || (n >= 97 && n <= 102)
      | 48, (79 | 111) -> fun n -> n >= 48 && n <= 55
      | 48, (66 | 98) -> fun n -> n = 48 || n = 49
      | _ -> fun n -> n >= 48 && n <= 57
    in
    let rec check index =
      index = Text.length token
      || (code token index <> 95
         || (digit (code token (index - 1)) && digit (code token (index + 1))))
         && check (index + 1)
    in
    check 0

  let operator state token followed_by_equal =
    let current = state.expression.phase in
    if current = Assignment_operator && ascii_equal token "=" then
      phase state Operand
    else if
      is_value current && followed_by_equal
      && List.exists (ascii_equal token)
           [ "&&"; "||"; "??"; "**"; "<<"; ">>"; ">>>" ]
    then phase state Assignment_operator
    else if ascii_equal token "?" && is_value current then
      {
        state with
        expression =
          { phase = Operand; conditional = state.expression.conditional + 1 };
      }
    else if ascii_equal token "=>" && (current = Arrow || is_value current) then
      phase state Arrow_body
    else if ascii_equal token "++" || ascii_equal token "--" then
      if is_value current || needs_operand current then state
      else phase state Invalid
    else if ascii_equal token "@" || ascii_equal token "~=" then
      phase state Invalid
    else if
      is_value current
      || needs_operand current
         && (ascii_equal token "+" || ascii_equal token "-"
           || ascii_equal token "!" || ascii_equal token "~")
    then phase state Operand
    else phase state Invalid

  let keyword state token =
    let current = state.expression.phase in
    if current = New_target then
      if ascii_equal token "target" then phase state Value
      else phase state Invalid
    else if current = Member || current = Class_head then atom state
    else if ascii_equal token "function" && needs_operand current then
      phase state Function_head
    else if ascii_equal token "class" && needs_operand current then
      phase state Class_head
    else if ascii_equal token "new" && needs_operand current then
      phase state New
    else if ascii_equal token "import" && needs_operand current then
      phase state Import
    else if List.exists (ascii_equal token) [ "typeof"; "void"; "delete" ] then
      if needs_operand current then phase state Operand else phase state Invalid
    else if List.exists (ascii_equal token) [ "in"; "instanceof" ] then
      if is_value current then phase state Operand else phase state Invalid
    else if
      List.exists (ascii_equal token)
        [ "async"; "yield"; "await"; "this"; "let" ]
    then atom state
    else phase state Invalid

  let add_expression state style token followed_by_equal =
    let current = state.expression.phase in
    let first = code token 0 in
    match closing first with
    | Some close when Text.length token = 1 ->
        let group =
          match (first, current, state.groups) with
          | _, _, (Body, _, _) :: _ -> Body
          | 40, Function_head, _ -> Parameters
          | 40, (Value | Member | Method_name | Import), _ -> Arguments
          | 40, _, _ when needs_operand current -> Parens
          | 91, (Value | Member), _ -> Index
          | 91, _, _ when needs_operand current -> Array
          | 123, (Function_body | Class_head | Arrow_body), _ -> Body
          | 123, Value, (Object, _, _) :: _ -> Body
          | 123, _, _ when needs_operand current -> Object
          | _ -> Body
        in
        let state =
          if
            group = Body && current <> Function_body && current <> Class_head
            && current <> Arrow_body
            && (not (in_group Body state))
            && not (current = Value && in_group Object state)
          then phase state Invalid
          else state
        in
        open_group state group close
    | _ when first = 125 && in_group Template state -> (
        let state = close_group state first in
        match state.quote with
        | None -> state
        | Some quote -> scan_quote state quote token 1)
    | _ when List.exists (ascii_equal token) [ ")"; "]"; "}" ] ->
        close_group state first
    | _ when in_group Body state -> state
    | _ when current = Invalid -> state
    | _ when ascii_equal token "." || ascii_equal token "?." ->
        if is_value current then phase state Member
        else if current = Class_head then state
        else if current = New && ascii_equal token "." then
          phase state New_target
        else phase state Invalid
    | _ when ascii_equal token "," ->
        if is_value current || in_group Array state then
          phase state (Comma (is_value current))
        else phase state Invalid
    | _
      when ascii_equal token ";" && current = Value && state.groups = []
           && state.expression.conditional = 0 ->
        state
    | _ when ascii_equal token ":" -> (
        let conditional = state.expression.conditional in
        if not (is_value current) then phase state Invalid
        else if conditional > 0 then
          {
            state with
            expression = { phase = Operand; conditional = conditional - 1 };
          }
        else
          match state.groups with
          | (Object, _, _) :: _ -> phase state Operand
          | _ -> phase state Invalid)
    | _ when ascii_equal token "..." ->
        if needs_operand current && state.groups <> [] then phase state Operand
        else phase state Invalid
    | _
      when ascii_equal token "*"
           && (current = Function_head || in_group Object state) ->
        state
    | _ -> (
        match style with
        | Some "keyword" -> keyword state token
        | Some "operator" -> operator state token followed_by_equal
        | Some "string" when first = 34 || first = 39 ->
            scan_quote state { unit = first; escape = false } token 1
        | Some "string.special" when first = 96 ->
            if current = Value then
              scan_quote (phase state Operand)
                { unit = first; escape = false }
                token 1
            else scan_quote state { unit = first; escape = false } token 1
        | Some "string.special" when first = 47 ->
            if regexp_closed token then atom state else phase state Invalid
        | Some "number" when not (valid_number token) -> phase state Invalid
        | Some "property"
          when in_group Object state && needs_operand current
               && List.exists (ascii_equal token) [ "get"; "set"; "async" ] ->
            phase state Method_name
        | Some
            ( "number" | "atom" | "variable" | "variableName.local" | "property"
            | "def" ) ->
            atom state
        | _ -> phase state Invalid)

  let add state style token ~followed_by_equal =
    let length = Text.length token in
    let first = code token 0 in
    match (state.comment, state.quote, style) with
    | Line, _, _ -> state
    | Block, _, _ ->
        if block_ends token 0 then { state with comment = None_open } else state
    | _, Some quote, _ -> scan_quote state quote token 0
    | _, _, Some "comment" ->
        if first = 47 && code token 1 = 42 then
          if block_ends token 2 then state else { state with comment = Block }
        else { state with comment = Line }
    | _ when length = 0 -> state
    | _ when Stream.is_whitespace_code_unit first ->
        if state.declaration = Fresh then
          { state with declaration = Uninitialized }
        else state
    | _ when state.declaration <> Initialized ->
        if
          ascii_equal token "="
          || (state.declaration = Fresh && ascii_equal token "!=")
        then phase { state with declaration = Initialized } Operand
        else if state.declaration = Fresh && ascii_equal token "!" then
          { state with declaration = Uninitialized }
        else if ascii_equal token "," then
          phase { state with declaration = Initialized } (Comma true)
        else phase { state with declaration = Initialized } Invalid
    | _ -> add_expression state style token followed_by_equal
end

type argument_state = No_arguments | Arguments of int
type interpolation_state = No_interpolation | Interpolation of int
type script_line = No_script | Whole_line | Before_colon
type rest_style = No_rest | String_rest | Variable_rest

type attributes = {
  nest : int list;
  reading_name : bool;
  value : Attribute_value.t;
}

type state = {
  mutable script_line : script_line;
  mutable arguments : argument_state;
  mutable interpolation : interpolation_state;
  mutable js : Javascript.state;
  mutable rest : rest_style;
  mutable each : bool;
  mutable attrs : attributes option;
  mutable mixin_call_after : bool;
  mutable regexp_line : (Text.t * Regexp.Utf16.t) option;
}

let start_state indent_unit =
  {
    script_line = No_script;
    arguments = No_arguments;
    interpolation = No_interpolation;
    js = Javascript.javascript.start_state indent_unit;
    rest = No_rest;
    each = false;
    attrs = None;
    mixin_call_after = false;
    regexp_line = None;
  }

let copy_state state =
  {
    state with
    js = Javascript.javascript.copy_state state.js;
    mixin_call_after = false;
    regexp_line = None;
  }

(* A delegated null style and a zero-width retry both stop rule selection. *)
type step = Pass | Token of string option

let style name = Token (Some name)
let javascript stream state = Javascript.javascript.token stream state.js
let re = Mode.regexp ~flags:"y"

(* Sticky matching keeps the original UTF-16 input available for every rule on
   the line, including attribute-boundary retries. *)
let match_pattern ?(consume = true) pattern stream state =
  let line = Stream.string stream in
  let input =
    match state.regexp_line with
    | Some (previous, input) when previous == line -> input
    | _ ->
        let input = Regexp.Utf16.of_code_units (Text.to_code_units line) in
        state.regexp_line <- Some (line, input);
        input
  in
  let matched, stop =
    Regexp.exec ~last_index:(Stream.pos stream) pattern input
  in
  if consume && Option.is_some matched then Stream.set_pos stream stop;
  matched

let matches ?consume pattern stream state =
  Option.is_some (match_pattern ?consume pattern stream state)

let rest_of_line stream state =
  if Stream.sol stream then state.rest <- No_rest;
  match state.rest with
  | No_rest -> Pass
  | (String_rest | Variable_rest) as rest ->
      state.rest <- No_rest;
      Stream.skip_to_end stream;
      style (if rest = String_rest then "string" else "variable")

let interpolation_continued stream state =
  match (state.interpolation, peek stream) with
  | No_interpolation, _ -> Pass
  | Interpolation 0, 125 ->
      advance stream;
      state.interpolation <- No_interpolation;
      style "punctuation"
  | Interpolation depth, unit ->
      if unit = 123 then state.interpolation <- Interpolation (depth + 1);
      if unit = 125 then state.interpolation <- Interpolation (depth - 1);
      Token (javascript stream state)

let each_continued stream state =
  if not state.each then Pass
  else
    let line = Stream.string stream in
    let pos = Stream.pos stream in
    let in_at index =
      code line index = 32
      && code line (index + 1) = 105
      && code line (index + 2) = 110
      && not (ascii_word (code line (index + 3)))
    in
    if in_at pos then (
      Stream.set_pos stream (pos + 3);
      state.script_line <- Whole_line;
      state.each <- false;
      style "keyword")
    else if Stream.sol stream || Stream.eol stream then (
      state.each <- false;
      Pass)
    else
      let rec scan index =
        if index = Text.length line || in_at index then index
        else scan (index + 1)
      in
      Stream.set_pos stream (scan (pos + 1));
      style "variable"

let attr_name = re "[^=,\\)!]+"

let fresh_attributes =
  { nest = []; reading_name = true; value = Attribute_value.start }

let rec attrs_continued stream state =
  match state.attrs with
  | None -> Pass
  | Some attrs -> (
      let unit = peek stream in
      let nest =
        match closing unit with
        | Some close -> close :: attrs.nest
        | None -> attrs.nest
      in
      match nest with
      | _ when unit = 41 && match nest with 41 :: _ -> false | _ -> true ->
          advance stream;
          state.attrs <- None;
          style "punctuation"
      | _ ->
          let nest =
            match nest with
            | close :: rest when close = unit -> rest
            | _ -> nest
          in
          if attrs.reading_name && matches attr_name stream state then (
            let reading_name =
              if peek stream = 61 || peek stream = 33 then (
                state.js <- Javascript.javascript.start_state 2;
                false)
              else true
            in
            state.attrs <- Some { attrs with nest; reading_name };
            style "attribute")
          else
            let tok = javascript stream state in
            if
              nest = []
              && Attribute_value.complete attrs.value
              &&
              match tok with
              | Some ("string" | "variable" | "keyword") -> true
              | _ -> false
            then (
              Stream.set_pos stream (Stream.start stream);
              state.attrs <- Some fresh_attributes;
              attrs_continued stream state)
            else
              let value =
                Attribute_value.add attrs.value tok (Stream.current stream)
                  ~followed_by_equal:(peek stream = 61)
              in
              state.attrs <- Some { attrs with nest; value };
              Token tok)

let script stream state =
  if Stream.sol stream then state.script_line <- No_script;
  match state.script_line with
  | No_script -> Pass
  | Before_colon when peek stream = 58 ->
      state.script_line <- No_script;
      Pass
  | Whole_line | Before_colon ->
      let tok = javascript stream state in
      if Stream.eol stream then state.script_line <- No_script;
      Token tok

let arguments stream state =
  match (state.arguments, peek stream) with
  | No_arguments, _ -> Pass
  | Arguments 0, unit when unit <> 40 ->
      state.arguments <- No_arguments;
      Pass
  | Arguments 1, 41 ->
      state.arguments <- No_arguments;
      Pass
  | Arguments depth, unit ->
      if unit = 40 then state.arguments <- Arguments (depth + 1);
      if unit = 41 then state.arguments <- Arguments (depth - 1);
      Token (javascript stream state)

let named_attribute = re "\\( *[-\\w]+ *="

let start_arguments stream state =
  if not (matches ~consume:false named_attribute stream state) then
    state.arguments <- Arguments 0

let call_arguments stream state =
  if not state.mixin_call_after then Pass
  else (
    state.mixin_call_after <- false;
    start_arguments stream state;
    Token None)

let continuations =
  [
    rest_of_line;
    interpolation_continued;
    each_continued;
    attrs_continued;
    script;
    arguments;
    call_arguments;
  ]

let directive =
  re
    {|(?:(doctype *[^\n]*)|(block\b *(?:(?:prepend|append)\b)?)|(yield|default)\b|(when)\b|(case|mixin|if|unless|else if|else|while)\b|(extends?|include)\b|(append|prepend)\b|((?:- *)?(?:each|for))\b)|}

let directive stream state =
  match match_pattern directive stream state with
  | None -> Pass
  | Some matched ->
      let has index = Option.is_some (Regexp.capture matched index) in
      if has 1 then style "meta"
      else (
        if has 2 || has 7 then state.rest <- Variable_rest;
        if has 4 then state.script_line <- Before_colon;
        if has 5 then state.script_line <- Whole_line;
        if has 6 then state.rest <- String_rest;
        if has 8 then state.each <- true;
        style "keyword")

let tag = re {|\w(?:[-:\w]*\w)?/?|}
let filter = re {|:[\w-]+|}
let comment = re {| *//-?[^\n]*|}
let code_marker = re {|(?:!?=|-)|}
let id = re {|#[\w-]+|}
let class_name = re {|\.[\w-]+|}
let pipe_text = re {|(?:\| ?| )[^\n]+|}
let colon = re {|: *|}
let mixin = re {|\+[-\w]+|}
let attribute_block = re {|&attributes\b|}
let interpolation_start = Mode.text "#{"
let dynamic_mixin = Mode.text "+#{"

let start_interpolation stream state =
  if Stream.match_string stream interpolation_start then (
    state.interpolation <- Interpolation 0;
    style "punctuation")
  else Pass

let call stream state =
  if matches mixin stream state then (
    start_arguments stream state;
    style "variable")
  else if Stream.match_string ~consume:false stream dynamic_mixin then (
    advance stream;
    state.mixin_call_after <- true;
    start_interpolation stream state)
  else Pass

let code_marker stream state =
  if matches code_marker stream state then (
    state.script_line <- Whole_line;
    style "punctuation")
  else Pass

let attributes stream state =
  advance stream;
  state.attrs <- Some fresh_attributes;
  style "punctuation"

let rule stream state =
  let unit = peek stream in
  let result =
    if ascii_word unit || unit = 45 then directive stream state else Pass
  in
  match result with
  | Token _ -> result
  | Pass -> (
      match unit with
      | 35 -> (
          match start_interpolation stream state with
          | Pass when matches id stream state -> style "builtin"
          | result -> result)
      | 43 -> call stream state
      | n when ascii_word n && matches tag stream state -> style "tag"
      | 58 when matches filter stream state -> style "atom"
      | 33 | 45 | 61 -> code_marker stream state
      | 46 when matches class_name stream state -> style "className"
      | 40 -> attributes stream state
      | 38 when matches attribute_block stream state ->
          state.arguments <- Arguments 0;
          style "keyword"
      | _ when Stream.sol stream && Stream.eat_space stream -> style "indent"
      | (32 | 124) when matches pipe_text stream state -> style "string"
      | 60 ->
          Stream.skip_to_end stream;
          style "string"
      | (32 | 47) when matches comment stream state -> style "comment"
      | 58 when matches colon stream state -> style "colon"
      | 46 ->
          advance stream;
          style "dot"
      | _ -> Pass)

let token stream state =
  (match state.regexp_line with
  | Some (previous, _) when previous != Stream.string stream ->
      state.regexp_line <- None
  | _ -> ());
  let rec next = function
    | continuation :: rest -> (
        match continuation stream state with
        | Pass -> next rest
        | Token tok -> tok)
    | [] -> (
        match rule stream state with
        | Token tok -> tok
        | Pass ->
            if not (Stream.eol stream) then advance stream;
            None)
  in
  next continuations

let pug = Mode.Parser.create ~start_state ~copy_state token
