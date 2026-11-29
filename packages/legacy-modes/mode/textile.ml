(* Ported from @codemirror/legacy-modes 6.5.5 at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text
module Regexp = Codemirror_regexp

type modifier =
  | Addition
  | Bold
  | Cite
  | Code
  | Deletion
  | Em
  | Foot_cite
  | Image
  | Italic
  | Span
  | Strong
  | Sub
  | Sup
  | Table_heading
  | Notextile

(* Indices follow the upstream style order. Notextile overrides that order. *)
let modifier_index = function
  | Addition -> 0
  | Bold -> 1
  | Cite -> 2
  | Code -> 3
  | Deletion -> 4
  | Em -> 5
  | Foot_cite -> 6
  | Image -> 7
  | Italic -> 8
  | Span -> 9
  | Strong -> 10
  | Sub -> 11
  | Sup -> 12
  | Table_heading -> 13
  | Notextile -> 14

let modifier_styles =
  [|
    "inserted";
    "strong";
    "keyword";
    "monospace";
    "deleted";
    "emphasis";
    "qualifier";
    "atom";
    "emphasis";
    "quote";
    "strong";
    "content.special";
    "content.special";
    "operator";
  |]

let bit modifier = 1 lsl modifier_index modifier

type layout =
  | Heading of int option
  | Quote
  | Code_block
  | Footnote
  | No_textile
  | Preformatted
  | Div
  | Table
  | List_item of int
  | Definition_list

type phase =
  | New_layout
  | Text
  | Attributes
  | Layout_length
  | Definition
  | Link_definition
  | Html
  | Table_cell
  | Table_attributes
  | Table_text

type phrase_lookahead = {
  mutable last_query : int;
  segment_end : int;
  rightmost : int array;
}

type html_lookahead = {
  from : int;
  opening_end : int;
  closing_name : (int * int) option;
}

type line = {
  text : Text.t;
  length : int;
  mutable prepared : Regexp.Utf16.t option;
  mutable lookahead : phrase_lookahead option;
  mutable html : html_lookahead option;
}

type state = {
  mutable phase : phase;
  mutable layout : layout option;
  mutable spanning : bool;
  mutable active : int;
  mutable line : line option;
}

let start_state _ =
  {
    phase = New_layout;
    layout = None;
    spanning = false;
    active = 0;
    line = None;
  }

let copy_state state = { state with line = None }
let active state modifier = state.active land bit modifier <> 0
let enable state modifier = state.active <- state.active lor bit modifier

let disable state modifier =
  state.active <- state.active land lnot (bit modifier)

let layout_style = function
  | None -> None
  | Some (Heading _) -> Some "heading"
  | Some Quote -> Some "bracket"
  | Some Code_block -> Some "monospace"
  | Some Footnote -> Some "variable"
  | Some No_textile -> Some "string.special"
  | Some Preformatted -> Some "operator"
  | Some Div -> Some "punctuation"
  | Some Table -> Some "variableName.special"
  | Some (List_item depth) ->
      if (depth - 1) mod 3 = 1 then Some "list.special" else Some "list"
  | Some Definition_list -> Some "list"

let disabled_style state =
  match state.layout with
  | Some (No_textile | Code_block | Preformatted) -> layout_style state.layout
  | layout when active state Notextile -> (
      match layout_style layout with
      | None -> Some "string.special"
      | Some style -> Some ("string.special " ^ style))
  | _ -> None

let heading_style = function
  | Some 1 -> "heading-1"
  | Some 2 -> "heading-2"
  | Some 3 -> "heading-3"
  | Some 4 -> "heading-4"
  | Some 5 -> "heading-5"
  | Some 6 -> "heading-6"
  | _ -> "heading-undefined"

let token_style state =
  match disabled_style state with
  | Some _ as style -> style
  | None -> (
      let layout = layout_style state.layout in
      let trailing =
        match state.layout with
        | Some (Heading level) -> [ heading_style level ]
        | _ -> []
      in
      if state.active = 0 && trailing = [] then layout
      else
        let rec collect bits index styles =
          if index < 0 || bits = 0 then styles
          else
            let flag = 1 lsl index in
            if bits land flag = 0 then collect bits (index - 1) styles
            else
              collect (bits lxor flag) (index - 1)
                (modifier_styles.(index) :: styles)
        in
        let styles =
          collect state.active (Array.length modifier_styles - 1) trailing
        in
        let styles =
          match layout with None -> styles | Some style -> style :: styles
        in
        match styles with
        | [] -> None
        | [ style ] -> Some style
        | _ -> Some (String.concat " " styles))

module Pattern = struct
  (* Sticky matching at the cursor has the same start boundary as a regexp
     anchored to the stream suffix. The prepared input is shared by the rules. *)
  let regexp = Mode.regexp ~flags:"y"
  let block_types = {|div|fn\d+|h[1-6]|bc|bq|notextile|pre|table|p|}

  let attribute =
    {|(?:\([^(][^)]+\)|\{[^}]+\}|\[[^\[\]]+\]|<>|<|>|=|(?:\(+|\)+){1,2})|}

  let block_layout =
    regexp ("(" ^ block_types ^ ")" ^ attribute ^ {|*\.\.?(?:\s+|$)|})

  let list_layout = regexp ({|((?:#+|\*+))|} ^ attribute ^ {|*\s+|})
  let attributes = regexp (attribute ^ "+")
  let cell_attributes = regexp ({|(?:[/\\]\d+||} ^ attribute ^ {|)+\.|})
  let definition = regexp {|- .*?:=+|}
  let definition_end = regexp {|.*=:\s*$|}
  let trailing_space = regexp {|\s*$|}
  let link_definition = regexp {|\[[^\s\]]+\]\S+$|}
  let html = {|\s*<(?:/)?(\w+)(?:[^>]+)?>(?:[^<]+</\1>)?|}
  let html_line = regexp (html ^ "(?:" ^ html ^ ")*$")
  let link = regexp {|[^"]+":\S|}
  let non_space = regexp {|\S+|}
  let foot_cite = regexp {|\d+\]|}
  let special_char = regexp {|(?:r|tm|c)\)|}
  let image_url = regexp {|:\S+|}
  let table_heading = regexp {|\|_\.|}

  (* The captured code unit before the delimiter is the rightmost possible
     starting point for the suffix lookahead, since [.*] is greedy. *)
  let phrase close = regexp ({|.*(\S)|} ^ close ^ {|(?:\W|$)|})
  let addition = phrase {|\+|}
  let bold = phrase {|\*\*|}
  let cite = phrase {|\?\?|}
  let code = phrase "@"
  let deletion = phrase "-"
  let em = phrase "_"
  let image = phrase {|(?:\([^)]+\))?!|}
  let italic = phrase "__"
  let notextile = phrase "=="
  let span = phrase "%"
  let strong = phrase {|\*|}
  let sub = phrase "~"
  let sup = phrase {|\^|}
end

let prepared line =
  match line.prepared with
  | Some input -> input
  | None ->
      let input = Text.to_code_units line.text |> Regexp.Utf16.of_code_units in
      line.prepared <- Some input;
      input

let exec line pattern pos =
  fst (Regexp.exec ~last_index:pos pattern (prepared line))

let try_match line pattern pos = Option.is_some (exec line pattern pos)

let consume line pattern stream =
  match exec line pattern (Stream.pos stream) with
  | None -> false
  | Some matched ->
      Stream.set_pos stream (Regexp.span matched).stop;
      true

let unit_at line pos =
  if pos < 0 || pos >= line.length then -1 else Text.get line.text pos

let ascii unit = if unit >= 0 && unit < 128 then Char.chr unit else '\x00'

let eat line stream char =
  let pos = Stream.pos stream in
  if unit_at line pos <> Char.code char then false
  else (
    Stream.set_pos stream (pos + 1);
    true)

let next line stream =
  let pos = Stream.pos stream in
  if pos >= line.length then -1
  else (
    Stream.set_pos stream (pos + 1);
    unit_at line pos)

let is_line_terminator = function
  | 0x000a | 0x000d | 0x2028 | 0x2029 -> true
  | _ -> false

let is_word unit =
  (unit >= 0x30 && unit <= 0x39)
  || (unit >= 0x41 && unit <= 0x5a)
  || unit = 0x5f
  || (unit >= 0x61 && unit <= 0x7a)

let is_non_space unit = unit >= 0 && not (Stream.is_whitespace_code_unit unit)

let html_lookahead line from =
  match line.html with
  | Some result when result.from <= from && from <= result.opening_end -> result
  | _ ->
      let rec find unit pos =
        if pos = line.length || unit_at line pos = unit then pos
        else find unit (pos + 1)
      in
      let opening_end = find (Char.code '>') from in
      let closing_name =
        if opening_end = line.length then None
        else
          let closing = find (Char.code '<') (opening_end + 1) in
          if
            closing <= opening_end + 1
            || unit_at line (closing + 1) <> Char.code '/'
          then None
          else
            let start = closing + 2 in
            let rec word_end i =
              if is_word (unit_at line i) then word_end (i + 1) else i
            in
            let stop = word_end start in
            if stop = start || unit_at line stop <> Char.code '>' then None
            else Some (start, stop - start)
      in
      let result = { from; opening_end; closing_name } in
      line.html <- Some result;
      result

let consume_inline_html line stream =
  let from = Stream.pos stream in
  if not (is_word (unit_at line from)) then false
  else
    let { opening_end; closing_name; _ } = html_lookahead line from in
    match closing_name with
    | Some (start, len) when from + len < opening_end ->
        (* The closing tag fixes the backreference length. The opening
           regex can backtrack to that prefix of the first word. *)
        let rec equal i =
          i = len
          || unit_at line (from + i) = unit_at line (start + i)
             && equal (i + 1)
        in
        if equal 0 then (
          Stream.set_pos stream (start + len + 1);
          true)
        else false
    | _ -> false

let rec segment_end line pos =
  if pos = line.length || is_line_terminator (Text.get line.text pos) then pos
  else segment_end line (pos + 1)

let has_closer line pos modifier pattern =
  (* A later suffix in the same segment can match exactly when it still
     includes the rightmost match's prefix. A rewind starts a fresh cache. *)
  let cache =
    match line.lookahead with
    | Some cache when cache.last_query <= pos && pos <= cache.segment_end ->
        cache.last_query <- pos;
        cache
    | _ ->
        let cache =
          {
            last_query = pos;
            segment_end = segment_end line pos;
            (* -2 is unchecked. -1 means there is no matching closer. *)
            rightmost = Array.make (modifier_index Notextile + 1) (-2);
          }
        in
        line.lookahead <- Some cache;
        cache
  in
  let index = modifier_index modifier in
  let rightmost = cache.rightmost.(index) in
  if rightmost <> -2 then pos <= rightmost
  else
    match
      Option.bind (exec line pattern pos) (fun matched ->
          Regexp.capture matched 1)
    with
    | None ->
        cache.rightmost.(index) <- -1;
        false
    | Some span ->
        cache.rightmost.(index) <- span.start;
        true

let toggle line stream state modifier pattern width =
  let pos = Stream.pos stream in
  let before = unit_at line (pos - width - 1) in
  let after = unit_at line pos in
  if active state modifier then
    if (not (is_word after)) && is_non_space before then (
      let style = token_style state in
      disable state modifier;
      style)
    else token_style state
  else (
    if
      (not (is_word before))
      && is_non_space after
      && has_closer line pos modifier pattern
    then (
      enable state modifier;
      state.phase <- Attributes);
    token_style state)

let phrase_modifier line stream state = function
  | '_' ->
      if eat line stream '_' then
        toggle line stream state Italic Pattern.italic 2
      else toggle line stream state Em Pattern.em 1
  | '*' ->
      if eat line stream '*' then toggle line stream state Bold Pattern.bold 2
      else toggle line stream state Strong Pattern.strong 1
  | '[' ->
      if consume line Pattern.foot_cite stream then enable state Foot_cite;
      token_style state
  | '(' when consume line Pattern.special_char stream -> Some "character"
  | '<' when consume_inline_html line stream -> Some "comment"
  | '?' when eat line stream '?' -> toggle line stream state Cite Pattern.cite 2
  | '=' when eat line stream '=' ->
      toggle line stream state Notextile Pattern.notextile 2
  | '-' when not (eat line stream '-') ->
      toggle line stream state Deletion Pattern.deletion 1
  | '+' -> toggle line stream state Addition Pattern.addition 1
  | '~' -> toggle line stream state Sub Pattern.sub 1
  | '^' -> toggle line stream state Sup Pattern.sup 1
  | '%' -> toggle line stream state Span Pattern.span 1
  | '@' -> toggle line stream state Code Pattern.code 1
  | '!' ->
      let style = toggle line stream state Image Pattern.image 1 in
      ignore (consume line Pattern.image_url stream);
      style
  | _ -> token_style state

let common_delimiter = function
  | '"' | '_' | '*' | '[' | '(' | '?' | '+' | '~' | '^' | '%' | '@' | '-' ->
      true
  | _ -> false

let text_delimiter = function
  | '!' | '=' | '<' -> true
  | char -> common_delimiter char

let table_delimiter = function '|' -> true | char -> common_delimiter char

let consume_run line stream is_delimiter =
  let start = Stream.pos stream in
  let rec stop pos =
    if pos >= line.length || is_delimiter (ascii (Text.get line.text pos)) then
      pos
    else stop (pos + 1)
  in
  let stop = stop start in
  if stop = start then false
  else (
    Stream.set_pos stream stop;
    true)

let text_token line stream state =
  if consume_run line stream text_delimiter then token_style state
  else
    match ascii (next line stream) with
    | '"' when consume line Pattern.link stream ->
        ignore (consume line Pattern.non_space stream);
        Some "link"
    | '"' -> token_style state
    | char -> phrase_modifier line stream state char

let attributes line stream state pattern next_phase =
  state.phase <- next_phase;
  if consume line pattern stream then Some "propertyName" else token_style state

let layout_length line stream state =
  if eat line stream '.' && eat line stream '.' then state.spanning <- true;
  state.phase <- Text;
  token_style state

let table_cell line stream state =
  if consume line Pattern.table_heading stream then enable state Table_heading
  else ignore (eat line stream '|');
  state.phase <- Table_attributes;
  token_style state

let table_text line stream state =
  if consume_run line stream table_delimiter then token_style state
  else if unit_at line (Stream.pos stream) = Char.code '|' then (
    state.phase <- Table_cell;
    token_style state)
  else phrase_modifier line stream state (ascii (next line stream))

let block_type line start =
  match ascii (Text.get line.text start) with
  | 'h' ->
      Some (Heading (Some (Text.get line.text (start + 1) - Char.code '0')))
  | 'b' ->
      if Text.get line.text (start + 1) = Char.code 'q' then Some Quote
      else Some Code_block
  | 'f' -> Some Footnote
  | 'n' -> Some No_textile
  | 'p' when unit_at line (start + 1) = Char.code 'r' -> Some Preformatted
  | 'd' -> Some Div
  | 't' -> Some Table
  | _ -> None

let layout_prefix line pattern pos =
  Option.bind (exec line pattern pos) (fun matched -> Regexp.capture matched 1)

let definition line stream state =
  ignore (consume line Pattern.definition stream);
  state.layout <- Some Definition_list;
  if consume line Pattern.trailing_space stream then state.spanning <- true
  else state.phase <- Attributes;
  token_style state

let whole_line stream style =
  Stream.skip_to_end stream;
  Some style

let new_layout line stream state =
  let pos = Stream.pos stream in
  let unit = unit_at line pos in
  let first = ascii unit in
  let block =
    match first with
    | 'h' | 'b' | 'f' | 'n' | 'p' | 'd' | 't' ->
        layout_prefix line Pattern.block_layout pos
    | _ -> None
  in
  match block with
  | Some { start; stop } ->
      state.spanning <- false;
      state.layout <- block_type line start;
      state.phase <- Attributes;
      Stream.set_pos stream stop;
      token_style state
  | None -> (
      let fallback () =
        state.phase <- Text;
        text_token line stream state
      in
      if Option.is_some (disabled_style state) then fallback ()
      else
        match first with
        | '#' | '*' -> (
            match layout_prefix line Pattern.list_layout pos with
            | None -> fallback ()
            | Some { start; stop } ->
                state.layout <- Some (List_item (stop - start));
                state.phase <- Attributes;
                Stream.set_pos stream stop;
                token_style state)
        | '|'
          when line.length > pos + 1
               && unit_at line (line.length - 1) = Char.code '|'
               && segment_end line pos = line.length ->
            state.layout <- Some Table;
            table_cell line stream state
        | '[' when try_match line Pattern.link_definition pos ->
            state.phase <- Link_definition;
            whole_line stream "link"
        | '-' when consume line Pattern.definition stream ->
            state.phase <- Definition;
            definition line stream state
        | _ when first = '<' || Stream.is_whitespace_code_unit unit ->
            let rec starts_html pos =
              let unit = unit_at line pos in
              if Stream.is_whitespace_code_unit unit then starts_html (pos + 1)
              else unit = Char.code '<'
            in
            if starts_html pos && try_match line Pattern.html_line pos then (
              state.phase <- Html;
              whole_line stream "comment")
            else fallback ()
        | _ -> fallback ())

let token stream state =
  let text = Stream.string stream in
  let line =
    match state.line with
    | Some line when line.text == text -> line
    | _ ->
        let line =
          {
            text;
            length = Text.length text;
            prepared = None;
            lookahead = None;
            html = None;
          }
        in
        state.line <- Some line;
        line
  in
  if Stream.sol stream then (
    state.phase <- New_layout;
    disable state Table_heading;
    if
      state.layout = Some Definition_list
      && state.spanning
      && try_match line Pattern.definition_end 0
    then state.spanning <- false);
  let style =
    match state.phase with
    | New_layout -> new_layout line stream state
    | Text -> text_token line stream state
    | Attributes ->
        attributes line stream state Pattern.attributes Layout_length
    | Layout_length -> layout_length line stream state
    | Definition -> definition line stream state
    | Link_definition -> whole_line stream "link"
    | Html -> whole_line stream "comment"
    | Table_cell -> table_cell line stream state
    | Table_attributes ->
        attributes line stream state Pattern.cell_attributes Table_text
    | Table_text -> table_text line stream state
  in
  if Stream.eol stream then state.line <- None;
  style

let blank_line state _ =
  state.phase <- New_layout;
  state.active <- 0;
  state.line <- None;
  state.layout <-
    (if not state.spanning then None
     else
       match state.layout with
       | Some (Heading _) -> Some (Heading None)
       | layout -> layout)

let textile =
  Mode.Parser.create ~name:"textile" ~blank_line ~start_state ~copy_state token
