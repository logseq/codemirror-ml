(* Ported from @codemirror/legacy-modes/mode/ecl.js at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2022 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type delimiter = Brace | Bracket | Paren
type frame_kind = Closing of delimiter | Statement
type alignment = Pending | Same_line | Next_line

type context = Top of int | Frame of frame

and frame = {
  kind : frame_kind;
  indented : int;
  column : int;
  prev : context;
  mutable alignment : alignment;
}

type tokenizer = Base | In_string of int | In_comment

type state = {
  mutable tokenizer : tokenizer;
  mutable context : context;
  mutable indented : int;
  mutable start_of_line : bool;
}

type punctuation =
  | No_punctuation
  | Open of delimiter
  | Close of delimiter
  | End_statement
  | New_statement

let keyword_words =
  "abs acos allnodes ascii asin asstring atan atan2 ave case choose choosen \
   choosesets clustersize combine correlation cos cosh count covariance cron \
   dataset dedup define denormalize distribute distributed distribution ebcdic \
   enth error evaluate event eventextra eventname exists exp failcode \
   failmessage fetch fromunicode getisvalid global graph group hash hash32 \
   hash64 hashcrc hashmd5 having if index intformat isvalid iterate join \
   keyunicode length library limit ln local log loop map matched matchlength \
   matchposition matchtext matchunicode max merge mergejoin min nolocal \
   nonempty normalize parse pipe power preload process project pull random \
   range rank ranked realformat recordof regexfind regexreplace regroup \
   rejected rollup round roundup row rowdiff sample set sin sinh sizeof \
   soapcall sort sorted sqrt stepped stored sum table tan tanh thisnode topn \
   tounicode transfer trim truncate typeof ungroup unicodeorder variance which \
   workunit xmldecode xmlencode xmltext xmlunicode"

let variable_words =
  "apply assert build buildindex evaluate fail keydiff keypatch loadxml nothor \
   notify output parallel sequential soapcall wait"

let modifier_words =
  "__compressed__ all and any as atmost before beginc++ best between case \
   const counter csv descend encrypt end endc++ endmacro except exclusive \
   expire export extend false few first flat from full function group header \
   heading hole ifblock import in interface joined keep keyed last left limit \
   load local locale lookup macro many maxcount maxlength min skew module \
   named nocase noroot noscan nosort not of only opt or outer overwrite packed \
   partition penalty physicallength pipe quote record relationship repeat \
   return right scan self separator service shared skew skip sql store \
   terminator thor threshold token transform trim true type unicodeorder \
   unsorted validate virtual whole wild within xml xpath"

let type_words =
  "ascii big_endian boolean data decimal ebcdic integer pattern qstring real \
   record rule set of string token udecimal unicode unsigned varstring \
   varunicode"

let builtin_words =
  "checkpoint deprecated failcode failmessage failure global independent \
   onwarning persist priority recovery stored success wait when"

let is_block_keyword = function
  | "catch" | "class" | "do" | "else" | "finally" | "for" | "if" | "switch"
  | "try" | "while" ->
      true
  | _ -> false

let plain = (None, No_punctuation)
let typ = (Some "type", No_punctuation)
let string_token = (Some "string", No_punctuation)
let comment = (Some "comment", No_punctuation)
let meta = (Some "meta", No_punctuation)

let types =
  let words = Hashtbl.create 24 in
  List.iter
    (fun word -> Hashtbl.replace words word ())
    (String.split_on_char ' ' type_words);
  words

let words =
  let table = Hashtbl.create 256 in
  List.iter
    (fun (style, words) ->
      String.split_on_char ' ' words
      |> List.iter (fun word ->
          let punctuation =
            if is_block_keyword word then New_statement else No_punctuation
          in
          Hashtbl.replace table word (Some style, punctuation)))
    [
      ("atom", "true false null");
      ("builtin", builtin_words);
      ("type", type_words);
      ("modifier", modifier_words);
      ("variable", variable_words);
      ("keyword", keyword_words);
    ];
  table

let max_word_length =
  Hashtbl.fold (fun word _ length -> max length (String.length word)) words 0

let ascii unit = if unit < 0x80 then Char.chr unit else '\x00'
let is_digit unit = unit >= 0x30 && unit <= 0x39

let is_word unit =
  is_digit unit || unit = 0x5f
  || (unit >= 0x41 && unit <= 0x5a)
  || (unit >= 0x61 && unit <= 0x7a)

let is_identifier unit = is_word unit || unit = 0x24
let is_number_tail unit = is_word unit || unit = 0x2e
let is_size_suffix unit = is_digit unit || unit = 0x5f

let is_operator unit =
  match ascii unit with
  | '+' | '-' | '*' | '&' | '%' | '=' | '<' | '>' | '!' | '?' | '|' | '/' ->
      true
  | _ -> false

let lookup_key line start length =
  (* The dictionaries are ASCII. U+212A is the only non-ASCII code point
     whose lowercase mapping is a single ASCII letter. *)
  String.init length (fun offset ->
      match Text.get line (start + offset) with
      | 0x212a -> 'k'
      | unit -> Char.lowercase_ascii (ascii unit))

let recognize_word line start stop =
  let length = stop - start in
  let exact =
    if length > 0 && length <= max_word_length then
      Hashtbl.find_opt words (lookup_key line start length)
    else None
  in
  match exact with
  | Some result -> result
  | None ->
      let rec trim_size pos =
        if pos > start && is_size_suffix (Text.get line (pos - 1)) then
          trim_size (pos - 1)
        else pos - start
      in
      let prefix_length = trim_size stop in
      if
        prefix_length > 1 && prefix_length < length
        && prefix_length <= max_word_length
        && Hashtbl.mem types (lookup_key line start prefix_length)
      then typ
      else plain

let rec scan_while line length accepts pos =
  if pos < length && accepts (Text.get line pos) then
    scan_while line length accepts (pos + 1)
  else pos

let consume_while stream accepts =
  let line = Stream.string stream in
  let stop = scan_while line (Text.length line) accepts (Stream.pos stream) in
  Stream.set_pos stream stop

let eat_unit stream unit =
  let line = Stream.string stream and pos = Stream.pos stream in
  if pos < Text.length line && Text.get line pos = unit then (
    Stream.set_pos stream (pos + 1);
    true)
  else false

let token_string stream state quote =
  let line = Stream.string stream in
  let length = Text.length line in
  let rec scan pos escaped =
    if pos = length then (
      if not escaped then state.tokenizer <- Base;
      pos)
    else
      let unit = Text.get line pos in
      if unit = quote && not escaped then (
        state.tokenizer <- Base;
        pos + 1)
      else scan (pos + 1) ((not escaped) && unit = 0x5c)
  in
  Stream.set_pos stream (scan (Stream.pos stream) false);
  string_token

let token_comment stream state =
  let line = Stream.string stream in
  let length = Text.length line in
  let rec scan pos previous_star =
    if pos = length then pos
    else
      let unit = Text.get line pos in
      if unit = 0x2f && previous_star then (
        state.tokenizer <- Base;
        pos + 1)
      else scan (pos + 1) (unit = 0x2a)
  in
  Stream.set_pos stream (scan (Stream.pos stream) false);
  comment

let token_base stream state =
  let line = Stream.string stream and pos = Stream.pos stream in
  if Stream.eol stream then recognize_word line (Stream.start stream) pos
  else
    let unit = Text.get line pos in
    Stream.set_pos stream (pos + 1);
    match ascii unit with
    | '#' when state.start_of_line ->
        Stream.skip_to_end stream;
        meta
    | '"' | '\'' ->
        state.tokenizer <- In_string unit;
        token_string stream state unit
    | '{' -> (None, Open Brace)
    | '[' -> (None, Open Bracket)
    | '(' -> (None, Open Paren)
    | '}' -> (None, Close Brace)
    | ']' -> (None, Close Bracket)
    | ')' -> (None, Close Paren)
    | ';' | ':' -> (None, End_statement)
    | ',' | '.' -> plain
    | '0' .. '9' ->
        consume_while stream is_number_tail;
        (Some "number", No_punctuation)
    | '/' when eat_unit stream 0x2a ->
        state.tokenizer <- In_comment;
        token_comment stream state
    | '/' when eat_unit stream 0x2f ->
        Stream.skip_to_end stream;
        comment
    | _ when is_operator unit ->
        consume_while stream is_operator;
        (Some "operator", No_punctuation)
    | _ ->
        consume_while stream is_identifier;
        recognize_word line (Stream.start stream) (Stream.pos stream)

let start_state indent_unit =
  {
    tokenizer = Base;
    context = Top (-indent_unit);
    indented = 0;
    start_of_line = true;
  }

let copy_state state =
  (* StreamLanguage's default shallow copy shares existing frames, including
     the pending alignment of a frame copied partway through a line. *)
  { state with context = state.context }

let set_pending_alignment context alignment =
  match context with
  | Frame ({ alignment = Pending; _ } as frame) -> frame.alignment <- alignment
  | _ -> ()

let push_context stream state kind =
  state.context <-
    Frame
      {
        kind;
        indented = state.indented;
        column = Stream.column stream;
        prev = state.context;
        alignment = Pending;
      }

let pop_context state =
  match state.context with
  | Top _ -> ()
  | Frame frame ->
      (match frame.kind with
      | Closing _ -> state.indented <- frame.indented
      | Statement -> ());
      state.context <- frame.prev

let rec pop_statements state =
  match state.context with
  | Frame { kind = Statement; prev; _ } ->
      state.context <- prev;
      pop_statements state
  | _ -> ()

let update_context stream state punctuation =
  match (punctuation, state.context) with
  | End_statement, Frame { kind = Statement; _ } -> pop_context state
  | Open delimiter, _ -> push_context stream state (Closing delimiter)
  | Close Brace, _ ->
      pop_statements state;
      (match state.context with
      | Frame { kind = Closing Brace; _ } -> pop_context state
      | _ -> ());
      pop_statements state
  | Close delimiter, Frame { kind = Closing expected; _ }
    when delimiter = expected ->
      pop_context state
  | _, (Top _ | Frame { kind = Closing Brace; _ })
  | New_statement, Frame { kind = Statement; _ } ->
      push_context stream state Statement
  | _ -> ()

let token stream state =
  let context = state.context in
  if Stream.sol stream then (
    set_pending_alignment context Next_line;
    state.indented <- Stream.indentation stream;
    state.start_of_line <- true);
  if Stream.eat_space stream then None
  else
    let style, punctuation =
      match state.tokenizer with
      | Base -> token_base stream state
      | In_string quote -> token_string stream state quote
      | In_comment -> token_comment stream state
    in
    match style with
    | Some ("comment" | "meta") -> style
    | _ ->
        set_pending_alignment context Same_line;
        update_context stream state punctuation;
        state.start_of_line <- false;
        style

let closer = function Brace -> '}' | Bracket -> ']' | Paren -> ')'

let indent state text_after ~unit_width =
  match state.tokenizer with
  | In_string _ | In_comment -> Some 0
  | Base ->
      let first =
        if Text.length text_after = 0 then '\x00'
        else ascii (Text.get text_after 0)
      in
      let context =
        match state.context with
        | Frame { kind = Statement; prev; _ } when first = '}' -> prev
        | context -> context
      in
      let column =
        match context with
        | Top indented -> indented + unit_width
        | Frame { kind = Statement; indented; _ } ->
            indented + if first = '{' then 0 else unit_width
        | Frame { kind = Closing delimiter; alignment; indented; column; _ }
          -> (
            let closing = first = closer delimiter in
            match alignment with
            | Same_line -> column + if closing then 0 else 1
            | Pending | Next_line ->
                indented + if closing then 0 else unit_width)
      in
      Some column

let indent_on_input line =
  let last = Text.length line - 1 in
  last >= 0
  && (match ascii (Text.get line last) with '{' | '}' -> true | _ -> false)
  && scan_while line last Stream.is_whitespace_code_unit 0 = last

let ecl =
  let language_data = Mode.data ~indent_on_input [] in
  Mode.Parser.create ~name:"ecl" ~indent ~language_data ~start_state ~copy_state
    token
