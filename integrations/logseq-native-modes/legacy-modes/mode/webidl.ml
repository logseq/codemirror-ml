(* Ported from @codemirror/legacy-modes 6.5.5, mode/webidl.js
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type word =
  | Builtin
  | Type
  | Start_definition
  | End_definition
  | Keyword
  | Atom

let builtin_names =
  [
    "Clamp";
    "Constructor";
    "EnforceRange";
    "Exposed";
    "ImplicitThis";
    "Global";
    "PrimaryGlobal";
    "LegacyArrayClass";
    "LegacyUnenumerableNamedProperties";
    "LenientThis";
    "NamedConstructor";
    "NewObject";
    "NoInterfaceObject";
    "OverrideBuiltins";
    "PutForwards";
    "Replaceable";
    "SameObject";
    "TreatNonObjectAsNull";
    "TreatNullAs";
    "EmptyString";
    "Unforgeable";
    "Unscopeable";
  ]

let type_names =
  [
    "unsigned";
    "short";
    "long";
    "unrestricted";
    "float";
    "double";
    "boolean";
    "byte";
    "octet";
    "Promise";
    "ArrayBuffer";
    "DataView";
    "Int8Array";
    "Int16Array";
    "Int32Array";
    "Uint8Array";
    "Uint16Array";
    "Uint32Array";
    "Uint8ClampedArray";
    "Float32Array";
    "Float64Array";
    "ByteString";
    "DOMString";
    "USVString";
    "sequence";
    "object";
    "RegExp";
    "Error";
    "DOMException";
    "FrozenArray";
    "any";
    "void";
  ]

let keyword_names =
  [
    "attribute";
    "callback";
    "const";
    "deleter";
    "dictionary";
    "enum";
    "getter";
    "implements";
    "inherit";
    "interface";
    "iterable";
    "legacycaller";
    "maplike";
    "partial";
    "required";
    "serializer";
    "setlike";
    "setter";
    "static";
    "stringifier";
    "typedef";
    "optional";
    "readonly";
    "or";
  ]

let atom_names = [ "true"; "false"; "Infinity"; "NaN"; "null" ]
let autocomplete = builtin_names @ type_names @ keyword_names @ atom_names

let words =
  let classes = Hashtbl.create (List.length autocomplete) in
  let add kind = List.iter (fun name -> Hashtbl.add classes name kind) in
  add Builtin builtin_names;
  add Type type_names;
  add Atom atom_names;
  List.iter
    (fun name ->
      let kind =
        match name with
        | "callback" | "dictionary" | "enum" | "interface" -> Start_definition
        | "typedef" -> End_definition
        | _ -> Keyword
      in
      Hashtbl.add classes name kind)
    keyword_names;
  classes

let longest_word =
  List.fold_left
    (fun longest word -> max longest (String.length word))
    0 autocomplete

type last_token = Other | Colon | Implements
type rejected_identifier = { line : Text.t; first : int; stop : int }

type state = {
  mutable in_comment : bool;
  mutable last_token : last_token;
  mutable start_def : bool;
  mutable end_def : bool;
  mutable rejected_identifier : rejected_identifier option;
}

let start_state _ =
  {
    in_comment = false;
    last_token = Other;
    start_def = false;
    end_def = false;
    rejected_identifier = None;
  }

let copy_state state = { state with rejected_identifier = None }

let ascii_at line pos =
  if pos >= Text.length line then '\000'
  else
    let unit = Text.get line pos in
    if unit <= 0x7f then Char.chr unit else '\000'

let is_letter = function 'A' .. 'Z' | 'a' .. 'z' -> true | _ -> false
let is_digit = function '0' .. '9' -> true | _ -> false
let is_octal = function '0' .. '7' -> true | _ -> false
let is_hex = function 'A' .. 'F' | 'a' .. 'f' -> true | ch -> is_digit ch
let is_word ch = ch = '_' || is_letter ch || is_digit ch
let is_identifier ch = ch = '-' || is_word ch

let is_dot_char = function
  | 0x000a | 0x000d | 0x2028 | 0x2029 -> false
  | _ -> true

let rec scan line predicate pos =
  if predicate (ascii_at line pos) then scan line predicate (pos + 1) else pos

let rec skip_space line pos =
  if
    pos < Text.length line && Stream.is_whitespace_code_unit (Text.get line pos)
  then skip_space line (pos + 1)
  else pos

let literal_at line pos literal =
  let length = String.length literal in
  let rec same offset =
    offset = length
    || (ascii_at line (pos + offset) = literal.[offset] && same (offset + 1))
  in
  length <= Text.length line - pos && same 0

let identifier_stop line pos =
  let first = if ascii_at line pos = '_' then pos + 1 else pos in
  if is_letter (ascii_at line first) then scan line is_identifier (first + 1)
  else pos

let definition_stop state line pos =
  match state.rejected_identifier with
  | Some rejected
    when rejected.line == line && rejected.first <= pos && pos < rejected.stop
    ->
      pos
  | _ ->
      let stop = identifier_stop line pos in
      if stop = pos then pos
      else if ascii_at line (skip_space line stop) = ';' then stop
      else (
        (* Hyphenated keyword prefixes can leave the rest of the same identifier
           for the next token. Cache the rejected suffix to keep this linear. *)
        state.rejected_identifier <- Some { line; first = pos; stop };
        pos)

let word_at line pos =
  if not (is_letter (ascii_at line pos)) then None
  else
    let rec stop index =
      if index - pos <= longest_word && is_word (ascii_at line index) then
        stop (index + 1)
      else index
    in
    let length = stop (pos + 1) - pos in
    if length > longest_word then None
    else
      let key =
        String.init length (fun offset -> ascii_at line (pos + offset))
      in
      Option.map (fun kind -> (kind, pos + length)) (Hashtbl.find_opt words key)

let type_as_identifier state line pos =
  match state.last_token with
  | Colon | Implements -> true
  | Other ->
      let next = skip_space line pos in
      (* The shortest run followed by a word boundary is "=" only when
         immediately followed by an ASCII word character. *)
      if ascii_at line next = '=' then is_word (ascii_at line (next + 1))
      else
        literal_at line next "implements"
        && not (is_word (ascii_at line (next + 10)))

let number_stop line pos =
  let first = if ascii_at line pos = '-' then pos + 1 else pos in
  match ascii_at line first with
  | '0' -> (
      match ascii_at line (first + 1) with
      | ('x' | 'X') when is_hex (ascii_at line (first + 2)) ->
          scan line is_hex (first + 3)
      | _ -> scan line is_octal (first + 1))
  | '1' .. '9' -> scan line is_digit (first + 1)
  | '.' when is_digit (ascii_at line (first + 1)) -> (
      (* The upstream integer expression always wins when a digit comes first. *)
      let fraction = scan line is_digit (first + 2) in
      match ascii_at line fraction with
      | 'E' | 'e' ->
          let exponent = fraction + 1 in
          let digits =
            match ascii_at line exponent with
            | '+' | '-' -> exponent + 1
            | _ -> exponent
          in
          let stop = scan line is_digit digits in
          if stop = digits then fraction else stop
      | _ -> fraction)
  | _ -> pos

let comment_stop line pos =
  let length = Text.length line in
  let rec finish pos =
    if pos >= length || not (is_dot_char (Text.get line pos)) then (pos, false)
    else if ascii_at line pos = '*' && ascii_at line (pos + 1) = '/' then
      (pos + 2, true)
    else finish (pos + 1)
  in
  finish pos

let read_token stream state line pos =
  let finish stop style =
    Stream.set_pos stream stop;
    Some style
  in
  if state.in_comment then
    let stop, closed = comment_stop line pos in
    if closed then (
      state.in_comment <- false;
      finish stop "comment")
    else finish (Text.length line) "comment"
  else if literal_at line pos "//" then finish (Text.length line) "comment"
  else if literal_at line pos "/*" then (
    let stop, closed = comment_stop line (pos + 2) in
    state.in_comment <- not closed;
    finish stop "comment")
  else
    let number = number_stop line pos in
    if number > pos then finish number "number"
    else if ascii_at line pos = '"' then
      let stop =
        let rec find index =
          if index = Text.length line || ascii_at line index = '"' then index
          else find (index + 1)
        in
        find (pos + 1)
      in
      if stop < Text.length line then finish (stop + 1) "string"
      else (
        Stream.set_pos stream (pos + 1);
        None)
    else
      let definition =
        if state.start_def then identifier_stop line pos
        else if state.end_def then definition_stop state line pos
        else pos
      in
      if definition > pos then (
        if not state.start_def then state.end_def <- false;
        finish definition "def")
      else
        match word_at line pos with
        | Some ((Start_definition | End_definition | Keyword), stop) ->
            finish stop "keyword"
        | Some (Type, stop) ->
            finish stop
              (if type_as_identifier state line stop then "builtin" else "type")
        | Some (Builtin, stop) -> finish stop "builtin"
        | Some (Atom, stop) -> finish stop "atom"
        | None -> (
            let stop = identifier_stop line pos in
            if stop > pos then finish stop "variable"
            else
              match ascii_at line pos with
              | ':' | '<' | '=' | '>' | '?' -> finish (pos + 1) "operator"
              | _ ->
                  Stream.set_pos stream (pos + 1);
                  None)

let token stream state =
  if Stream.eat_space stream || Stream.eol stream then None
  else
    let line = Stream.string stream in
    (match state.rejected_identifier with
    | Some rejected when rejected.line != line ->
        state.rejected_identifier <- None
    | _ -> ());
    match read_token stream state line (Stream.pos stream) with
    | None -> None
    | Some style as result ->
        let first = Stream.start stream in
        let length = Stream.pos stream - first in
        state.last_token <-
          (if length = 1 && ascii_at line first = ':' then Colon
           else if length = 10 && literal_at line first "implements" then
             Implements
           else Other);
        state.start_def <- false;
        (if style = "keyword" then
           match word_at line first with
           | Some (Start_definition, _) -> state.start_def <- true
           | Some (End_definition, _) -> state.end_def <- true
           | _ -> ());
        result

let web_idl =
  Mode.Parser.create ~name:"webidl"
    ~language_data:(Mode.data ~autocomplete [])
    ~start_state ~copy_state token
