(* Adapted from @lezer/yaml 1.0.4, src/tokens.js, at
   07f32307efb7d4968b9e560d32bb110a1c7fccfd.
   Copyright (C) 2024 by Marijn Haverbeke <marijnh@gmail.com> and others.
   MIT licensed. *)

open Lezer_lr
open Parser_data.Terms
module Input = Token.Input_stream

type level = Sequence | Mapping | Flow | Block_literal

type context =
  | Top
  | Nested of { parent : context; depth : int; level : level; hash : int32 }

let depth = function Top -> -1 | Nested context -> context.depth
let is_level level = function Top -> false | Nested c -> c.level = level
let parent = function Top -> Top | Nested context -> context.parent
let hash = function Top -> -17l | Nested context -> context.hash

let nest parent depth level =
  let code =
    match level with
    | Sequence -> 1
    | Mapping -> 2
    | Flow -> 3
    | Block_literal -> 4
  in
  (* The upstream hash uses JavaScript's signed 32-bit shifts. *)
  let parent_hash = hash parent in
  let open Int32 in
  let depth32 = of_int depth in
  let hash =
    add
      (shift_left (add parent_hash parent_hash) 8)
      (add (add depth32 (shift_left depth32 4)) (of_int code))
  in
  Nested { parent; depth; level; hash }

let context stack = Option.value (Stack.context stack) ~default:Top
let is_non_break_space = function 32 | 9 -> true | _ -> false
let is_break_space = function 10 | 13 -> true | _ -> false
let is_space ch = is_non_break_space ch || is_break_space ch
let is_sep ch = ch < 0 || is_space ch
let step input = ignore (Input.advance input)

let find_column input pos =
  let rec count col offset =
    let ch = Input.peek input offset in
    if ch < 0 || is_break_space ch then col else count (col + 1) (offset - 1)
  in
  count 0 (pos - Input.pos input - 1)

let indentation =
  Stack.tracker ~start:Top
    ~reduce:(fun context term _ _ ->
      if is_level Flow context && (term = t_FlowSequence || term = t_FlowMapping)
      then parent context
      else context)
    ~shift:(fun context term stack input ->
      if term = t_sequenceStartMark then
        nest context (find_column input (Input.pos input)) Sequence
      else if term = t_mapStartMark || term = t_explicitMapStartMark then
        nest context (find_column input (Input.pos input)) Mapping
      else if term = t_blockEnd then parent context
      else if term = t_BracketL || term = t_BraceL then nest context 0 Flow
      else if term = t_BlockLiteralContent && is_level Block_literal context
      then parent context
      else if term = t_BlockLiteralHeader then
        (* The grammar allows at most two modifiers after [|] or [>]. *)
        let consumed = Stack.pos stack - Input.pos input in
        let modifier offset =
          if offset < consumed then Input.peek input offset else -1
        in
        let first = modifier 1 in
        let digit = if first = 43 || first = 45 then modifier 2 else first in
        if digit >= 49 && digit <= 57 then
          nest context (depth context + digit - 48) Block_literal
        else context
      else context)
    ~hash:(fun context -> Int32.to_int (hash context))
    ()

let three input ch offset =
  Input.peek input offset = ch
  && Input.peek input (offset + 1) = ch
  && Input.peek input (offset + 2) = ch
  && is_sep (Input.peek input (offset + 3))

let newlines =
  Token.external_ ~contextual:true (fun input stack ->
      let context = context stack in
      if Input.next input = -1 && Stack.can_shift stack t_eof then
        Input.accept_token input t_eof
      else
        let prev = Input.peek input (-1) in
        if (is_break_space prev || prev < 0) && not (is_level Flow context) then
          let marker term =
            if Stack.can_shift stack t_blockEnd then
              Input.accept_token input t_blockEnd
            else Input.accept_token input term ~end_offset:3
          in
          if three input 45 0 then marker t_DirectiveEnd
          else if three input 46 0 then marker t_DocEnd
          else
            let rec spaces column =
              if Input.next input <> 32 then column
              else (
                step input;
                spaces (column + 1))
            in
            let column = spaces 0 in
            let next = Input.next input in
            if
              (column < depth context
              || column = depth context
                 && is_level Sequence context
                 && (next <> 45 || not (is_sep (Input.peek input 1))))
              && next <> -1
              && (not (is_break_space next))
              && next <> 35
            then Input.accept_token input t_blockEnd ~end_offset:(-column))

let uri_char ch =
  ch > 32 && ch < 127
  &&
  match ch with
  | 34 | 37 | 44 | 60 | 62 | 92 | 94 | 96 | 123 | 124 | 125 -> false
  | _ -> true

let hex_char ch =
  (ch >= 48 && ch <= 57) || (ch >= 97 && ch <= 102) || (ch >= 65 && ch <= 70)

let read_uri_char input ~quoted =
  let ch = Input.next input in
  if ch = 37 then (
    step input;
    if hex_char (Input.next input) then step input;
    if hex_char (Input.next input) then step input;
    true)
  else if uri_char ch || (quoted && ch = 44) then (
    step input;
    true)
  else false

let read_tag input =
  step input;
  if Input.next input = 60 then (
    step input;
    while read_uri_char input ~quoted:true do
      ()
    done;
    if Input.next input = 62 then step input)
  else
    while read_uri_char input ~quoted:false do
      ()
    done

(* Character classes for code units 33 to 125. 's' is safe, 'i' is an
   indicator, and 'f' is a flow indicator. *)
let char_table =
  "iiisiiissisfissssssssssssisssiiissssssssssssssssssssssssssfsfssissssssssssssssssssssssssssfif"

let char_tag ch =
  if ch < 33 then 'u' else if ch > 125 then 's' else char_table.[ch - 33]

let is_safe ch ~in_flow =
  let tag = char_tag ch in
  tag <> 'u' && not (in_flow && tag = 'f')

let read_anchor input =
  step input;
  while
    (not (is_sep (Input.next input))) && char_tag (Input.next input) <> 'f'
  do
    step input
  done

let read_quoted input ~scan =
  let quote = Input.next input and limit = Input.pos input + 1024 in
  step input;
  let rec read line_break =
    let ch = Input.next input in
    if ch < 0 then not line_break
    else (
      step input;
      if ch = quote then
        if ch = 39 && Input.next input = 39 then (
          step input;
          read line_break)
        else not line_break
      else if ch = 92 && quote = 34 then (
        if Input.next input >= 0 then step input;
        read line_break)
      else if is_break_space ch then if scan then false else read true
      else if scan && Input.pos input >= limit then false
      else read line_break)
  in
  read false

let scan_brackets input =
  let limit = Input.pos input + 1024 in
  let rec scan stack =
    match Input.next input with
    | (91 | 123) as ch ->
        step input;
        scan (ch :: stack)
    | 39 | 34 -> read_quoted input ~scan:true && scan stack
    | (93 | 125) as ch -> (
        match stack with
        | open_ch :: rest when open_ch = ch - 2 ->
            step input;
            rest = [] || scan rest
        | _ -> false)
    | ch when ch < 0 || Input.pos input > limit || is_break_space ch -> false
    | _ ->
        step input;
        scan stack
  in
  scan []

let read_plain input ~scan ~in_flow ~indent =
  let ch = Input.next input in
  if
    char_tag ch = 's'
    || ((ch = 63 || ch = 58 || ch = 45) && is_safe (Input.peek input 1) ~in_flow)
  then (
    step input;
    let limit = Input.pos input + 1024 in
    let rec read next offset line_indent =
      if is_space next then
        if is_break_space next then if scan then false else peek (offset + 1) 0
        else peek (offset + 1) (line_indent + 1)
      else
        let safe =
          next >= 0
          &&
          if next = 58 then is_safe (Input.peek input (offset + 1)) ~in_flow
          else if next = 35 then Input.peek input (offset - 1) <> 32
          else is_safe next ~in_flow
        in
        if
          (not safe)
          || ((not in_flow) && line_indent <= indent)
          || line_indent = 0 && (not in_flow)
             && (three input 45 offset || three input 46 offset)
        then true
        else if scan && char_tag next = 'f' then false
        else
          let next = Input.advance input ~count:(offset + 1) in
          if scan && Input.pos input > limit then false
          else read next 0 (indent + 1)
    and peek offset line_indent =
      read (Input.peek input offset) offset line_indent
    in
    read (Input.next input) 0 (indent + 1))
  else false

let block_mark =
  Token.external_ ~contextual:true (fun input stack ->
      let context = context stack in
      let at_depth level pos =
        is_level level context && depth context = find_column input pos
      in
      let rec scan_key start =
        match Input.next input with
        | (9 | 32) when Input.pos input = start -> false
        | 9 | 32 ->
            step input;
            scan_key start
        | 33 ->
            read_tag input;
            scan_key start
        | 38 ->
            read_anchor input;
            scan_key start
        | 42 ->
            read_anchor input;
            true
        | 39 | 34 -> read_quoted input ~scan:true
        | 91 | 123 -> scan_brackets input
        | _ ->
            ignore (read_plain input ~scan:true ~in_flow:false ~indent:0);
            true
      in
      let block_indicator level continuation first =
        step input;
        if is_sep (Input.next input) then
          Input.accept_token input
            (if at_depth level (Input.pos input - 1) then continuation
             else first)
      in
      if is_level Flow context then (
        if Input.next input = 63 then (
          step input;
          if is_sep (Input.next input) then
            Input.accept_token input t_flowMapMark))
      else
        match Input.next input with
        | 45 ->
            block_indicator Sequence t_sequenceContinueMark t_sequenceStartMark
        | 63 ->
            block_indicator Mapping t_explicitMapContinueMark
              t_explicitMapStartMark
        | _ ->
            let start = Input.pos input in
            if scan_key start then (
              while is_non_break_space (Input.next input) do
                step input
              done;
              if
                Input.next input = 58
                && (not
                      (Input.pos input = start && Stack.can_shift stack t_Colon))
                && is_sep (Input.peek input 1)
              then
                Input.accept_token_to input
                  (if at_depth Mapping start then t_mapContinueMark
                   else t_mapStartMark)
                  start))

let literals =
  Token.external_ (fun input stack ->
      match Input.next input with
      | 33 ->
          read_tag input;
          Input.accept_token input t_Tag
      | (38 | 42) as ch ->
          read_anchor input;
          Input.accept_token input (if ch = 38 then t_Anchor else t_Alias)
      | 39 | 34 ->
          ignore (read_quoted input ~scan:false);
          Input.accept_token input t_QuotedLiteral
      | _ ->
          let context = context stack in
          if
            read_plain input ~scan:false ~in_flow:(is_level Flow context)
              ~indent:(depth context)
          then Input.accept_token input t_Literal)

let block_literal =
  Token.external_ (fun input stack ->
      let context = context stack in
      let initial_indent =
        if is_level Block_literal context then depth context else -1
      in
      let rec line_indent column next indent upto =
        if next = 32 then
          line_indent (column + 1) (Input.peek input (column + 1)) indent upto
        else if column = 0 && (three input 45 0 || three input 46 0) then upto
        else if is_break_space next then read_line indent upto
        else
          let indent =
            if indent < 0 then max (depth context + 1) column else indent
          in
          if column < indent then upto else read_line indent upto
      and read_line indent upto =
        let ch = Input.next input in
        if ch < 0 then upto
        else
          let next = Input.advance input in
          if is_break_space ch then line_indent 0 next indent upto
          else read_line indent (Input.pos input)
      in
      let upto =
        line_indent 0 (Input.next input) initial_indent (Input.pos input)
      in
      Input.accept_token_to input t_BlockLiteralContent upto)
