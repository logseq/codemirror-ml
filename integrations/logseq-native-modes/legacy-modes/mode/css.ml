(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type token_type =
  | Unknown
  | At_rule of Text.t
  | Punctuation of char
  | Compare
  | String
  | Hash
  | Important
  | Unit
  | Variable_definition
  | Variable
  | Meta
  | Select_operator
  | Qualifier
  | Word
  | Comment
  | Operator
  | Interpolation
  | Atom

type hook_result =
  | Fallback
  | Token of string option * token_type
  | Style of string option

type phase =
  | Top
  | Block
  | Maybe_property
  | Property
  | Property_block
  | Parentheses
  | Pseudo
  | Document_types
  | At_block
  | At_block_parentheses
  | At_component_block
  | Before_restricted_block
  | Restricted_block
  | Keyframes
  | At
  | In_interpolation

type context = { phase : phase; indent : int; parent : context option }
type restriction = Font_face | Counter_style | Other

type lexer =
  | Base
  | Quoted of int
  | Parenthesized
  | C_comment
  | Custom of tokenizer

and tokenizer = Stream.t -> state -> hook_result

and state = {
  mutable lexer : lexer;
  mutable phase : phase;
  mutable restriction : restriction;
  mutable context : context;
  (* A failed function lookahead can cross several future tokens in dotted
     input. Reuse its endpoint only on the same stream and backing line. *)
  mutable failed_function : (Stream.t * Text.t * int) option;
}

let set_tokenizer state = function
  | None -> state.lexer <- Base
  | Some tokenizer -> state.lexer <- Custom tokenizer

type config = {
  name : string;
  inline : bool;
  token_hooks : (int * tokenizer) list;
  document_types : string list;
  media_types : string list;
  media_features : string list;
  media_value_keywords : string list;
  property_keywords : string list;
  non_standard_property_keywords : string list;
  font_properties : string list;
  counter_descriptors : string list;
  color_keywords : string list;
  value_keywords : string list;
  allow_nested : bool;
  line_comment : string option;
  supports_at_component : bool;
  highlight_non_standard_property_keywords : bool;
}

type keywords = {
  properties : string list;
  colors : string list;
  fonts : string list;
  values : string list;
  all : string list;
}

let digit ch = ch >= 48 && ch <= 57
let upper ch = ch >= 65 && ch <= 90
let lower ch = ch >= 97 && ch <= 122
let alpha ch = upper ch || lower ch
let word ch = alpha ch || digit ch || ch = 95
let word_hyphen ch = word ch || ch = 45
let escaped_word ch = word_hyphen ch || ch = 92
let number_tail ch = word ch || ch = 46 || ch = 37
let function_tail ch = word_hyphen ch || ch = 46
let ascii_lower ch = if upper ch then ch + 32 else ch
let whitespace = Stream.is_whitespace_code_unit

let hex ch =
  digit ch
  ||
  let ch = ascii_lower ch in
  ch >= 97 && ch <= 102

let at text i = if i >= Text.length text then -1 else Text.get text i
let peek stream = at (Stream.string stream) (Stream.pos stream)
let advance stream = Stream.set_pos stream (Stream.pos stream + 1)

let eat stream ch =
  if peek stream = ch then (
    advance stream;
    true)
  else false

let rec scan text predicate i =
  if predicate (at text i) then scan text predicate (i + 1) else i

let consume stream predicate =
  Stream.set_pos stream
    (scan (Stream.string stream) predicate (Stream.pos stream))

let starts ?(caseless = false) text from literal =
  let len = String.length literal in
  let rec loop i =
    if i = len then true
    else
      let ch = at text (from + i) in
      let ch = if caseless then ascii_lower ch else ch in
      ch = Char.code literal.[i] && loop (i + 1)
  in
  loop 0

let equals ?(caseless = false) text literal =
  Text.length text = String.length literal && starts ~caseless text 0 literal

let before stream =
  let text = Stream.string stream in
  scan text whitespace (Stream.pos stream)

let followed_by stream ch = at (Stream.string stream) (before stream) = ch

let important stream =
  ignore (Stream.eat_space stream);
  consume stream word

let token_c_comment stream state =
  let text = Stream.string stream in
  let len = Text.length text in
  let rec scan_comment i previous_star =
    if i >= len then i
    else
      let ch = Text.get text i in
      if previous_star && ch = 47 then (
        state.lexer <- Base;
        i + 1)
      else scan_comment (i + 1) (ch = 42)
  in
  Stream.set_pos stream (scan_comment (Stream.pos stream) false);
  Token (Some "comment", Comment)

let token_string quote stream state =
  let text = Stream.string stream in
  let len = Text.length text in
  let rec scan_string i escaped =
    if i >= len then (
      if (not escaped) && quote <> 41 then state.lexer <- Base;
      i)
    else
      let ch = Text.get text i in
      if ch = quote && not escaped then (
        state.lexer <- Base;
        if quote = 41 then i else i + 1)
      else scan_string (i + 1) ((not escaped) && ch = 92)
  in
  Stream.set_pos stream (scan_string (Stream.pos stream) false);
  Token (Some "string", String)

let token_parenthesized stream state =
  if not (Stream.eol stream) then advance stream;
  let ch = at (Stream.string stream) (before stream) in
  state.lexer <- (if ch = 34 || ch = 39 || ch = 41 then Base else Quoted 41);
  Token (None, Punctuation '(')

let select_class stream =
  let text = Stream.string stream in
  let pos = Stream.pos stream in
  let start = if at text pos = 45 then pos + 1 else pos in
  let ch = at text start in
  if ch = 95 || alpha ch then (
    Stream.set_pos stream (scan text word_hyphen (start + 1));
    true)
  else false

let vendor_prefix stream =
  let text = Stream.string stream in
  let start = Stream.pos stream in
  let stop = scan text word start in
  if stop > start && at text stop = 45 then (
    Stream.set_pos stream (stop + 1);
    true)
  else false

let css_function stream state =
  let start = Stream.pos stream in
  let text = Stream.string stream in
  if not (function_tail (at text start)) then false
  else
    let already_scanned =
      match state.failed_function with
      | Some (previous, line, stop) ->
          previous == stream && line == text && start < stop
      | None -> false
    in
    if already_scanned then false
    else
      let stop = scan text function_tail start in
      if at text stop = 40 then (
        Stream.set_pos stream stop;
        true)
      else (
        if stop - start > 1 then
          state.failed_function <- Some (stream, text, stop);
        false)

let is_url_function text =
  equals ~caseless:true text "url"
  || equals ~caseless:true text "url-prefix"
  || equals ~caseless:true text "domain"
  || equals ~caseless:true text "regexp"

let token_base ch stream state =
  let token style kind = Token (style, kind) in
  let ch_ascii = if ch >= 0 && ch < 128 then Char.chr ch else '\000' in
  match ch_ascii with
  | '@' ->
      consume stream escaped_word;
      token (Some "def") (At_rule (Stream.current stream))
  | '=' -> token None Compare
  | ('~' | '|') when eat stream 61 -> token None Compare
  | '"' | '\'' ->
      state.lexer <- Quoted ch;
      token_string ch stream state
  | '#' ->
      consume stream escaped_word;
      token (Some "atom") Hash
  | '!' ->
      important stream;
      token (Some "keyword") Important
  | _ when digit ch || (ch = 46 && digit (peek stream)) ->
      consume stream number_tail;
      token (Some "number") Unit
  | '-' when digit (peek stream) || peek stream = 46 ->
      consume stream number_tail;
      token (Some "number") Unit
  | '-' when eat stream 45 ->
      consume stream escaped_word;
      if followed_by stream 58 then token (Some "def") Variable_definition
      else token (Some "variableName") Variable
  | '-' when vendor_prefix stream -> token (Some "meta") Meta
  | '-' -> Style None
  | ',' | '+' | '>' | '*' | '/' -> token None Select_operator
  | '.' when select_class stream -> token (Some "qualifier") Qualifier
  | ':' | ';' | '{' | '}' | '[' | ']' | '(' | ')' ->
      token None (Punctuation ch_ascii)
  | _ when css_function stream state ->
      if is_url_function (Stream.current stream) then
        state.lexer <- Parenthesized;
      token (Some "variableName.function") Variable
  | _ when ch < 0 || escaped_word ch ->
      (* At EOL, the upstream regexp sees the string "undefined". *)
      consume stream escaped_word;
      token (Some "property") Word
  | _ -> token None Unknown

let base_lexer hooks stream state =
  let ch = peek stream in
  if ch >= 0 then advance stream;
  match Hashtbl.find_opt hooks ch with
  | Some hook -> (
      match hook stream state with
      | Fallback -> token_base ch stream state
      | result -> result)
  | None -> token_base ch stream state

let c_comment_hook stream state =
  if eat stream 42 then (
    state.lexer <- C_comment;
    token_c_comment stream state)
  else Fallback

let slash_hook stream state =
  if eat stream 47 then (
    Stream.skip_to_end stream;
    Token (Some "comment", Comment))
  else
    match c_comment_hook stream state with
    | Fallback -> Token (Some "operator", Operator)
    | result -> result

let colon_hook stream _state =
  if followed_by stream 123 then Token (None, Unknown) else Fallback

let dollar_hook stream _state =
  consume stream word_hyphen;
  if followed_by stream 58 then Token (Some "def", Variable_definition)
  else Token (Some "variableName.special", Variable)

let scss_hash_hook stream _state =
  if eat stream 123 then Token (None, Interpolation) else Fallback

let less_at_rules =
  [
    "charset";
    "document";
    "font-face";
    "import";
    "keyframes";
    "-moz-keyframes";
    "-ms-keyframes";
    "-o-keyframes";
    "-webkit-keyframes";
    "media";
    "namespace";
    "page";
    "supports";
  ]

let less_at_hook stream _state =
  if eat stream 123 then Token (None, Interpolation)
  else
    let text = Stream.string stream in
    let from = Stream.pos stream in
    if
      List.exists
        (fun literal ->
          starts ~caseless:true text from literal
          && not (word (at text (from + String.length literal))))
        less_at_rules
    then Fallback
    else (
      consume stream escaped_word;
      if followed_by stream 58 then Token (Some "def", Variable_definition)
      else Token (Some "variableName", Variable))

module Keywords = Hashtbl.Make (struct
  type t = Text.t

  let equal = Text.equal

  let hash text =
    let rec loop i hash =
      if i = Text.length text then hash
      else loop (i + 1) (((hash * 31) + Text.get text i) land 0x3fffffff)
    in
    loop 0 0
end)

let to_lowercase = Codemirror_unicode.Case.to_lowercase

let keyword_set ~fold words =
  let table = Keywords.create (List.length words) in
  List.iter
    (fun word ->
      let word = Mode.text word in
      Keywords.replace table (if fold then to_lowercase word else word) ())
    words;
  table

let normalize_lookup word =
  let len = Text.length word in
  let rec loop i =
    if i = len then word
    else
      let ch = Text.get word i in
      if ch > 127 || upper ch then to_lowercase word else loop (i + 1)
  in
  loop 0

let valid_hex_color text =
  let len = Text.length text in
  let rec loop i = i = len || (hex (Text.get text i) && loop (i + 1)) in
  (len = 4 || len = 5 || len = 7 || len = 9) && Text.get text 0 = 35 && loop 1

let nested_property stream =
  let text = Stream.string stream in
  let colon = before stream in
  if at text colon <> 58 then false
  else
    let next = at text (colon + 1) in
    next < 0 || whitespace next

let push ?(indent = true) state stream phase =
  let offset = if indent then Stream.indent_unit stream else 0 in
  state.context <-
    {
      phase;
      indent = Stream.indentation stream + offset;
      parent = Some state.context;
    };
  phase

let pop state =
  (match state.context.parent with
  | Some parent -> state.context <- parent
  | None -> ());
  state.context.phase

let finish state phase style =
  state.phase <- phase;
  style

let is_component text =
  let len = Text.length text in
  let rec find i =
    i + 10 <= len && (starts ~caseless:true text i "@component" || find (i + 1))
  in
  find 0

let is_keyframes text =
  equals ~caseless:true text "@keyframes"
  || equals ~caseless:true text "@-moz-keyframes"
  || equals ~caseless:true text "@-ms-keyframes"
  || equals ~caseless:true text "@-o-keyframes"
  || equals ~caseless:true text "@-webkit-keyframes"

let indent (state : state) text ~unit_width =
  let open Option in
  let ch = at text 0 in
  let context = state.context in
  let anchor =
    match (context.phase, context.parent) with
    | Property, Some parent when ch = 125 || ch = 41 -> parent
    | _ -> context
  in
  match (anchor.phase, anchor.parent) with
  | (Block | Top | In_interpolation | Restricted_block), Some parent
    when ch = 125 ->
      some parent.indent
  | (Parentheses | At_block_parentheses), Some _ when ch = 41 ->
      some (max 0 (anchor.indent - unit_width))
  | (At | At_block), Some _ when ch = 123 ->
      some (max 0 (anchor.indent - unit_width))
  | _ -> some context.indent

let indent_on_input text =
  let end_ = scan text whitespace 0 in
  end_ + 1 = Text.length text && at text end_ = 125

let create_mode keyword_set (config : config) keywords =
  let document_types = keyword_set config.document_types in
  let media_types = keyword_set config.media_types in
  let media_features = keyword_set config.media_features in
  let media_values = keyword_set config.media_value_keywords in
  let properties = keyword_set config.property_keywords in
  let non_standard_properties =
    keyword_set config.non_standard_property_keywords
  in
  let font_properties = keyword_set config.font_properties in
  let counter_descriptors = keyword_set config.counter_descriptors in
  let colors = keyword_set config.color_keywords in
  let values = keyword_set config.value_keywords in
  let non_standard_style =
    if config.highlight_non_standard_property_keywords then "string.special"
    else "property"
  in
  let hooks = Hashtbl.create (List.length config.token_hooks) in
  List.iter
    (fun (ch, hook) ->
      if not (Hashtbl.mem hooks ch) then Hashtbl.add hooks ch hook)
    config.token_hooks;
  let mem = Keywords.mem in
  let current_word stream = normalize_lookup (Stream.current stream) in
  let value_style stream =
    let word = current_word stream in
    if mem values word then Some "atom"
    else if mem colors word then Some "keyword"
    else Some "variable"
  in
  let rec parse phase kind stream state style =
    match phase with
    | Top -> top kind stream state style
    | Block -> (
        match kind with
        | Word ->
            let word = current_word stream in
            if mem properties word then
              finish state Maybe_property (Some "property")
            else if mem non_standard_properties word then
              finish state Maybe_property (Some non_standard_style)
            else if config.allow_nested then
              finish state Block
                (Some (if nested_property stream then "property" else "tag"))
            else finish state Maybe_property (Some "error")
        | Meta -> finish state Block style
        | (Hash | Qualifier) when not config.allow_nested ->
            finish state Block (Some "error")
        | _ -> top kind stream state style)
    | Maybe_property -> (
        match kind with
        | Punctuation ':' -> finish state (push state stream Property) style
        | _ -> pass kind stream state style)
    | Property -> (
        match kind with
        | Punctuation ';' -> finish state (pop state) style
        | Punctuation '{' when config.allow_nested ->
            finish state (push state stream Property_block) style
        | Punctuation ('}' | '{') -> pop_and_pass 1 kind stream state style
        | Punctuation '(' -> finish state (push state stream Parentheses) style
        | Hash when not (valid_hex_color (Stream.current stream)) ->
            finish state Property (Some "error")
        | Word -> finish state Property (value_style stream)
        | Interpolation ->
            finish state (push state stream In_interpolation) style
        | _ -> finish state Property style)
    | Property_block -> (
        match kind with
        | Punctuation '}' -> finish state (pop state) style
        | Word -> finish state Maybe_property (Some "property")
        | _ -> finish state state.context.phase style)
    | Parentheses -> (
        match kind with
        | Punctuation ('}' | '{') -> pop_and_pass 1 kind stream state style
        | Punctuation ')' -> finish state (pop state) style
        | Punctuation '(' -> finish state (push state stream Parentheses) style
        | Interpolation ->
            finish state (push state stream In_interpolation) style
        | Word -> finish state Parentheses (value_style stream)
        | _ -> finish state Parentheses style)
    | Pseudo -> (
        match kind with
        | Meta -> finish state Pseudo style
        | Word ->
            finish state state.context.phase (Some "variableName.constant")
        | _ -> pass kind stream state style)
    | Document_types -> (
        match kind with
        | Word when mem document_types (Stream.current stream) ->
            finish state state.context.phase (Some "tag")
        | _ -> at_block kind stream state style)
    | At_block -> at_block kind stream state style
    | At_component_block -> (
        match kind with
        | Punctuation '}' -> pop_and_pass 1 kind stream state style
        | Punctuation '{' -> after_at_block ~indent:false stream state style
        | Word -> finish state state.context.phase (Some "error")
        | _ -> finish state state.context.phase style)
    | At_block_parentheses -> (
        match kind with
        | Punctuation ')' -> finish state (pop state) style
        | Punctuation ('{' | '}') -> pop_and_pass 2 kind stream state style
        | _ -> at_block kind stream state style)
    | Before_restricted_block -> (
        match kind with
        | Punctuation '{' ->
            finish state (push state stream Restricted_block) style
        | Word when state.restriction = Counter_style ->
            finish state Before_restricted_block (Some "variable")
        | _ -> pass kind stream state style)
    | Restricted_block -> (
        match kind with
        | Punctuation '}' ->
            state.restriction <- Other;
            finish state (pop state) style
        | Word ->
            let invalid =
              match state.restriction with
              | Font_face -> not (mem font_properties (current_word stream))
              | Counter_style ->
                  not (mem counter_descriptors (current_word stream))
              | Other -> false
            in
            finish state Maybe_property
              (Some (if invalid then "error" else "property"))
        | _ -> finish state Restricted_block style)
    | Keyframes -> (
        match kind with
        | Word -> finish state Keyframes (Some "variable")
        | Punctuation '{' -> finish state (push state stream Top) style
        | _ -> pass kind stream state style)
    | At -> (
        match kind with
        | Punctuation ';' -> finish state (pop state) style
        | Punctuation ('{' | '}') -> pop_and_pass 1 kind stream state style
        | Word -> finish state At (Some "tag")
        | Hash -> finish state At (Some "builtin")
        | _ -> finish state At style)
    | In_interpolation -> (
        match kind with
        | Punctuation '}' -> finish state (pop state) style
        | Punctuation ('{' | ';') -> pop_and_pass 1 kind stream state style
        | Word -> finish state In_interpolation (Some "variable")
        | Variable | Punctuation ('(' | ')') ->
            finish state In_interpolation style
        | _ -> finish state In_interpolation (Some "error"))
  and pass kind stream state style =
    parse state.context.phase kind stream state style
  and pop_and_pass n kind stream state style =
    for _ = 1 to n do
      ignore (pop state)
    done;
    pass kind stream state style
  and top kind stream state style =
    match kind with
    | Punctuation '{' -> finish state (push state stream Block) style
    | Punctuation '}' when Option.is_some state.context.parent ->
        finish state (pop state) style
    | At_rule rule when config.supports_at_component && is_component rule ->
        finish state (push state stream At_component_block) style
    | At_rule rule
      when equals ~caseless:true rule "@document"
           || equals ~caseless:true rule "@-moz-document" ->
        finish state (push state stream Document_types) style
    | At_rule rule
      when equals ~caseless:true rule "@media"
           || equals ~caseless:true rule "@supports"
           || equals ~caseless:true rule "@import" ->
        finish state (push state stream At_block) style
    | At_rule rule
      when starts ~caseless:true rule 0 "@font-face"
           || starts ~caseless:true rule 0 "@counter-style" ->
        state.restriction <-
          (if equals rule "@font-face" then Font_face
           else if equals rule "@counter-style" then Counter_style
           else Other);
        finish state Before_restricted_block style
    | At_rule rule when is_keyframes rule -> finish state Keyframes style
    | At_rule rule when at rule 0 = 64 ->
        finish state (push state stream At) style
    | Hash -> finish state state.context.phase (Some "builtin")
    | Word -> finish state state.context.phase (Some "tag")
    | Variable_definition -> finish state Maybe_property style
    | Interpolation -> finish state (push state stream In_interpolation) style
    | Punctuation ':' -> finish state Pseudo style
    | Punctuation '(' when config.allow_nested ->
        finish state (push state stream Parentheses) style
    | _ -> finish state state.context.phase style
  and at_block kind stream state style =
    match kind with
    | Punctuation '(' ->
        finish state (push state stream At_block_parentheses) style
    | Punctuation ('}' | ';') -> pop_and_pass 1 kind stream state style
    | Punctuation '{' -> after_at_block stream state style
    | Interpolation -> finish state (push state stream In_interpolation) style
    | Word ->
        let word = current_word stream in
        let style =
          if
            equals ~caseless:true word "only"
            || equals ~caseless:true word "not"
            || equals ~caseless:true word "and"
            || equals ~caseless:true word "or"
          then "keyword"
          else if mem media_types word then "attribute"
          else if mem media_features word then "property"
          else if mem media_values word then "keyword"
          else if mem properties word then "property"
          else if mem non_standard_properties word then non_standard_style
          else if mem values word then "atom"
          else if mem colors word then "keyword"
          else "error"
        in
        finish state state.context.phase (Some style)
    | _ -> finish state state.context.phase style
  and after_at_block ?(indent = true) stream state style =
    ignore (pop state);
    let next = if config.allow_nested then Block else Top in
    finish state (push ~indent state stream next) style
  in
  let previous_type = ref Unknown in
  let token stream state =
    if Stream.sol stream then state.failed_function <- None;
    let parsed_result = function
      | Token (style, kind) ->
          (previous_type :=
             match kind with
             | At_rule rule -> At_rule (Text.compact rule)
             | other -> other);
          if kind = Comment then style
          else parse state.phase kind stream state style
      | Style style ->
          let kind = !previous_type in
          if kind = Comment then style
          else parse state.phase kind stream state style
      | Fallback -> None
    in
    let style =
      match state.lexer with
      | Base when Stream.eat_space stream -> None
      | Base -> parsed_result (base_lexer hooks stream state)
      | Quoted quote -> parsed_result (token_string quote stream state)
      | Parenthesized -> parsed_result (token_parenthesized stream state)
      | C_comment -> parsed_result (token_c_comment stream state)
      | Custom tokenizer -> parsed_result (tokenizer stream state)
    in
    (match state.failed_function with
    | Some (_, _, stop) when Stream.pos stream >= stop ->
        state.failed_function <- None
    | _ -> ());
    style
  in
  let start_state _ =
    let phase = if config.inline then Block else Top in
    {
      lexer = Base;
      phase;
      restriction = Other;
      context = { phase; indent = 0; parent = None };
      failed_function = None;
    }
  in
  let copy_state state = { state with failed_function = None } in
  let blank_line state _ = state.failed_function <- None in
  let language_data =
    Mode.data ?line:config.line_comment ~block:("/*", "*/") ~indent_on_input
      ~autocomplete:keywords.all []
  in
  Mode.Parser.create ~name:config.name ~start_state ~copy_state ~blank_line
    ~indent ~language_data token

let document_types = [ "domain"; "regexp"; "url"; "url-prefix" ]

let media_types =
  [
    "all";
    "aural";
    "braille";
    "handheld";
    "print";
    "projection";
    "screen";
    "tty";
    "tv";
    "embossed";
  ]

let media_features =
  [
    "width";
    "min-width";
    "max-width";
    "height";
    "min-height";
    "max-height";
    "device-width";
    "min-device-width";
    "max-device-width";
    "device-height";
    "min-device-height";
    "max-device-height";
    "aspect-ratio";
    "min-aspect-ratio";
    "max-aspect-ratio";
    "device-aspect-ratio";
    "min-device-aspect-ratio";
    "max-device-aspect-ratio";
    "color";
    "min-color";
    "max-color";
    "color-index";
    "min-color-index";
    "max-color-index";
    "monochrome";
    "min-monochrome";
    "max-monochrome";
    "resolution";
    "min-resolution";
    "max-resolution";
    "scan";
    "grid";
    "orientation";
    "device-pixel-ratio";
    "min-device-pixel-ratio";
    "max-device-pixel-ratio";
    "pointer";
    "any-pointer";
    "hover";
    "any-hover";
    "prefers-color-scheme";
    "dynamic-range";
    "video-dynamic-range";
  ]

let media_value_keywords =
  [
    "landscape";
    "portrait";
    "none";
    "coarse";
    "fine";
    "on-demand";
    "hover";
    "interlace";
    "progressive";
    "dark";
    "light";
    "standard";
    "high";
  ]

let property_keywords =
  [
    "align-content";
    "align-items";
    "align-self";
    "alignment-adjust";
    "alignment-baseline";
    "all";
    "anchor-point";
    "animation";
    "animation-delay";
    "animation-direction";
    "animation-duration";
    "animation-fill-mode";
    "animation-iteration-count";
    "animation-name";
    "animation-play-state";
    "animation-timing-function";
    "appearance";
    "azimuth";
    "backdrop-filter";
    "backface-visibility";
    "background";
    "background-attachment";
    "background-blend-mode";
    "background-clip";
    "background-color";
    "background-image";
    "background-origin";
    "background-position";
    "background-position-x";
    "background-position-y";
    "background-repeat";
    "background-size";
    "baseline-shift";
    "binding";
    "bleed";
    "block-size";
    "bookmark-label";
    "bookmark-level";
    "bookmark-state";
    "bookmark-target";
    "border";
    "border-bottom";
    "border-bottom-color";
    "border-bottom-left-radius";
    "border-bottom-right-radius";
    "border-bottom-style";
    "border-bottom-width";
    "border-collapse";
    "border-color";
    "border-image";
    "border-image-outset";
    "border-image-repeat";
    "border-image-slice";
    "border-image-source";
    "border-image-width";
    "border-left";
    "border-left-color";
    "border-left-style";
    "border-left-width";
    "border-radius";
    "border-right";
    "border-right-color";
    "border-right-style";
    "border-right-width";
    "border-spacing";
    "border-style";
    "border-top";
    "border-top-color";
    "border-top-left-radius";
    "border-top-right-radius";
    "border-top-style";
    "border-top-width";
    "border-width";
    "bottom";
    "box-decoration-break";
    "box-shadow";
    "box-sizing";
    "break-after";
    "break-before";
    "break-inside";
    "caption-side";
    "caret-color";
    "clear";
    "clip";
    "color";
    "color-profile";
    "column-count";
    "column-fill";
    "column-gap";
    "column-rule";
    "column-rule-color";
    "column-rule-style";
    "column-rule-width";
    "column-span";
    "column-width";
    "columns";
    "contain";
    "content";
    "counter-increment";
    "counter-reset";
    "crop";
    "cue";
    "cue-after";
    "cue-before";
    "cursor";
    "direction";
    "display";
    "dominant-baseline";
    "drop-initial-after-adjust";
    "drop-initial-after-align";
    "drop-initial-before-adjust";
    "drop-initial-before-align";
    "drop-initial-size";
    "drop-initial-value";
    "elevation";
    "empty-cells";
    "fit";
    "fit-content";
    "fit-position";
    "flex";
    "flex-basis";
    "flex-direction";
    "flex-flow";
    "flex-grow";
    "flex-shrink";
    "flex-wrap";
    "float";
    "float-offset";
    "flow-from";
    "flow-into";
    "font";
    "font-family";
    "font-feature-settings";
    "font-kerning";
    "font-language-override";
    "font-optical-sizing";
    "font-size";
    "font-size-adjust";
    "font-stretch";
    "font-style";
    "font-synthesis";
    "font-variant";
    "font-variant-alternates";
    "font-variant-caps";
    "font-variant-east-asian";
    "font-variant-ligatures";
    "font-variant-numeric";
    "font-variant-position";
    "font-variation-settings";
    "font-weight";
    "gap";
    "grid";
    "grid-area";
    "grid-auto-columns";
    "grid-auto-flow";
    "grid-auto-rows";
    "grid-column";
    "grid-column-end";
    "grid-column-gap";
    "grid-column-start";
    "grid-gap";
    "grid-row";
    "grid-row-end";
    "grid-row-gap";
    "grid-row-start";
    "grid-template";
    "grid-template-areas";
    "grid-template-columns";
    "grid-template-rows";
    "hanging-punctuation";
    "height";
    "hyphens";
    "icon";
    "image-orientation";
    "image-rendering";
    "image-resolution";
    "inline-box-align";
    "inset";
    "inset-block";
    "inset-block-end";
    "inset-block-start";
    "inset-inline";
    "inset-inline-end";
    "inset-inline-start";
    "isolation";
    "justify-content";
    "justify-items";
    "justify-self";
    "left";
    "letter-spacing";
    "line-break";
    "line-height";
    "line-height-step";
    "line-stacking";
    "line-stacking-ruby";
    "line-stacking-shift";
    "line-stacking-strategy";
    "list-style";
    "list-style-image";
    "list-style-position";
    "list-style-type";
    "margin";
    "margin-bottom";
    "margin-left";
    "margin-right";
    "margin-top";
    "marks";
    "marquee-direction";
    "marquee-loop";
    "marquee-play-count";
    "marquee-speed";
    "marquee-style";
    "mask-clip";
    "mask-composite";
    "mask-image";
    "mask-mode";
    "mask-origin";
    "mask-position";
    "mask-repeat";
    "mask-size";
    "mask-type";
    "max-block-size";
    "max-height";
    "max-inline-size";
    "max-width";
    "min-block-size";
    "min-height";
    "min-inline-size";
    "min-width";
    "mix-blend-mode";
    "move-to";
    "nav-down";
    "nav-index";
    "nav-left";
    "nav-right";
    "nav-up";
    "object-fit";
    "object-position";
    "offset";
    "offset-anchor";
    "offset-distance";
    "offset-path";
    "offset-position";
    "offset-rotate";
    "opacity";
    "order";
    "orphans";
    "outline";
    "outline-color";
    "outline-offset";
    "outline-style";
    "outline-width";
    "overflow";
    "overflow-style";
    "overflow-wrap";
    "overflow-x";
    "overflow-y";
    "padding";
    "padding-bottom";
    "padding-left";
    "padding-right";
    "padding-top";
    "page";
    "page-break-after";
    "page-break-before";
    "page-break-inside";
    "page-policy";
    "pause";
    "pause-after";
    "pause-before";
    "perspective";
    "perspective-origin";
    "pitch";
    "pitch-range";
    "place-content";
    "place-items";
    "place-self";
    "play-during";
    "position";
    "presentation-level";
    "punctuation-trim";
    "quotes";
    "region-break-after";
    "region-break-before";
    "region-break-inside";
    "region-fragment";
    "rendering-intent";
    "resize";
    "rest";
    "rest-after";
    "rest-before";
    "richness";
    "right";
    "rotate";
    "rotation";
    "rotation-point";
    "row-gap";
    "ruby-align";
    "ruby-overhang";
    "ruby-position";
    "ruby-span";
    "scale";
    "scroll-behavior";
    "scroll-margin";
    "scroll-margin-block";
    "scroll-margin-block-end";
    "scroll-margin-block-start";
    "scroll-margin-bottom";
    "scroll-margin-inline";
    "scroll-margin-inline-end";
    "scroll-margin-inline-start";
    "scroll-margin-left";
    "scroll-margin-right";
    "scroll-margin-top";
    "scroll-padding";
    "scroll-padding-block";
    "scroll-padding-block-end";
    "scroll-padding-block-start";
    "scroll-padding-bottom";
    "scroll-padding-inline";
    "scroll-padding-inline-end";
    "scroll-padding-inline-start";
    "scroll-padding-left";
    "scroll-padding-right";
    "scroll-padding-top";
    "scroll-snap-align";
    "scroll-snap-type";
    "shape-image-threshold";
    "shape-inside";
    "shape-margin";
    "shape-outside";
    "size";
    "speak";
    "speak-as";
    "speak-header";
    "speak-numeral";
    "speak-punctuation";
    "speech-rate";
    "stress";
    "string-set";
    "tab-size";
    "table-layout";
    "target";
    "target-name";
    "target-new";
    "target-position";
    "text-align";
    "text-align-last";
    "text-combine-upright";
    "text-decoration";
    "text-decoration-color";
    "text-decoration-line";
    "text-decoration-skip";
    "text-decoration-skip-ink";
    "text-decoration-style";
    "text-emphasis";
    "text-emphasis-color";
    "text-emphasis-position";
    "text-emphasis-style";
    "text-height";
    "text-indent";
    "text-justify";
    "text-orientation";
    "text-outline";
    "text-overflow";
    "text-rendering";
    "text-shadow";
    "text-size-adjust";
    "text-space-collapse";
    "text-transform";
    "text-underline-position";
    "text-wrap";
    "top";
    "touch-action";
    "transform";
    "transform-origin";
    "transform-style";
    "transition";
    "transition-delay";
    "transition-duration";
    "transition-property";
    "transition-timing-function";
    "translate";
    "unicode-bidi";
    "user-select";
    "vertical-align";
    "visibility";
    "voice-balance";
    "voice-duration";
    "voice-family";
    "voice-pitch";
    "voice-range";
    "voice-rate";
    "voice-stress";
    "voice-volume";
    "volume";
    "white-space";
    "widows";
    "width";
    "will-change";
    "word-break";
    "word-spacing";
    "word-wrap";
    "writing-mode";
    "z-index";
    "clip-path";
    "clip-rule";
    "mask";
    "enable-background";
    "filter";
    "flood-color";
    "flood-opacity";
    "lighting-color";
    "stop-color";
    "stop-opacity";
    "pointer-events";
    "color-interpolation";
    "color-interpolation-filters";
    "color-rendering";
    "fill";
    "fill-opacity";
    "fill-rule";
    "image-rendering";
    "marker";
    "marker-end";
    "marker-mid";
    "marker-start";
    "paint-order";
    "shape-rendering";
    "stroke";
    "stroke-dasharray";
    "stroke-dashoffset";
    "stroke-linecap";
    "stroke-linejoin";
    "stroke-miterlimit";
    "stroke-opacity";
    "stroke-width";
    "text-rendering";
    "baseline-shift";
    "dominant-baseline";
    "glyph-orientation-horizontal";
    "glyph-orientation-vertical";
    "text-anchor";
    "writing-mode";
  ]

let non_standard_property_keywords =
  [
    "accent-color";
    "aspect-ratio";
    "border-block";
    "border-block-color";
    "border-block-end";
    "border-block-end-color";
    "border-block-end-style";
    "border-block-end-width";
    "border-block-start";
    "border-block-start-color";
    "border-block-start-style";
    "border-block-start-width";
    "border-block-style";
    "border-block-width";
    "border-inline";
    "border-inline-color";
    "border-inline-end";
    "border-inline-end-color";
    "border-inline-end-style";
    "border-inline-end-width";
    "border-inline-start";
    "border-inline-start-color";
    "border-inline-start-style";
    "border-inline-start-width";
    "border-inline-style";
    "border-inline-width";
    "content-visibility";
    "margin-block";
    "margin-block-end";
    "margin-block-start";
    "margin-inline";
    "margin-inline-end";
    "margin-inline-start";
    "overflow-anchor";
    "overscroll-behavior";
    "padding-block";
    "padding-block-end";
    "padding-block-start";
    "padding-inline";
    "padding-inline-end";
    "padding-inline-start";
    "scroll-snap-stop";
    "scrollbar-3d-light-color";
    "scrollbar-arrow-color";
    "scrollbar-base-color";
    "scrollbar-dark-shadow-color";
    "scrollbar-face-color";
    "scrollbar-highlight-color";
    "scrollbar-shadow-color";
    "scrollbar-track-color";
    "searchfield-cancel-button";
    "searchfield-decoration";
    "searchfield-results-button";
    "searchfield-results-decoration";
    "shape-inside";
    "zoom";
  ]

let font_properties =
  [
    "font-display";
    "font-family";
    "src";
    "unicode-range";
    "font-variant";
    "font-feature-settings";
    "font-stretch";
    "font-weight";
    "font-style";
  ]

let counter_descriptors =
  [
    "additive-symbols";
    "fallback";
    "negative";
    "pad";
    "prefix";
    "range";
    "speak-as";
    "suffix";
    "symbols";
    "system";
  ]

let color_keywords =
  [
    "aliceblue";
    "antiquewhite";
    "aqua";
    "aquamarine";
    "azure";
    "beige";
    "bisque";
    "black";
    "blanchedalmond";
    "blue";
    "blueviolet";
    "brown";
    "burlywood";
    "cadetblue";
    "chartreuse";
    "chocolate";
    "coral";
    "cornflowerblue";
    "cornsilk";
    "crimson";
    "cyan";
    "darkblue";
    "darkcyan";
    "darkgoldenrod";
    "darkgray";
    "darkgreen";
    "darkgrey";
    "darkkhaki";
    "darkmagenta";
    "darkolivegreen";
    "darkorange";
    "darkorchid";
    "darkred";
    "darksalmon";
    "darkseagreen";
    "darkslateblue";
    "darkslategray";
    "darkslategrey";
    "darkturquoise";
    "darkviolet";
    "deeppink";
    "deepskyblue";
    "dimgray";
    "dimgrey";
    "dodgerblue";
    "firebrick";
    "floralwhite";
    "forestgreen";
    "fuchsia";
    "gainsboro";
    "ghostwhite";
    "gold";
    "goldenrod";
    "gray";
    "grey";
    "green";
    "greenyellow";
    "honeydew";
    "hotpink";
    "indianred";
    "indigo";
    "ivory";
    "khaki";
    "lavender";
    "lavenderblush";
    "lawngreen";
    "lemonchiffon";
    "lightblue";
    "lightcoral";
    "lightcyan";
    "lightgoldenrodyellow";
    "lightgray";
    "lightgreen";
    "lightgrey";
    "lightpink";
    "lightsalmon";
    "lightseagreen";
    "lightskyblue";
    "lightslategray";
    "lightslategrey";
    "lightsteelblue";
    "lightyellow";
    "lime";
    "limegreen";
    "linen";
    "magenta";
    "maroon";
    "mediumaquamarine";
    "mediumblue";
    "mediumorchid";
    "mediumpurple";
    "mediumseagreen";
    "mediumslateblue";
    "mediumspringgreen";
    "mediumturquoise";
    "mediumvioletred";
    "midnightblue";
    "mintcream";
    "mistyrose";
    "moccasin";
    "navajowhite";
    "navy";
    "oldlace";
    "olive";
    "olivedrab";
    "orange";
    "orangered";
    "orchid";
    "palegoldenrod";
    "palegreen";
    "paleturquoise";
    "palevioletred";
    "papayawhip";
    "peachpuff";
    "peru";
    "pink";
    "plum";
    "powderblue";
    "purple";
    "rebeccapurple";
    "red";
    "rosybrown";
    "royalblue";
    "saddlebrown";
    "salmon";
    "sandybrown";
    "seagreen";
    "seashell";
    "sienna";
    "silver";
    "skyblue";
    "slateblue";
    "slategray";
    "slategrey";
    "snow";
    "springgreen";
    "steelblue";
    "tan";
    "teal";
    "thistle";
    "tomato";
    "turquoise";
    "violet";
    "wheat";
    "white";
    "whitesmoke";
    "yellow";
    "yellowgreen";
  ]

let value_keywords =
  [
    "above";
    "absolute";
    "activeborder";
    "additive";
    "activecaption";
    "afar";
    "after-white-space";
    "ahead";
    "alias";
    "all";
    "all-scroll";
    "alphabetic";
    "alternate";
    "always";
    "amharic";
    "amharic-abegede";
    "antialiased";
    "appworkspace";
    "arabic-indic";
    "armenian";
    "asterisks";
    "attr";
    "auto";
    "auto-flow";
    "avoid";
    "avoid-column";
    "avoid-page";
    "avoid-region";
    "axis-pan";
    "background";
    "backwards";
    "baseline";
    "below";
    "bidi-override";
    "binary";
    "bengali";
    "blink";
    "block";
    "block-axis";
    "blur";
    "bold";
    "bolder";
    "border";
    "border-box";
    "both";
    "bottom";
    "break";
    "break-all";
    "break-word";
    "brightness";
    "bullets";
    "button";
    "buttonface";
    "buttonhighlight";
    "buttonshadow";
    "buttontext";
    "calc";
    "cambodian";
    "capitalize";
    "caps-lock-indicator";
    "caption";
    "captiontext";
    "caret";
    "cell";
    "center";
    "checkbox";
    "circle";
    "cjk-decimal";
    "cjk-earthly-branch";
    "cjk-heavenly-stem";
    "cjk-ideographic";
    "clear";
    "clip";
    "close-quote";
    "col-resize";
    "collapse";
    "color";
    "color-burn";
    "color-dodge";
    "column";
    "column-reverse";
    "compact";
    "condensed";
    "conic-gradient";
    "contain";
    "content";
    "contents";
    "content-box";
    "context-menu";
    "continuous";
    "contrast";
    "copy";
    "counter";
    "counters";
    "cover";
    "crop";
    "cross";
    "crosshair";
    "cubic-bezier";
    "currentcolor";
    "cursive";
    "cyclic";
    "darken";
    "dashed";
    "decimal";
    "decimal-leading-zero";
    "default";
    "default-button";
    "dense";
    "destination-atop";
    "destination-in";
    "destination-out";
    "destination-over";
    "devanagari";
    "difference";
    "disc";
    "discard";
    "disclosure-closed";
    "disclosure-open";
    "document";
    "dot-dash";
    "dot-dot-dash";
    "dotted";
    "double";
    "down";
    "drop-shadow";
    "e-resize";
    "ease";
    "ease-in";
    "ease-in-out";
    "ease-out";
    "element";
    "ellipse";
    "ellipsis";
    "embed";
    "end";
    "ethiopic";
    "ethiopic-abegede";
    "ethiopic-abegede-am-et";
    "ethiopic-abegede-gez";
    "ethiopic-abegede-ti-er";
    "ethiopic-abegede-ti-et";
    "ethiopic-halehame-aa-er";
    "ethiopic-halehame-aa-et";
    "ethiopic-halehame-am-et";
    "ethiopic-halehame-gez";
    "ethiopic-halehame-om-et";
    "ethiopic-halehame-sid-et";
    "ethiopic-halehame-so-et";
    "ethiopic-halehame-ti-er";
    "ethiopic-halehame-ti-et";
    "ethiopic-halehame-tig";
    "ethiopic-numeric";
    "ew-resize";
    "exclusion";
    "expanded";
    "extends";
    "extra-condensed";
    "extra-expanded";
    "fantasy";
    "fast";
    "fill";
    "fill-box";
    "fixed";
    "flat";
    "flex";
    "flex-end";
    "flex-start";
    "footnotes";
    "forwards";
    "from";
    "geometricPrecision";
    "georgian";
    "grayscale";
    "graytext";
    "grid";
    "groove";
    "gujarati";
    "gurmukhi";
    "hand";
    "hangul";
    "hangul-consonant";
    "hard-light";
    "hebrew";
    "help";
    "hidden";
    "hide";
    "higher";
    "highlight";
    "highlighttext";
    "hiragana";
    "hiragana-iroha";
    "horizontal";
    "hsl";
    "hsla";
    "hue";
    "hue-rotate";
    "icon";
    "ignore";
    "inactiveborder";
    "inactivecaption";
    "inactivecaptiontext";
    "infinite";
    "infobackground";
    "infotext";
    "inherit";
    "initial";
    "inline";
    "inline-axis";
    "inline-block";
    "inline-flex";
    "inline-grid";
    "inline-table";
    "inset";
    "inside";
    "intrinsic";
    "invert";
    "italic";
    "japanese-formal";
    "japanese-informal";
    "justify";
    "kannada";
    "katakana";
    "katakana-iroha";
    "keep-all";
    "khmer";
    "korean-hangul-formal";
    "korean-hanja-formal";
    "korean-hanja-informal";
    "landscape";
    "lao";
    "large";
    "larger";
    "left";
    "level";
    "lighter";
    "lighten";
    "line-through";
    "linear";
    "linear-gradient";
    "lines";
    "list-item";
    "listbox";
    "listitem";
    "local";
    "logical";
    "loud";
    "lower";
    "lower-alpha";
    "lower-armenian";
    "lower-greek";
    "lower-hexadecimal";
    "lower-latin";
    "lower-norwegian";
    "lower-roman";
    "lowercase";
    "ltr";
    "luminosity";
    "malayalam";
    "manipulation";
    "match";
    "matrix";
    "matrix3d";
    "media-play-button";
    "media-slider";
    "media-sliderthumb";
    "media-volume-slider";
    "media-volume-sliderthumb";
    "medium";
    "menu";
    "menulist";
    "menulist-button";
    "menutext";
    "message-box";
    "middle";
    "min-intrinsic";
    "mix";
    "mongolian";
    "monospace";
    "move";
    "multiple";
    "multiple_mask_images";
    "multiply";
    "myanmar";
    "n-resize";
    "narrower";
    "ne-resize";
    "nesw-resize";
    "no-close-quote";
    "no-drop";
    "no-open-quote";
    "no-repeat";
    "none";
    "normal";
    "not-allowed";
    "nowrap";
    "ns-resize";
    "numbers";
    "numeric";
    "nw-resize";
    "nwse-resize";
    "oblique";
    "octal";
    "opacity";
    "open-quote";
    "optimizeLegibility";
    "optimizeSpeed";
    "oriya";
    "oromo";
    "outset";
    "outside";
    "outside-shape";
    "overlay";
    "overline";
    "padding";
    "padding-box";
    "painted";
    "page";
    "paused";
    "persian";
    "perspective";
    "pinch-zoom";
    "plus-darker";
    "plus-lighter";
    "pointer";
    "polygon";
    "portrait";
    "pre";
    "pre-line";
    "pre-wrap";
    "preserve-3d";
    "progress";
    "push-button";
    "radial-gradient";
    "radio";
    "read-only";
    "read-write";
    "read-write-plaintext-only";
    "rectangle";
    "region";
    "relative";
    "repeat";
    "repeating-linear-gradient";
    "repeating-radial-gradient";
    "repeating-conic-gradient";
    "repeat-x";
    "repeat-y";
    "reset";
    "reverse";
    "rgb";
    "rgba";
    "ridge";
    "right";
    "rotate";
    "rotate3d";
    "rotateX";
    "rotateY";
    "rotateZ";
    "round";
    "row";
    "row-resize";
    "row-reverse";
    "rtl";
    "run-in";
    "running";
    "s-resize";
    "sans-serif";
    "saturate";
    "saturation";
    "scale";
    "scale3d";
    "scaleX";
    "scaleY";
    "scaleZ";
    "screen";
    "scroll";
    "scrollbar";
    "scroll-position";
    "se-resize";
    "searchfield";
    "searchfield-cancel-button";
    "searchfield-decoration";
    "searchfield-results-button";
    "searchfield-results-decoration";
    "self-start";
    "self-end";
    "semi-condensed";
    "semi-expanded";
    "separate";
    "sepia";
    "serif";
    "show";
    "sidama";
    "simp-chinese-formal";
    "simp-chinese-informal";
    "single";
    "skew";
    "skewX";
    "skewY";
    "skip-white-space";
    "slide";
    "slider-horizontal";
    "slider-vertical";
    "sliderthumb-horizontal";
    "sliderthumb-vertical";
    "slow";
    "small";
    "small-caps";
    "small-caption";
    "smaller";
    "soft-light";
    "solid";
    "somali";
    "source-atop";
    "source-in";
    "source-out";
    "source-over";
    "space";
    "space-around";
    "space-between";
    "space-evenly";
    "spell-out";
    "square";
    "square-button";
    "start";
    "static";
    "status-bar";
    "stretch";
    "stroke";
    "stroke-box";
    "sub";
    "subpixel-antialiased";
    "svg_masks";
    "super";
    "sw-resize";
    "symbolic";
    "symbols";
    "system-ui";
    "table";
    "table-caption";
    "table-cell";
    "table-column";
    "table-column-group";
    "table-footer-group";
    "table-header-group";
    "table-row";
    "table-row-group";
    "tamil";
    "telugu";
    "text";
    "text-bottom";
    "text-top";
    "textarea";
    "textfield";
    "thai";
    "thick";
    "thin";
    "threeddarkshadow";
    "threedface";
    "threedhighlight";
    "threedlightshadow";
    "threedshadow";
    "tibetan";
    "tigre";
    "tigrinya-er";
    "tigrinya-er-abegede";
    "tigrinya-et";
    "tigrinya-et-abegede";
    "to";
    "top";
    "trad-chinese-formal";
    "trad-chinese-informal";
    "transform";
    "translate";
    "translate3d";
    "translateX";
    "translateY";
    "translateZ";
    "transparent";
    "ultra-condensed";
    "ultra-expanded";
    "underline";
    "unidirectional-pan";
    "unset";
    "up";
    "upper-alpha";
    "upper-armenian";
    "upper-greek";
    "upper-hexadecimal";
    "upper-latin";
    "upper-norwegian";
    "upper-roman";
    "uppercase";
    "urdu";
    "url";
    "var";
    "vertical";
    "vertical-text";
    "view-box";
    "visible";
    "visibleFill";
    "visiblePainted";
    "visibleStroke";
    "visual";
    "w-resize";
    "wait";
    "wave";
    "wider";
    "window";
    "windowframe";
    "windowtext";
    "words";
    "wrap";
    "wrap-reverse";
    "x-large";
    "x-small";
    "xor";
    "xx-large";
    "xx-small";
  ]

let keywords =
  {
    properties = property_keywords;
    colors = color_keywords;
    fonts = font_properties;
    values = value_keywords;
    all =
      List.concat
        [
          document_types;
          media_types;
          media_features;
          media_value_keywords;
          property_keywords;
          non_standard_property_keywords;
          color_keywords;
          value_keywords;
        ];
  }

let default_config =
  {
    name = "";
    inline = false;
    token_hooks = [ (47, c_comment_hook) ];
    document_types;
    media_types;
    media_features;
    media_value_keywords;
    property_keywords;
    non_standard_property_keywords;
    font_properties;
    counter_descriptors;
    color_keywords;
    value_keywords;
    allow_nested = false;
    line_comment = None;
    supports_at_component = false;
    highlight_non_standard_property_keywords = true;
  }

let default_keyword_sets =
  [
    document_types;
    media_types;
    media_features;
    media_value_keywords;
    property_keywords;
    non_standard_property_keywords;
    font_properties;
    counter_descriptors;
    color_keywords;
    value_keywords;
  ]
  |> List.map (fun words -> (words, keyword_set ~fold:true words))

let configured_keyword_set words =
  match
    List.find_opt (fun (default, _) -> default == words) default_keyword_sets
  with
  | Some (_, set) -> set
  | None -> keyword_set ~fold:false words

let mk_css config = create_mode configured_keyword_set config keywords
let css = mk_css { default_config with name = "css" }

let s_css =
  mk_css
    {
      default_config with
      name = "scss";
      allow_nested = true;
      line_comment = Some "//";
      token_hooks =
        [
          (47, slash_hook);
          (58, colon_hook);
          (36, dollar_hook);
          (35, scss_hash_hook);
        ];
    }

let less =
  mk_css
    {
      default_config with
      name = "less";
      allow_nested = true;
      line_comment = Some "//";
      token_hooks =
        [
          (47, slash_hook);
          (64, less_at_hook);
          (38, fun _ _ -> Token (Some "atom", Atom));
        ];
    }

let gss =
  mk_css { default_config with name = "gss"; supports_at_component = true }
