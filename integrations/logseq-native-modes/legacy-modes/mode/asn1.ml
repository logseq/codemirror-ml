(* Ported from @codemirror/legacy-modes mode/asn1.js at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type quote = Single | Double

(* The upstream context stack is only read by its own bookkeeping. It
   contributes to neither token styles nor any exposed indentation callback. *)
type state = { mutable quote : quote option }

let keyword = Some "keyword"
let variable_name = Some "variableName"
let atom = Some "atom"
let comment = Some "comment"
let type_name = Some "typeName"
let modifier_style = Some "modifier"
let punctuation = Some "punctuation"
let number = Some "number"
let operator = Some "operator"
let string_style = Some "string"
let words value = List.map Mode.text (String.split_on_char ' ' value)

let default_keywords =
  words
    "DEFINITIONS OBJECTS IF DERIVED INFORMATION ACTION REPLY ANY NAMED \
     CHARACTERIZED BEHAVIOUR REGISTERED WITH AS IDENTIFIED CONSTRAINED BY \
     PRESENT BEGIN IMPORTS FROM UNITS SYNTAX MIN-ACCESS MAX-ACCESS MINACCESS \
     MAXACCESS REVISION STATUS DESCRIPTION SEQUENCE SET COMPONENTS OF CHOICE \
     DistinguishedName ENUMERATED SIZE MODULE END INDEX AUGMENTS EXTENSIBILITY \
     IMPLIED EXPORTS"

let default_cmip_verbs = words "ACTIONS ADD GET NOTIFICATIONS REPLACE REMOVE"

let default_compare_types =
  words
    "OPTIONAL DEFAULT MANAGED MODULE-TYPE MODULE_IDENTITY MODULE-COMPLIANCE \
     OBJECT-TYPE OBJECT-IDENTITY OBJECT-COMPLIANCE MODE CONFIRMED CONDITIONAL \
     SUBORDINATE SUPERIOR CLASS TRUE FALSE NULL TEXTUAL-CONVENTION"

let default_status = words "current deprecated mandatory obsolete"

let default_tags =
  words "APPLICATION AUTOMATIC EXPLICIT IMPLICIT PRIVATE TAGS UNIVERSAL"

let default_storage =
  words
    "BOOLEAN INTEGER OBJECT IDENTIFIER BIT OCTET STRING UTCTime InterfaceIndex \
     IANAifType CMIP-Attribute REAL PACKAGE PACKAGES IpAddress PhysAddress \
     NetworkAddress BITS BMPString TimeStamp TimeTicks TruthValue RowStatus \
     DisplayString GeneralString GraphicString IA5String NumericString \
     PrintableString SnmpAdminString TeletexString UTF8String VideotexString \
     VisibleString StringStore ISO646String T61String UniversalString \
     Unsigned32 Integer32 Gauge Gauge32 Counter Counter32 Counter64"

let default_modifier =
  words
    "ATTRIBUTE ATTRIBUTES MANDATORY-GROUP MANDATORY-GROUPS GROUP GROUPS \
     ELEMENTS EQUALITY ORDERING SUBSTRINGS DEFINED"

let default_access_types =
  words "not-accessible accessible-for-notify read-only read-create read-write"

(* Hash while scanning and check candidates against the UTF-16 source range.
   The mask keeps arithmetic within the portable OCaml int range. *)
let add_to_hash hash unit = ((hash * 31) + unit) land 0xffffff

let rec hash_span text index stop hash =
  if index = stop then hash
  else hash_span text (index + 1) stop (add_to_hash hash (Text.get text index))

let compile_words groups =
  let table = Hashtbl.create 128 in
  List.iter
    (fun (style, group) ->
      List.iter
        (fun word ->
          let hash = hash_span word 0 (Text.length word) 0 in
          let previous =
            Option.value ~default:[] (Hashtbl.find_opt table hash)
          in
          Hashtbl.replace table hash ((word, style) :: previous))
        group)
    (List.rev groups);
  table

let build_words ~keywords ~cmip_verbs ~compare_types ~status ~tags ~storage
    ~modifier ~access_types =
  compile_words
    [
      (keyword, Option.value keywords ~default:default_keywords);
      (variable_name, Option.value cmip_verbs ~default:default_cmip_verbs);
      (atom, Option.value compare_types ~default:default_compare_types);
      (comment, Option.value status ~default:default_status);
      (type_name, Option.value tags ~default:default_tags);
      (modifier_style, Option.value storage ~default:default_storage);
      (modifier_style, Option.value modifier ~default:default_modifier);
      (modifier_style, Option.value access_types ~default:default_access_types);
    ]

let default_words =
  build_words ~keywords:None ~cmip_verbs:None ~compare_types:None ~status:None
    ~tags:None ~storage:None ~modifier:None ~access_types:None

let rec matches_word line start word length index =
  index = length
  || Text.get line (start + index) = Text.get word index
     && matches_word line start word length (index + 1)

let rec find_word line start length = function
  | [] -> variable_name
  | (word, style) :: rest ->
      if Text.length word = length && matches_word line start word length 0 then
        style
      else find_word line start length rest

let word_style table line start stop hash =
  match Hashtbl.find_opt table hash with
  | None -> variable_name
  | Some candidates -> find_word line start (stop - start) candidates

let is_digit unit = unit >= 0x30 && unit <= 0x39

let is_word unit =
  is_digit unit
  || (unit >= 0x41 && unit <= 0x5a)
  || (unit >= 0x61 && unit <= 0x7a)
  || unit = 0x5f

let is_operator = function 0x7c | 0x5e -> true | _ -> false
let is_number_part unit = unit = 0x2e || is_word unit

let rec scan_while predicate line length index =
  if index < length && predicate (Text.get line index) then
    scan_while predicate line length (index + 1)
  else index

let classify_current table stream line length from stop hash =
  let start = Stream.start stream in
  if start = from then word_style table line from stop hash
  else
    (* StringStream.current uses slice bounds relative to the whole line. *)
    let start = if start < 0 then max 0 (length + start) else start in
    let start = min start stop in
    word_style table line start stop (hash_span line start stop 0)

let rec scan_word table stream line length from index hash =
  let unit = if index < length then Text.get line index else -1 in
  if unit = 0x2d || is_word unit then
    scan_word table stream line length from (index + 1) (add_to_hash hash unit)
  else (
    Stream.set_pos stream index;
    classify_current table stream line length from index hash)

let is_literal_suffix = function
  | 0x42 | 0x48 | 0x4f | 0x62 | 0x68 | 0x6f -> true
  | _ -> false

let rec scan_string stream state line length delimiter index escaped =
  if index = length then Stream.set_pos stream index
  else
    let unit = Text.get line index in
    let next = index + 1 in
    if unit = delimiter && not escaped then (
      state.quote <- None;
      let stop =
        if next < length && is_literal_suffix (Text.get line next) then next + 1
        else next
      in
      Stream.set_pos stream stop)
    else
      scan_string stream state line length delimiter next
        ((not escaped) && unit = 0x5c)

let token table stream state =
  let line = Stream.string stream in
  let length = Text.length line in
  let from = Stream.pos stream in
  let after_space =
    scan_while Stream.is_whitespace_code_unit line length from
  in
  if after_space > from then (
    Stream.set_pos stream after_space;
    None)
  else
    match state.quote with
    | Some quote ->
        let delimiter = match quote with Single -> 0x27 | Double -> 0x22 in
        if from < length then
          scan_string stream state line length delimiter from false;
        string_style
    | None when from >= length ->
        classify_current table stream line length length length 0
    | None -> (
        let unit = Text.get line from in
        let next = from + 1 in
        match unit with
        | 0x22 | 0x27 ->
            state.quote <- (if unit = 0x22 then Some Double else Some Single);
            scan_string stream state line length unit next false;
            string_style
        | 0x5b | 0x5d | 0x28 | 0x29 | 0x7b | 0x7d | 0x3a | 0x3d | 0x2c | 0x3b ->
            Stream.set_pos stream next;
            punctuation
        | 0x2d when next < length && Text.get line next = 0x2d ->
            Stream.skip_to_end stream;
            comment
        | unit when is_digit unit ->
            Stream.set_pos stream (scan_while is_number_part line length next);
            number
        | unit when is_operator unit ->
            Stream.set_pos stream (scan_while is_operator line length next);
            operator
        | unit ->
            scan_word table stream line length from next (add_to_hash 0 unit))

let indent_on_input line =
  let length = Text.length line in
  let after_space = scan_while Stream.is_whitespace_code_unit line length 0 in
  after_space + 1 = length
  && match Text.get line after_space with 0x7b | 0x7d -> true | _ -> false

let language_data = Mode.data ~line:"--" ~indent_on_input []

let asn1 ?keywords ?cmip_verbs ?compare_types ?status ?tags ?storage ?modifier
    ?access_types ?multi_line_strings:_ () =
  let table =
    match
      ( keywords,
        cmip_verbs,
        compare_types,
        status,
        tags,
        storage,
        modifier,
        access_types )
    with
    | None, None, None, None, None, None, None, None -> default_words
    | _ ->
        build_words ~keywords ~cmip_verbs ~compare_types ~status ~tags ~storage
          ~modifier ~access_types
  in
  Mode.Parser.create ~name:"asn1" ~language_data
    ~start_state:(fun _ -> { quote = None })
    ~copy_state:(fun state -> { quote = state.quote })
    (token table)
