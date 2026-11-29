(* Ported from @codemirror/legacy-modes mode/swift.js at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type quote = Single | Double | Triple
type frame = Block_comment of int | Quoted of quote | Interpolation of int ref
type context = { align : int option; indented : int }

type state = {
  mutable defining : bool;
  mutable contexts : context list;
  mutable indented : int;
  mutable frames : frame list;
}

type style =
  | Comment
  | Builtin
  | Attribute
  | Number
  | Property
  | Operator
  | Punctuation
  | String
  | Type
  | Atom
  | Keyword
  | Def
  | Variable

type word = Styled of style | Defining_keyword

let words =
  let groups =
    [
      ( Styled Type,
        "Array Bool Character Dictionary Double Float Int Int8 Int16 Int32 \
         Int64 Never Optional Set String UInt8 UInt16 UInt32 UInt64 Void" );
      (Styled Atom, "true false nil self super _");
      ( Defining_keyword,
        "var let actor class enum extension import protocol struct func \
         typealias associatedtype for" );
      ( Styled Keyword,
        "open public internal fileprivate private deinit init new override \
         subscript convenience dynamic final indirect lazy required static \
         unowned unowned(safe) unowned(unsafe) weak as is break case continue \
         default else fallthrough guard if in repeat switch where while defer \
         return inout mutating nonmutating isolated nonisolated catch do \
         rethrows throw throws async await try didSet get set willSet \
         assignment associativity infix left none operator postfix precedence \
         precedencegroup prefix right Any AnyObject Type dynamicType Self \
         Protocol __COLUMN__ __FILE__ __FUNCTION__ __LINE__" );
    ]
  in
  let entries =
    List.concat_map
      (fun (kind, names) ->
        List.map
          (fun name -> (Mode.text name, kind))
          (String.split_on_char ' ' names))
      groups
  in
  let max_length =
    List.fold_left (fun n (name, _) -> max n (Text.length name)) 0 entries
  in
  let by_length = Array.make (max_length + 1) [] in
  List.iter
    (fun ((name, _) as entry) ->
      let length = Text.length name in
      by_length.(length) <- entry :: by_length.(length))
    entries;
  by_length

let word_kind name =
  let length = Text.length name in
  if length >= Array.length words then None
  else
    List.find_map
      (fun (word, kind) -> if Text.equal word name then Some kind else None)
      words.(length)

(* Each lexical pattern uses ASCII classes. Non-ASCII units and past-end
   positions cannot match any of them. Scans that consume arbitrary text
   use the actual line bounds, including when a code unit is U+0000. *)
let ascii_at line index =
  if index < 0 || index >= Text.length line then '\000'
  else
    let unit = Text.get line index in
    if unit <= 0x7f then Char.chr unit else '\000'

let rec scan line predicate index =
  if predicate (ascii_at line index) then scan line predicate (index + 1)
  else index

let alpha = function 'A' .. 'Z' | 'a' .. 'z' -> true | _ -> false
let decimal = function '0' .. '9' -> true | _ -> false
let identifier_start = function '_' -> true | ch -> alpha ch

let identifier_part = function
  | '$' -> true
  | ch -> identifier_start ch || decimal ch

let identifier_end line start =
  match ascii_at line start with
  | '$' ->
      let stop = scan line decimal (start + 1) in
      if stop = start + 1 then start else stop
  | ch ->
      let quoted = ch = '\x60' in
      let first = if quoted then start + 1 else start in
      if not (identifier_start (ascii_at line first)) then start
      else
        let stop = scan line identifier_part (first + 1) in
        if not quoted then stop
        else if ascii_at line stop = '\x60' then stop + 1
        else start

let binary = function '0' | '1' -> true | _ -> false
let octal = function '0' .. '7' -> true | _ -> false
let hexadecimal = function 'A' .. 'F' | 'a' .. 'f' -> true | ch -> decimal ch

let rec scan_digits line allowed index =
  let ch = ascii_at line index in
  if ch = '_' || allowed ch then scan_digits line allowed (index + 1) else index

let digits line allowed start =
  if allowed (ascii_at line start) then scan_digits line allowed (start + 1)
  else start

let skip_minus line start =
  if ascii_at line start = '-' then start + 1 else start

let fraction line allowed start =
  if ascii_at line start <> '.' then start
  else
    let stop = digits line allowed (start + 1) in
    if stop > start + 1 then stop else start

let exponent line lower upper start =
  let ch = ascii_at line start in
  if ch <> lower && ch <> upper then start
  else
    let first = skip_minus line (start + 1) in
    let stop = digits line decimal first in
    if stop > first then stop else start

let number_end line start =
  let first = skip_minus line start in
  let prefixed =
    if ascii_at line first <> '0' then first
    else
      let body = first + 2 in
      match ascii_at line (first + 1) with
      | 'b' ->
          let stop = digits line binary body in
          if stop > body then stop else first
      | 'o' ->
          let stop = digits line octal body in
          if stop > body then stop else first
      | 'x' ->
          let integer = digits line hexadecimal body in
          if integer = body then first
          else
            let fractional = fraction line hexadecimal integer in
            let stop = exponent line 'p' 'P' fractional in
            if stop > fractional then stop else integer
      | _ -> first
  in
  if prefixed > first then prefixed
  else
    let integer = digits line decimal first in
    if integer = first then start
    else exponent line 'e' 'E' (fraction line decimal integer)

let quote_width = function Single | Double -> 1 | Triple -> 3

let triple_double_at line index =
  ascii_at line index = '"'
  && ascii_at line (index + 1) = '"'
  && ascii_at line (index + 2) = '"'

let closing_quote line index = function
  | Single -> ascii_at line index = '\''
  | Double -> ascii_at line index = '"'
  | Triple -> triple_double_at line index

let pop_frame state =
  match state.frames with [] -> () | _ :: rest -> state.frames <- rest

let token_string quote stream state =
  let line = Stream.string stream in
  let length = Text.length line in
  let rec scan_string index escaped =
    if index < 0 || index >= length then (
      if quote <> Triple then pop_frame state;
      Stream.set_pos stream index)
    else if escaped then
      if ascii_at line index = '(' then (
        state.frames <- Interpolation (ref 0) :: state.frames;
        Stream.set_pos stream (index + 1))
      else scan_string (index + 1) false
    else if closing_quote line index quote then (
      pop_frame state;
      Stream.set_pos stream (index + quote_width quote))
    else scan_string (index + 1) (ascii_at line index = '\\')
  in
  scan_string (Stream.pos stream) false;
  Some String

let token_comment depth stream state =
  let line = Stream.string stream in
  let length = Text.length line in
  let rec scan_comment index depth =
    if index >= length then (index, depth)
    else if index < 0 then (index + 1, depth)
    else
      match ascii_at line index with
      | '/' when ascii_at line (index + 1) = '*' ->
          scan_comment (index + 2) (depth + 1)
      | '*' when ascii_at line (index + 1) = '/' -> (index + 2, depth - 1)
      | _ -> scan_comment (index + 1) depth
  in
  let stop, remaining = scan_comment (Stream.pos stream) depth in
  if remaining = 0 then pop_frame state
  else if remaining <> depth then (
    pop_frame state;
    state.frames <- Block_comment remaining :: state.frames);
  Stream.set_pos stream stop;
  Some Comment

let operators = "+-/*%=|&<>~^?!"
let punctuation = ":;,.(){}[]"

let token_lexical stream state previous_definition =
  let line = Stream.string stream in
  let pos = Stream.pos stream in
  let length = Text.length line in
  let ch = ascii_at line pos in
  if ch = '/' && ascii_at line (pos + 1) = '/' then (
    Stream.skip_to_end stream;
    Some Comment)
  else if ch = '/' && ascii_at line (pos + 1) = '*' then (
    Stream.set_pos stream (pos + 2);
    state.frames <- Block_comment 1 :: state.frames;
    token_comment 1 stream state)
  else
    (* StringStream.match(RegExp) uses slice(pos), whereas peek/next use
       charAt(pos). Both positions coincide during normal stream parsing. *)
    let from = if pos < 0 then max 0 (length + pos) else pos in
    let prefix = ascii_at line from in
    let stop =
      match prefix with
      | '#' ->
          let stop = scan line alpha (from + 1) in
          if stop > from + 1 then stop else from
      | '@' | '.' ->
          let stop = identifier_end line (from + 1) in
          if stop > from + 1 then stop else from
      | '-' | '0' .. '9' -> number_end line from
      | _ -> from
    in
    let advance_to stop = Stream.set_pos stream (pos + (stop - from)) in
    if stop > from then (
      advance_to stop;
      match prefix with
      | '#' -> Some Builtin
      | '@' -> Some Attribute
      | '.' -> Some Property
      | _ -> Some Number)
    else if String.contains operators ch then (
      Stream.set_pos stream (pos + 1);
      Some Operator)
    else if String.contains punctuation ch then (
      let after = pos + 1 in
      let dots = ascii_at line after = '.' && ascii_at line (after + 1) = '.' in
      Stream.set_pos stream (if dots then after + 2 else after);
      Some Punctuation)
    else if prefix = '"' || prefix = '\'' then (
      let quote =
        if prefix = '\'' then Single
        else if triple_double_at line from then Triple
        else Double
      in
      advance_to (from + quote_width quote);
      state.frames <- Quoted quote :: state.frames;
      token_string quote stream state)
    else
      let stop = identifier_end line from in
      if stop > from then (
        advance_to stop;
        match word_kind (Stream.current stream) with
        | Some Defining_keyword ->
            state.defining <- true;
            Some Keyword
        | Some (Styled style) -> Some style
        | None -> Some (if previous_definition then Def else Variable))
      else (
        if pos < length then Stream.set_pos stream (pos + 1);
        None)

let token_base stream state previous_definition =
  if Stream.sol stream then state.indented <- Stream.indentation stream;
  if Stream.eat_space stream then None
  else token_lexical stream state previous_definition

let rec token_frame stream state previous_definition =
  match state.frames with
  | [] -> token_base stream state previous_definition
  | Quoted quote :: _ -> token_string quote stream state
  | Block_comment depth :: _ -> token_comment depth stream state
  | Interpolation depth :: _ -> (
      let inner = token_base stream state previous_definition in
      if inner <> Some Punctuation then inner
      else
        let current = Stream.current stream in
        if Text.length current <> 1 then inner
        else
          match ascii_at current 0 with
          | '(' ->
              incr depth;
              inner
          | ')' when !depth = 0 ->
              Stream.back_up stream 1;
              pop_frame state;
              token_frame stream state false
          | ')' ->
              decr depth;
              inner
          | _ -> inner)

let is_closer = function ')' | ']' | '}' -> true | _ -> false

let rec skip_space line index =
  if
    index < Text.length line
    && Stream.is_whitespace_code_unit (Text.get line index)
  then skip_space line (index + 1)
  else index

let push_context stream state =
  let line = Stream.string stream in
  let next = skip_space line (Stream.pos stream) in
  let ch = ascii_at line next in
  let comment =
    ch = '/'
    && match ascii_at line (next + 1) with '/' | '*' -> true | _ -> false
  in
  let align =
    if next = Text.length line || comment || is_closer ch then None
    else Some (Stream.column stream + 1)
  in
  state.contexts <- { align; indented = state.indented } :: state.contexts

let update_context stream state =
  let current = Stream.current stream in
  let rec first_bracket index =
    if index < Text.length current then
      match ascii_at current index with
      | '(' | '[' | '{' -> push_context stream state
      | ')' | ']' | '}' -> (
          match state.contexts with
          | [] -> ()
          | context :: rest ->
              state.indented <- context.indented;
              state.contexts <- rest)
      | _ -> first_bracket (index + 1)
  in
  first_bracket 0

let token stream state =
  let previous_definition = state.defining in
  state.defining <- false;
  match token_frame stream state previous_definition with
  | None ->
      state.defining <- previous_definition;
      None
  | Some Comment ->
      state.defining <- previous_definition;
      Some "comment"
  | Some Punctuation ->
      update_context stream state;
      Some "punctuation"
  | Some Builtin -> Some "builtin"
  | Some Attribute -> Some "attribute"
  | Some Number -> Some "number"
  | Some Property -> Some "property"
  | Some Operator -> Some "operator"
  | Some String -> Some "string"
  | Some Type -> Some "type"
  | Some Atom -> Some "atom"
  | Some Keyword -> Some "keyword"
  | Some Def -> Some "def"
  | Some Variable -> Some "variable"

let start_state _ =
  { defining = false; contexts = []; indented = 0; frames = [] }

let copy_state { defining; contexts; indented; frames } =
  (* Upstream slices the tokenizer array, preserving the interpolation
     callbacks and their captured depths. The lists themselves are immutable. *)
  { defining; contexts; indented; frames }

let indent state text_after ~unit_width =
  let closing = is_closer (ascii_at text_after 0) in
  Some
    (match state.contexts with
    | [] -> 0
    | { align = Some align; _ } :: _ -> align - if closing then 1 else 0
    | { align = None; indented } :: _ ->
        indented + if closing then 0 else unit_width)

let indent_on_input text =
  let closing = skip_space text 0 in
  closing + 1 = Text.length text && is_closer (ascii_at text closing)

let swift =
  let language_data =
    Mode.data ~line:"//" ~block:("/*", "*/") ~indent_on_input
      ~close_brackets:[ "("; "["; "{"; "'"; "\""; "\x60" ]
      []
  in
  Mode.Parser.create ~name:"swift" ~start_state ~copy_state ~indent
    ~language_data token
