(* Ported from @codemirror/legacy-modes mode/xml.js at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text
module Lowercase = Codemirror_unicode.Case

module Name = struct
  type t = Text.t

  let compare left right =
    let length = Text.length left in
    let by_length = Int.compare length (Text.length right) in
    if by_length <> 0 || left == right then by_length
    else
      let rec compare_at index =
        if index = length then 0
        else
          let order =
            Int.compare (Text.get left index) (Text.get right index)
          in
          if order = 0 then compare_at (index + 1) else order
      in
      compare_at 0
end

module Names = Set.Make (Name)
module Grabbers = Map.Make (Name)

let names strings = Names.of_list (List.map Mode.text strings)

let html_self_closers =
  names
    [
      "area";
      "base";
      "br";
      "col";
      "command";
      "embed";
      "frame";
      "hr";
      "img";
      "input";
      "keygen";
      "link";
      "meta";
      "param";
      "source";
      "track";
      "wbr";
      "menuitem";
    ]

let html_implicitly_closed =
  names
    [
      "dd";
      "li";
      "optgroup";
      "option";
      "p";
      "rp";
      "rt";
      "tbody";
      "td";
      "tfoot";
      "th";
      "tr";
    ]

let html_grabbers =
  List.fold_left
    (fun table (tag, children) ->
      Grabbers.add (Mode.text tag) (names children) table)
    Grabbers.empty
    [
      ("dd", [ "dd"; "dt" ]);
      ("dt", [ "dd"; "dt" ]);
      ("li", [ "li" ]);
      ("option", [ "option"; "optgroup" ]);
      ("optgroup", [ "optgroup" ]);
      ( "p",
        [
          "address";
          "article";
          "aside";
          "blockquote";
          "dir";
          "div";
          "dl";
          "fieldset";
          "footer";
          "form";
          "h1";
          "h2";
          "h3";
          "h4";
          "h5";
          "h6";
          "header";
          "hgroup";
          "hr";
          "menu";
          "nav";
          "ol";
          "p";
          "pre";
          "section";
          "table";
          "ul";
        ] );
      ("rp", [ "rp"; "rt" ]);
      ("rt", [ "rp"; "rt" ]);
      ("tbody", [ "tbody"; "tfoot" ]);
      ("td", [ "td"; "th" ]);
      ("tfoot", [ "tbody" ]);
      ("th", [ "td"; "th" ]);
      ("thead", [ "tbody"; "tfoot" ]);
      ("tr", [ "tr" ]);
    ]

let html_no_indent = names [ "pre" ]

(* The indentation lookahead uses a property lookup rather than testing whether
   the parent is an own property. Lowercased names can reach these two inherited
   properties of the upstream tables. *)
let inherited_grabbers =
  Grabbers.empty
  |> Grabbers.add (Mode.text "__proto__") (names [ "__proto__"; "constructor" ])
  |> Grabbers.add (Mode.text "constructor")
       (names
          [
            "assign";
            "create";
            "entries";
            "freeze";
            "is";
            "keys";
            "length";
            "name";
            "prototype";
            "seal";
            "values";
          ])

type configuration = Xml | Html

type config = {
  auto_self_closers : Names.t;
  implicitly_closed : Names.t;
  context_grabbers : Names.t Grabbers.t;
  do_not_indent : Names.t;
  allow_unquoted : bool;
  allow_missing : bool;
  allow_missing_tag_name : bool;
  match_closing : bool;
  multiline_tag_indent_past_tag : bool;
  multiline_tag_indent_factor : float;
  align_cdata : bool;
}

type block = Cdata | Comment | Processing_instruction

type lexer =
  | In_text
  | In_tag
  | In_attribute of { quote : int; column : int }
  | In_block of block
  | In_doctype of int

type attribute = Between | Need_equals | Need_value | In_value
type opening = { name : Text.t; column : int }

type grammar =
  | Base
  | Tag_name of int
  | Attributes of opening * attribute
  | Close_tag_name
  | Closing
  | Closing_error

type context = {
  prev : context option;
  name : Text.t;
  folded_name : Text.t;
  indent : int;
  start_of_line : bool;
  no_indent : bool;
}

type slash_tail = { line : Text.t; first : int; limit : int }

type state = {
  mutable lexer : lexer;
  mutable grammar : grammar;
  mutable indented : int;
  mutable context : context option;
  mutable slash_tail : slash_tail option;
}

type current_tag = { name : Text.t; close : bool }
type mode = { parser : state Mode.t; configuration : configuration }

let start_state _ =
  {
    lexer = In_text;
    grammar = Base;
    indented = 0;
    context = None;
    slash_tail = None;
  }

let copy_state state = { state with slash_tail = None }

let name_of_grammar = function
  | Attributes (opening, _) when Text.length opening.name <> 0 -> Some opening
  | _ -> None

let skip_attribute state =
  match state.grammar with
  | Attributes (opening, Need_value) ->
      state.grammar <- Attributes (opening, Between)
  | _ -> ()

let xml_current_tag state =
  match name_of_grammar state.grammar with
  | Some opening -> Some { name = opening.name; close = false }
  | None -> None

let xml_current_context state =
  let rec collect acc = function
    | None -> acc
    | Some { prev; name; _ } -> collect (name :: acc) prev
  in
  collect [] state.context

type token =
  | Plain
  | Open_tag
  | Close_tag
  | End_tag
  | Self_close_tag
  | Equals
  | Word
  | Quoted
  | Atom
  | Comment_token
  | Meta
  | Error
  | Invalid
  | Invalid_open
  | Invalid_close

let tag_style = Some "tag"
let attribute_style = Some "attribute"
let string_style = Some "string"
let error_style = Some "error"
let angle_style = Some "angleBracket"
let invalid_style = Some "invalid"

let lexical_style = function
  | Plain | Equals -> None
  | Open_tag | Close_tag | End_tag | Self_close_tag -> angle_style
  | Word -> Some "word"
  | Quoted -> string_style
  | Atom -> Some "atom"
  | Comment_token -> Some "comment"
  | Meta -> Some "meta"
  | Error -> error_style
  | Invalid | Invalid_open | Invalid_close -> invalid_style

let digit code = code >= 0x30 && code <= 0x39
let lower_ascii code = code >= 0x61 && code <= 0x7a
let upper_ascii code = code >= 0x41 && code <= 0x5a

let word code =
  digit code || lower_ascii code || upper_ascii code || code = 0x5f

let hex code =
  digit code || (code >= 0x61 && code <= 0x66) || (code >= 0x41 && code <= 0x46)

let declaration_name code = word code || code = 0x2e || code = 0x2d
let entity_name code = declaration_name code || code = 0x3a

let peek_unit stream =
  let pos = Stream.pos stream in
  let line = Stream.string stream in
  if pos < 0 || pos >= Text.length line then -1 else Text.get line pos

let next_unit stream =
  let code = peek_unit stream in
  if not (Stream.eol stream) then Stream.set_pos stream (Stream.pos stream + 1);
  code

let eat_unit stream code =
  if peek_unit stream = code then (
    Stream.set_pos stream (Stream.pos stream + 1);
    true)
  else false

let rec skip_while line limit predicate index =
  if index < limit && predicate (Text.get line index) then
    skip_while line limit predicate (index + 1)
  else index

let eat_while stream predicate =
  let line = Stream.string stream in
  let start = Stream.pos stream in
  let stop = skip_while line (Text.length line) predicate start in
  Stream.set_pos stream stop;
  stop > start

let in_text_code code = code <> 0x26 && code <> 0x3c

let in_word = function
  | 0x22 | 0x27 | 0x3c | 0x3d | 0x3e -> false
  | code -> not (Stream.is_whitespace_code_unit code)

let comment_open = Mode.text "--"
let comment_close = Mode.text "-->"
let cdata_word = Mode.text "CDATA["
let cdata_open = Mode.text "<![CDATA["
let cdata_close = Mode.text "]]>"
let processing_close = Mode.text "?>"
let doctype_word = Mode.text "doctype"

let find_literal line ~start literal =
  let length = Text.length literal in
  let last = Text.length line - length in
  let rec matches at offset =
    offset = length
    || Text.get line (at + offset) = Text.get literal offset
       && matches at (offset + 1)
  in
  let rec search index =
    if index > last then None
    else if matches index 0 then Some index
    else search (index + 1)
  in
  search start

let lex_block stream state block =
  let terminator, token =
    match block with
    | Cdata -> (cdata_close, Atom)
    | Comment -> (comment_close, Comment_token)
    | Processing_instruction -> (processing_close, Meta)
  in
  (match
     find_literal (Stream.string stream) ~start:(Stream.pos stream) terminator
   with
  | Some index ->
      Stream.set_pos stream (index + Text.length terminator);
      state.lexer <- In_text
  | None -> Stream.skip_to_end stream);
  token

let lex_doctype stream state depth =
  let line = Stream.string stream in
  let limit = Text.length line in
  let rec scan index depth =
    if index = limit then (
      state.lexer <- In_doctype depth;
      Stream.set_pos stream index)
    else
      match Text.get line index with
      | 0x3c -> scan (index + 1) (depth + 1)
      | 0x3e when depth = 1 ->
          state.lexer <- In_text;
          Stream.set_pos stream (index + 1)
      | 0x3e -> scan (index + 1) (depth - 1)
      | _ -> scan (index + 1) depth
  in
  scan (Stream.pos stream) depth;
  Meta

let lex_in_text stream state =
  let start_block block =
    state.lexer <- In_block block;
    lex_block stream state block
  in
  match next_unit stream with
  | 0x3c ->
      if eat_unit stream 0x21 then
        if eat_unit stream 0x5b then
          if Stream.match_string stream cdata_word then start_block Cdata
          else Plain
        else if Stream.match_string stream comment_open then start_block Comment
        else if
          Stream.match_string ~lowercase:Lowercase.to_lowercase stream
            doctype_word
        then (
          ignore (eat_while stream declaration_name);
          lex_doctype stream state 1)
        else Plain
      else if eat_unit stream 0x3f then (
        ignore (eat_while stream declaration_name);
        state.lexer <- In_block Processing_instruction;
        Meta)
      else (
        state.lexer <- In_tag;
        if eat_unit stream 0x2f then Close_tag else Open_tag)
  | 0x26 ->
      let predicate =
        if eat_unit stream 0x23 then if eat_unit stream 0x78 then hex else digit
        else entity_name
      in
      if eat_while stream predicate && eat_unit stream 0x3b then Atom else Error
  | _ ->
      ignore (eat_while stream in_text_code);
      Plain

let lex_attribute stream state quote =
  let line = Stream.string stream in
  let limit = Text.length line in
  let stop =
    skip_while line limit (fun code -> code <> quote) (Stream.pos stream)
  in
  if stop = limit then Stream.set_pos stream limit
  else (
    Stream.set_pos stream (stop + 1);
    state.lexer <- In_tag);
  Quoted

let lex_word stream state =
  let line = Stream.string stream in
  let start = Stream.pos stream in
  match state.slash_tail with
  | Some tail
    when line == tail.line && start > tail.first && start <= tail.limit ->
      Word
  | _ ->
      let limit = skip_while line (Text.length line) in_word start in
      let rec trim_slashes stop =
        if stop > start && Text.get line (stop - 1) = 0x2f then
          trim_slashes (stop - 1)
        else stop
      in
      let stop = trim_slashes limit in
      (* The regexp leaves trailing slashes for later tokens. Remember its
         lookahead so that a run of slashes takes linear time across tokens. *)
      if stop <> limit then
        state.slash_tail <- Some { line; first = stop; limit };
      Stream.set_pos stream stop;
      Word

let lex_in_tag stream state =
  match next_unit stream with
  | 0x3e ->
      state.lexer <- In_text;
      End_tag
  | 0x2f when eat_unit stream 0x3e ->
      state.lexer <- In_text;
      Self_close_tag
  | 0x3d -> Equals
  | 0x3c -> (
      state.lexer <- In_text;
      state.grammar <- Base;
      match lex_in_text stream state with
      | Open_tag -> Invalid_open
      | Close_tag -> Invalid_close
      | _ -> Invalid)
  | (0x22 | 0x27) as quote ->
      state.lexer <- In_attribute { quote; column = Stream.column stream };
      lex_attribute stream state quote
  | _ -> lex_word stream state

let lex stream state =
  match state.lexer with
  | In_text -> lex_in_text stream state
  | In_tag -> lex_in_tag stream state
  | In_attribute { quote; _ } -> lex_attribute stream state quote
  | In_block block -> lex_block stream state block
  | In_doctype depth -> lex_doctype stream state depth

let pop_context state =
  match state.context with
  | Some context -> state.context <- context.prev
  | None -> ()

let context_grabs table parent child =
  match Grabbers.find_opt parent table with
  | None -> false
  | Some children -> Names.mem child children

let rec opening_parent table child = function
  | Some context when context_grabs table context.folded_name child ->
      opening_parent table child context.prev
  | context -> context

let null_name = Mode.text "null"

let finish_opening config state ~name ~column ~self_closing =
  let property_name = Option.value ~default:null_name name in
  let folded = Lowercase.to_lowercase property_name in
  let prev = opening_parent config.context_grabbers folded state.context in
  state.context <-
    (if self_closing || Names.mem folded config.auto_self_closers then prev
     else
       Some
         {
           prev;
           name = Option.value ~default:Text.empty name;
           folded_name = (if Option.is_some name then folded else Text.empty);
           indent = state.indented;
           start_of_line = column = state.indented;
           no_indent =
             Names.mem property_name config.do_not_indent
             || Option.fold ~none:false
                  ~some:(fun context -> context.no_indent)
                  prev;
         });
  state.grammar <- Base

let rec parse_attributes config state opening attr token style =
  match (attr, token) with
  | Need_equals, Equals ->
      state.grammar <- Attributes (opening, Need_value);
      style
  | Need_value, Quoted ->
      state.grammar <- Attributes (opening, In_value);
      style
  | In_value, Quoted -> style
  | Need_value, Word when config.allow_unquoted ->
      state.grammar <- Attributes (opening, Between);
      string_style
  | Need_equals, _ ->
      parse_attributes config state opening Between token
        (if config.allow_missing then style else error_style)
  | Need_value, _ ->
      parse_attributes config state opening Between token error_style
  | In_value, _ -> parse_attributes config state opening Between token style
  | Between, Word ->
      state.grammar <- Attributes (opening, Need_equals);
      attribute_style
  | Between, (End_tag | Self_close_tag) ->
      finish_opening config state ~name:(Some opening.name)
        ~column:opening.column ~self_closing:(token = Self_close_tag);
      style
  | Between, _ ->
      state.grammar <- Attributes (opening, Between);
      error_style

let parse_closing state token style =
  if token = End_tag then (
    pop_context state;
    state.grammar <- Base;
    style)
  else (
    state.grammar <- Closing;
    error_style)

let parse config stream state token style =
  match state.grammar with
  | Base ->
      (match token with
      | Open_tag | Invalid_open ->
          state.grammar <- Tag_name (Stream.column stream)
      | Close_tag | Invalid_close -> state.grammar <- Close_tag_name
      | _ -> ());
      style
  | Tag_name column -> (
      match token with
      | Word ->
          let name = Text.compact (Stream.current stream) in
          state.grammar <- Attributes ({ name; column }, Between);
          tag_style
      | End_tag when config.allow_missing_tag_name ->
          finish_opening config state ~name:None ~column ~self_closing:false;
          angle_style
      | _ -> error_style)
  | Attributes (opening, attr) ->
      parse_attributes config state opening attr token style
  | Close_tag_name -> (
      match token with
      | Word ->
          let name = Stream.current stream in
          (match state.context with
          | Some context
            when (not (Text.equal context.name name))
                 && Names.mem context.folded_name config.implicitly_closed ->
              pop_context state
          | _ -> ());
          if
            (not config.match_closing)
            || Option.fold ~none:false
                 ~some:(fun (context : context) -> Text.equal context.name name)
                 state.context
          then (
            state.grammar <- Closing;
            tag_style)
          else (
            state.grammar <- Closing_error;
            error_style)
      | End_tag when config.allow_missing_tag_name ->
          parse_closing state token angle_style
      | _ ->
          state.grammar <- Closing_error;
          error_style)
  | Closing -> parse_closing state token style
  | Closing_error -> parse_closing state token error_style

let token config stream state =
  (match state.slash_tail with
  | Some tail
    when Stream.string stream != tail.line
         || Stream.pos stream < tail.first
         || Stream.pos stream >= tail.limit ->
      state.slash_tail <- None
  | _ -> ());
  if Stream.sol stream && Option.is_none (name_of_grammar state.grammar) then
    state.indented <- Stream.indentation stream;
  if Stream.eat_space stream then None
  else
    let token = lex stream state in
    (match state.slash_tail with
    | Some tail when Stream.pos stream >= tail.limit -> state.slash_tail <- None
    | _ -> ());
    let style = lexical_style token in
    match token with
    | Plain | Comment_token -> style
    | _ -> parse config stream state token style

let rec closing_parent config child = function
  | Some (context : context) ->
      if Text.equal context.name child then context.prev
      else if Names.mem context.folded_name config.implicitly_closed then
        closing_parent config child context.prev
      else Some context
  | None -> None

let rec aligned_parent = function
  | Some { prev = Some _ as prev; start_of_line = false; _ } ->
      aligned_parent prev
  | context -> context

let indent_parent config after context =
  let rec skip_grabbers child = function
    | Some context ->
        let parent = context.folded_name in
        let grabs =
          match Grabbers.find_opt parent config.context_grabbers with
          | Some children -> Names.mem child children
          | None -> context_grabs inherited_grabbers parent child
        in
        if grabs then skip_grabbers child context.prev else Some context
    | None -> None
  in
  let length = Text.length after in
  if Option.is_none context || length = 0 || Text.get after 0 <> 0x3c then
    context
  else
    let closing = length > 1 && Text.get after 1 = 0x2f in
    let start = if closing then 2 else 1 in
    let stop = skip_while after length entity_name start in
    let name = Text.sub after start (stop - start) in
    if closing then closing_parent config name context
    else skip_grabbers (Lowercase.to_lowercase name) context

let indent_number config state after ~unit_width =
  let int n = Some (float_of_int n) in
  let context = state.context in
  match state.lexer with
  | In_attribute { column; _ } ->
      let tag_column =
        match state.grammar with
        | Tag_name column | Attributes ({ column; _ }, _) -> Some column
        | _ -> None
      in
      if tag_column = Some state.indented then int (column + 1)
      else int (state.indented + unit_width)
  | In_block _ | In_doctype _ -> None
  | In_text | In_tag -> (
      if
        Option.fold ~none:false ~some:(fun context -> context.no_indent) context
      then None
      else
        match name_of_grammar state.grammar with
        | Some opening ->
            if config.multiline_tag_indent_past_tag then
              int (opening.column + Text.length opening.name + 2)
            else
              Some
                (float_of_int opening.column
                +. (float_of_int unit_width *. config.multiline_tag_indent_factor))
        | None ->
            if
              config.align_cdata
              && Option.is_some (find_literal after ~start:0 cdata_open)
            then int 0
            else
              let parent =
                aligned_parent (indent_parent config after context)
              in
              int
                (Option.fold ~none:0
                   ~some:(fun context -> context.indent + unit_width)
                   parent))

let indent config state after ~unit_width =
  match indent_number config state after ~unit_width with
  | Some column when Float.is_finite column -> Some (int_of_float column)
  | _ -> None

let language_data =
  let closing_input = Mode.regexp {|</[\s\w:]+>$|} in
  Mode.data ~block:("<!--", "-->") ~indent_on_input:(Mode.test closing_input) []

let mk_xml ?(html_mode = false) ?auto_self_closers ?implicitly_closed
    ?context_grabbers ?do_not_indent ?(allow_unquoted = html_mode)
    ?(allow_missing = html_mode) ?(allow_missing_tag_name = false)
    ?(match_closing = true) ?(multiline_tag_indent_past_tag = true)
    ?(multiline_tag_indent_factor = 1.) ?(align_cdata = false) () =
  let set override html_default =
    match override with
    | Some names -> Names.of_list names
    | None -> if html_mode then html_default else Names.empty
  in
  let context_grabbers =
    match context_grabbers with
    | Some entries ->
        List.fold_left
          (fun table (parent, children) ->
            Grabbers.add parent (Names.of_list children) table)
          Grabbers.empty entries
    | None -> if html_mode then html_grabbers else Grabbers.empty
  in
  let config =
    {
      auto_self_closers = set auto_self_closers html_self_closers;
      implicitly_closed = set implicitly_closed html_implicitly_closed;
      context_grabbers;
      do_not_indent = set do_not_indent html_no_indent;
      allow_unquoted;
      allow_missing;
      allow_missing_tag_name;
      match_closing;
      multiline_tag_indent_past_tag;
      multiline_tag_indent_factor =
        (if multiline_tag_indent_factor = 0. || Float.is_nan multiline_tag_indent_factor then 1.
         else multiline_tag_indent_factor);
      align_cdata;
    }
  in
  {
    parser =
      Mode.Parser.create ~name:"xml" ~start_state ~copy_state
        ~indent:(indent config) ~indent_number:(indent_number config) ~language_data
        (token config);
    configuration = (if html_mode then Html else Xml);
  }

let xml = (mk_xml ()).parser
let html = (mk_xml ~html_mode:true ()).parser
