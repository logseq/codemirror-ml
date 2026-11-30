(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type quoted = { delimiter : int; in_attribute : bool }

type tokenizer =
  | Base
  | Attributes
  | Quoted of quoted
  | Xquery_comment
  | Xml_comment
  | Cdata
  | Processing_instruction

type frame =
  | Tag
  | Attribute
  | String_literal of quoted
  | Comment
  | Code_block
  | Group
  | Xml_constructor

type eqname_lookahead = { line : Text.t; from : int; stop : int; found : bool }

type state = {
  mutable tokenizer : tokenizer;
  mutable stack : frame list;
  mutable eqname_lookahead : eqname_lookahead option;
}

let start_state _ = { tokenizer = Base; stack = []; eqname_lookahead = None }

let copy_state state =
  { tokenizer = state.tokenizer; stack = state.stack; eqname_lookahead = None }

let push state frame = state.stack <- frame :: state.stack

let pop state =
  (match state.stack with _ :: rest -> state.stack <- rest | [] -> ());
  state.tokenizer <-
    (match state.stack with
    | Attribute :: _ -> Attributes
    | String_literal quoted :: _ -> Quoted quoted
    | _ -> Base)

type keyword = Keyword | Constructor | Axis | Atom | Punctuation | Unknown

let single_keywords, word_keywords =
  let single = Array.make 128 Unknown in
  let table = Array.make 128 [] in
  let add word kind =
    let first = Char.code word.[0] in
    if String.length word = 1 then single.(first) <- kind
    else table.(first) <- (word, kind) :: table.(first)
  in
  let add_words kind words =
    String.split_on_char ' ' words |> List.iter (fun word -> add word kind)
  in
  add_words Keyword
    "after all allowing ancestor ancestor-or-self any array as ascending at \
     base-uri before boundary-space by case cast castable catch child \
     collation comment construction contains content context copy \
     copy-namespaces count decimal-format declare default delete descendant \
     descendant-or-self descending diacritics different distance document \
     document-node else empty empty-sequence encoding end entire every exactly \
     except external first following following-sibling for from ftand ftnot \
     ft-option ftor function fuzzy greatest group if import in inherit \
     insensitive insert instance intersect into invoke is item language last \
     lax least let levels lowercase map modify module most namespace next no \
     node nodes no-inherit no-preserve not occurs of only option order ordered \
     ordering paragraph paragraphs parent phrase preceding preceding-sibling \
     preserve previous processing-instruction relationship rename replace \
     return revalidation same satisfies schema schema-attribute schema-element \
     score self sensitive sentence sentences sequence skip sliding some stable \
     start stemming stop strict strip switch text then thesaurus times to \
     transform treat try tumbling type typeswitch union unordered update \
     updating uppercase using validate value variable version weight when \
     where wildcards window with without word words xquery";
  add_words Constructor "element attribute";
  add_words Keyword
    "eq ne lt le gt ge := = > >= < <= . | ? and or div idiv mod * / + -";
  add_words Atom
    "xs:anyAtomicType xs:anySimpleType xs:anyType xs:anyURI xs:base64Binary \
     xs:boolean xs:byte xs:date xs:dateTime xs:dateTimeStamp \
     xs:dayTimeDuration xs:decimal xs:double xs:duration xs:ENTITIES xs:ENTITY \
     xs:float xs:gDay xs:gMonth xs:gMonthDay xs:gYear xs:gYearMonth \
     xs:hexBinary xs:ID xs:IDREF xs:IDREFS xs:int xs:integer xs:item xs:java \
     xs:language xs:long xs:Name xs:NCName xs:negativeInteger xs:NMTOKEN \
     xs:NMTOKENS xs:nonNegativeInteger xs:nonPositiveInteger \
     xs:normalizedString xs:NOTATION xs:numeric xs:positiveInteger \
     xs:precisionDecimal xs:QName xs:short xs:string xs:time xs:token \
     xs:unsignedByte xs:unsignedInt xs:unsignedLong xs:unsignedShort \
     xs:untyped xs:untypedAtomic xs:yearMonthDuration";
  add_words Axis
    "self:: attribute:: child:: descendant:: descendant-or-self:: parent:: \
     ancestor:: ancestor-or-self:: following:: preceding:: following-sibling:: \
     preceding-sibling::";
  add "," Punctuation;
  (single, table)

let single_keyword unit =
  if unit >= 0 && unit < Array.length single_keywords then
    single_keywords.(unit)
  else Unknown

let keyword text start stop =
  let length = stop - start in
  if length <= 0 then Unknown
  else
    let first = Text.get text start in
    if length = 1 then single_keyword first
    else if first >= Array.length word_keywords then Unknown
    else
      let rec matches word offset =
        offset = length
        || Text.get text (start + offset) = Char.code word.[offset]
           && matches word (offset + 1)
      in
      let rec find = function
        | (word, kind) :: _ when String.length word = length && matches word 1
          ->
            kind
        | _ :: rest -> find rest
        | [] -> Unknown
      in
      find word_keywords.(first)

(* Work directly on the cursor's immutable UTF-16 line. Per-code-unit slices
   and suffix regex inputs would allocate in the inner loops. *)
let code_unit text index =
  if index < Text.length text then Text.get text index else -1

let peek stream = code_unit (Stream.string stream) (Stream.pos stream)

let next stream =
  let char = peek stream in
  if char <> -1 then Stream.set_pos stream (Stream.pos stream + 1);
  char

let eat stream char =
  if peek stream <> Char.code char then false
  else (
    Stream.set_pos stream (Stream.pos stream + 1);
    true)

let rec scan_while text limit accept pos =
  if pos < limit && accept (Text.get text pos) then
    scan_while text limit accept (pos + 1)
  else pos

let eat_while stream accept =
  let text = Stream.string stream in
  Stream.set_pos stream
    (scan_while text (Text.length text) accept (Stream.pos stream))

let is_digit ch = ch >= 0x30 && ch <= 0x39

let is_word ch =
  (ch >= 0x41 && ch <= 0x5a)
  || (ch >= 0x61 && ch <= 0x7a)
  || is_digit ch || ch = 0x5f || ch = 0x24 || ch = 0x2d

let is_attribute_char = function
  | 0x24 -> false
  | 0x3a | 0x2e -> true
  | ch -> is_word ch

let is_tag_char = function
  | 0x3d | 0x3c | 0x3e | 0x22 | 0x27 | 0x2f | 0x3f -> false
  | ch -> not (Stream.is_whitespace_code_unit ch)

let assignment = Mode.text ":="
let xml_comment_open = Mode.text "!--"
let cdata_open = Mode.text "![CDATA"
let xml_comment_tail = Mode.text "->"
let cdata_tail = Mode.text "]"
let processing_instruction_tail = Mode.text ">"

let skip_through stream char =
  let delimiter = Char.code char in
  eat_while stream (fun ch -> ch <> delimiter);
  ignore (eat stream char)

let single_eqname_ahead text state pos =
  let from = pos + 1 in
  (* The apostrophe EQName can look past a closing apostrophe to a later one. Reuse
     that lookahead for intervening quotes so each code unit is searched at
     most once, even if the first query scans to the end of the line. *)
  match state.eqname_lookahead with
  | Some cached
    when cached.line == text && cached.from <= from && from <= cached.stop ->
      cached.found
  | _ ->
      let limit = Text.length text in
      let rec scan pos =
        if pos >= limit then (limit, false)
        else
          match Text.get text pos with
          | 0x22 -> (pos, false)
          | 0x27 when code_unit text (pos + 1) = 0x3a -> (pos, true)
          | _ -> scan (pos + 1)
      in
      let stop, found = scan from in
      state.eqname_lookahead <- Some { line = text; from; stop; found };
      found

let eqname_ahead stream state delimiter =
  let text = Stream.string stream and pos = Stream.pos stream in
  if pos <> Stream.start stream + 1 || pos >= Text.length text then false
  else if delimiter = 0x22 then
    let stop = scan_while text (Text.length text) (fun ch -> ch <> 0x22) pos in
    stop > pos && code_unit text stop = 0x22 && code_unit text (stop + 1) = 0x3a
  else Text.get text pos <> 0x22 && single_eqname_ahead text state pos

let function_ahead stream =
  let text = Stream.string stream in
  let pos =
    scan_while text (Text.length text)
      (function 0x20 | 0x09 -> true | _ -> false)
      (Stream.pos stream)
  in
  code_unit text pos = 0x28

let token_word stream state first =
  if single_keyword first = Unknown then eat_while stream is_word;
  let colon = eat stream ':' in
  if (not (eat stream ':')) && colon then eat_while stream is_word;
  match state.stack with
  | Xml_constructor :: _ ->
      pop state;
      Some "variable"
  | _ -> (
      match
        keyword (Stream.string stream) (Stream.start stream) (Stream.pos stream)
      with
      | Constructor ->
          push state Xml_constructor;
          Some "keyword"
      | Axis ->
          push state Xml_constructor;
          Some "qualifier"
      | Keyword -> Some "keyword"
      | Atom -> Some "atom"
      | Punctuation -> None
      | Unknown -> if function_ahead stream then Some "def" else Some "variable"
      )

let token_number stream =
  eat_while stream is_digit;
  if eat stream '.' then eat_while stream is_digit;
  let exponent = Stream.pos stream in
  if eat stream 'E' then (
    ignore (eat stream '+' || eat stream '-');
    if is_digit (peek stream) then eat_while stream is_digit
    else Stream.set_pos stream exponent);
  Some "atom"

let token_comment stream state =
  (* The reference tracks nested comments only within this callback. *)
  let rec scan previous depth =
    match next stream with
    | -1 -> ()
    | 0x29 when previous = 0x3a && depth = 0 -> pop state
    | 0x29 when previous = 0x3a -> scan 0x29 (depth - 1)
    | 0x3a when previous = 0x28 -> scan 0x3a (depth + 1)
    | ch -> scan ch depth
  in
  scan (-1) 0;
  Some "comment"

let token_delimited stream state first tail style =
  let rec scan () =
    match next stream with
    | -1 -> None
    | ch when ch = first && Stream.match_string stream tail ->
        state.tokenizer <- Base;
        style
    | _ -> scan ()
  in
  scan ()

let token_xml_comment stream state =
  token_delimited stream state 0x2d xml_comment_tail (Some "comment")

let token_processing_instruction stream state =
  token_delimited stream state 0x3f processing_instruction_tail
    (Some "processingInstruction")

let token_string stream state quoted =
  let rec scan () =
    match next stream with
    | -1 -> ()
    | ch when ch = quoted.delimiter ->
        pop state;
        if quoted.in_attribute then state.tokenizer <- Attributes
    | _ -> (
        match state.stack with
        | Attribute :: _ when peek stream = 0x7b ->
            push state Code_block;
            state.tokenizer <- Base
        | _ -> scan ())
  in
  scan ();
  Some "string"

let start_string stream state delimiter ~in_attribute =
  let quoted = { delimiter; in_attribute } in
  push state (String_literal quoted);
  state.tokenizer <- Quoted quoted;
  token_string stream state quoted

let token_variable stream =
  if eat stream '"' then (
    (* The reference never exits the loop for an unterminated quoted name. *)
    skip_through stream '"';
    ignore (eat stream ':'))
  else (
    eat_while stream is_word;
    if not (Stream.match_string ~consume:false stream assignment) then
      ignore (eat stream ':'));
  eat_while stream is_word;
  Some "variable"

let token_tag stream state =
  if Stream.match_string stream xml_comment_open then (
    state.tokenizer <- Xml_comment;
    token_xml_comment stream state)
  else if Stream.match_string ~consume:false stream cdata_open then (
    state.tokenizer <- Cdata;
    Some "tag")
  else if peek stream = 0x3f then (
    state.tokenizer <- Processing_instruction;
    token_processing_instruction stream state)
  else
    let closing = eat stream '/' in
    ignore (Stream.eat_space stream);
    (* The reference stores the name but closes by stack position. *)
    eat_while stream is_tag_char;
    ignore (Stream.eat_space stream);
    if closing && eat stream '>' then (
      pop state;
      state.tokenizer <- Base)
    else (
      if not (eat stream '/') then push state Tag;
      state.tokenizer <- (if eat stream '>' then Base else Attributes));
    Some "tag"

let pop_attribute state =
  match state.stack with Attribute :: _ -> pop state | _ -> ()

let token_attribute stream state =
  match next stream with
  | 0x2f when eat stream '>' ->
      pop_attribute state;
      (match state.stack with Tag :: _ -> pop state | _ -> ());
      Some "tag"
  | 0x3e ->
      pop_attribute state;
      Some "tag"
  | 0x3d -> None
  | (0x22 | 0x27) as delimiter ->
      start_string stream state delimiter ~in_attribute:true
  | _ ->
      (match state.stack with
      | Attribute :: _ -> ()
      | _ -> push state Attribute);
      eat_while stream is_attribute_char;
      ignore (Stream.eat_space stream);
      if peek stream = 0x3e || peek stream = 0x2f then (
        pop state;
        state.tokenizer <- Base);
      Some "attribute"

let token_base stream state =
  match next stream with
  | 0x3c -> token_tag stream state (* < *)
  | 0x7b ->
      (* { *)
      push state Code_block;
      None
  | 0x7d ->
      (* } *)
      pop state;
      None
  | ch when match state.stack with Tag :: _ -> true | _ -> false -> (
      match ch with
      | 0x3e -> Some "tag"
      | 0x2f when eat stream '>' ->
          pop state;
          Some "tag"
      | _ -> Some "variable")
  | ch when is_digit ch -> token_number stream
  | 0x28 when eat stream ':' ->
      push state Comment;
      state.tokenizer <- Xquery_comment;
      token_comment stream state
  | (0x22 | 0x27) as delimiter ->
      if eqname_ahead stream state delimiter then (
        skip_through stream (Char.chr delimiter);
        token_word stream state delimiter)
      else start_string stream state delimiter ~in_attribute:false
  | 0x24 -> token_variable stream
  | 0x3a when eat stream '=' -> Some "keyword"
  | 0x28 | 0x5b ->
      push state Group;
      None
  | 0x29 | 0x5d ->
      pop state;
      None
  | first -> token_word stream state first

let token stream state =
  let style =
    if Stream.eat_space stream then None
    else
      match state.tokenizer with
      | Base -> token_base stream state
      | Attributes -> token_attribute stream state
      | Quoted quoted -> token_string stream state quoted
      | Xquery_comment -> token_comment stream state
      | Xml_comment -> token_xml_comment stream state
      | Cdata -> token_delimited stream state 0x5d cdata_tail (Some "comment")
      | Processing_instruction -> token_processing_instruction stream state
  in
  if Stream.eol stream then state.eqname_lookahead <- None;
  style

let x_query =
  Mode.Parser.create ~name:"xquery"
    ~language_data:(Mode.data ~block:("(:", ":)") [])
    ~start_state ~copy_state token
