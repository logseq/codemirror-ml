(* Ported from @codemirror/legacy-modes 6.5.5, mode/ttcn-cfg.js
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type tokenizer = Base | Single_quoted | Double_quoted
type context = Top | Statement
type state = { mutable tokenizer : tokenizer; mutable context : context }

type token =
  | String
  | Colon
  | Equals
  | Comment
  | Number
  | Operator
  | Keyword
  | Atom
  | Deleted
  | Variable

let word_bucket length first = (length lsl 8) lor first

(* Index the fixed ASCII vocabulary by length and first code unit. The
   fallback path can compare a source range without allocating a string. *)
let words =
  let buckets = Hashtbl.create 128 in
  let add kind source =
    let add_word word =
      let key = word_bucket (String.length word) (Char.code word.[0]) in
      let bucket = Option.value ~default:[] (Hashtbl.find_opt buckets key) in
      Hashtbl.replace buckets key ((word, kind) :: bucket)
    in
    List.iter add_word (String.split_on_char ' ' source)
  in
  add Keyword
    "Yes No LogFile FileMask ConsoleMask AppendFile TimeStampFormat \
     LogEventTypes SourceInfoFormat LogEntityName LogSourceInfo DiskFullAction \
     LogFileNumber LogFileSize MatchingHints Detailed Compact SubCategories \
     Stack Single None Seconds DateTime Time Stop Error Retry Delete TCPPort \
     KillTimer NumHCs UnixSocketsEnabled LocalAddress";
  add Atom
    "TTCN_EXECUTOR TTCN_ERROR TTCN_WARNING TTCN_PORTEVENT TTCN_TIMEROP \
     TTCN_VERDICTOP TTCN_DEFAULTOP TTCN_TESTCASE TTCN_ACTION TTCN_USER \
     TTCN_FUNCTION TTCN_STATISTICS TTCN_PARALLEL TTCN_MATCHING TTCN_DEBUG \
     EXECUTOR ERROR WARNING PORTEVENT TIMEROP VERDICTOP DEFAULTOP TESTCASE \
     ACTION USER FUNCTION STATISTICS PARALLEL MATCHING DEBUG LOG_ALL \
     LOG_NOTHING ACTION_UNQUALIFIED DEBUG_ENCDEC DEBUG_TESTPORT \
     DEBUG_UNQUALIFIED DEFAULTOP_ACTIVATE DEFAULTOP_DEACTIVATE DEFAULTOP_EXIT \
     DEFAULTOP_UNQUALIFIED ERROR_UNQUALIFIED EXECUTOR_COMPONENT \
     EXECUTOR_CONFIGDATA EXECUTOR_EXTCOMMAND EXECUTOR_LOGOPTIONS \
     EXECUTOR_RUNTIME EXECUTOR_UNQUALIFIED FUNCTION_RND FUNCTION_UNQUALIFIED \
     MATCHING_DONE MATCHING_MCSUCCESS MATCHING_MCUNSUCC MATCHING_MMSUCCESS \
     MATCHING_MMUNSUCC MATCHING_PCSUCCESS MATCHING_PCUNSUCC MATCHING_PMSUCCESS \
     MATCHING_PMUNSUCC MATCHING_PROBLEM MATCHING_TIMEOUT MATCHING_UNQUALIFIED \
     PARALLEL_PORTCONN PARALLEL_PORTMAP PARALLEL_PTC PARALLEL_UNQUALIFIED \
     PORTEVENT_DUALRECV PORTEVENT_DUALSEND PORTEVENT_MCRECV PORTEVENT_MCSEND \
     PORTEVENT_MMRECV PORTEVENT_MMSEND PORTEVENT_MQUEUE PORTEVENT_PCIN \
     PORTEVENT_PCOUT PORTEVENT_PMIN PORTEVENT_PMOUT PORTEVENT_PQUEUE \
     PORTEVENT_STATE PORTEVENT_UNQUALIFIED STATISTICS_UNQUALIFIED \
     STATISTICS_VERDICT TESTCASE_FINISH TESTCASE_START TESTCASE_UNQUALIFIED \
     TIMEROP_GUARD TIMEROP_READ TIMEROP_START TIMEROP_STOP TIMEROP_TIMEOUT \
     TIMEROP_UNQUALIFIED USER_UNQUALIFIED VERDICTOP_FINAL VERDICTOP_GETVERDICT \
     VERDICTOP_SETVERDICT VERDICTOP_UNQUALIFIED WARNING_UNQUALIFIED";
  add Deleted "BeginControlPart EndControlPart BeginTestCase EndTestCase";
  buckets

let digit code = code >= 0x30 && code <= 0x39
let uppercase code = code >= 0x41 && code <= 0x5a

let word_char code =
  uppercase code || (code >= 0x61 && code <= 0x7a) || digit code || code = 0x5f

let variable_char code = word_char code || code = 0x24
let number_char code = word_char code || code = 0x2e
let section_char code = word_char code || code = 0x5d
let operator_char code = code = 0x7c

let rec scan_while line length predicate index =
  if index >= 0 && index < length && predicate (Text.get line index) then
    scan_while line length predicate (index + 1)
  else index

let consume_while stream line length predicate =
  Stream.set_pos stream (scan_while line length predicate (Stream.pos stream))

let rec equal_word line start length word index =
  index = length
  || Text.get line (start + index) = Char.code word.[index]
     && equal_word line start length word (index + 1)

let rec lookup_word line start length = function
  | [] -> Variable
  | (word, kind) :: rest ->
      if String.length word = length && equal_word line start length word 1 then
        kind
      else lookup_word line start length rest

let slice_index length index =
  if index < 0 then max 0 (length + index) else min length index

let classify_word stream line line_length =
  let start = slice_index line_length (Stream.start stream) in
  let length = slice_index line_length (Stream.pos stream) - start in
  if length <= 0 then Variable
  else
    let first = Text.get line start in
    if not (uppercase first) then Variable
    else
      match Hashtbl.find_opt words (word_bucket length first) with
      | None -> Variable
      | Some bucket -> lookup_word line start length bucket

let rec closing_quote line length quote index escaped =
  if index >= length then index
  else
    let code = Text.get line index in
    if code = quote && not escaped then index
    else
      closing_quote line length quote (index + 1) ((not escaped) && code = 0x5c)

let string_suffix = function
  | 0x42 | 0x48 | 0x4f | 0x62 | 0x68 | 0x6f -> true
  | _ -> false

let token_string stream state line length quote =
  let stop =
    closing_quote line length quote (max 0 (Stream.pos stream)) false
  in
  if stop < length then (
    state.tokenizer <- Base;
    let after = stop + 1 in
    let stop =
      if after < length && string_suffix (Text.get line after) then after + 1
      else after
    in
    Stream.set_pos stream stop)
  else Stream.set_pos stream stop;
  String

let next_code stream line length =
  let pos = Stream.pos stream in
  if pos >= length then -1
  else (
    Stream.set_pos stream (pos + 1);
    if pos < 0 then -1 else Text.get line pos)

let token_base stream state line length =
  match next_code stream line length with
  | (0x22 | 0x27) as quote ->
      state.tokenizer <- (if quote = 0x22 then Double_quoted else Single_quoted);
      token_string stream state line length quote
  | 0x3a -> Colon
  | 0x3d -> Equals
  | 0x23 ->
      Stream.skip_to_end stream;
      Comment
  | code when digit code ->
      consume_while stream line length number_char;
      Number
  | 0x7c ->
      consume_while stream line length operator_char;
      Operator
  | 0x5b ->
      consume_while stream line length section_char;
      Number
  | _ ->
      consume_while stream line length variable_char;
      classify_word stream line length

let token stream state =
  if Stream.eat_space stream then None
  else
    let line = Stream.string stream in
    let length = Text.length line in
    let kind =
      match state.tokenizer with
      | Base -> token_base stream state line length
      | Single_quoted -> token_string stream state line length 0x27
      | Double_quoted -> token_string stream state line length 0x22
    in
    (* Only colon and equals set curPunc upstream, so only the top and
       statement contexts are reachable. The export has no indent callback. *)
    (match (kind, state.context) with
    | Comment, _ -> ()
    | Colon, Statement -> state.context <- Top
    | _, Top ->
        ignore (Stream.column stream);
        state.context <- Statement
    | _, Statement -> ());
    match kind with
    | String -> Some "string"
    | Colon | Equals -> Some "punctuation"
    | Comment -> Some "comment"
    | Number -> Some "number"
    | Operator -> Some "operator"
    | Keyword -> Some "keyword"
    | Atom -> Some "atom"
    | Deleted -> Some "deleted"
    | Variable -> Some "variable"

let indent_on_input line =
  let last = Text.length line - 1 in
  last >= 0
  &&
  let code = Text.get line last in
  (code = 0x7b || code = 0x7d)
  && scan_while line last Stream.is_whitespace_code_unit 0 = last

let ttcn_cfg =
  Mode.Parser.create ~name:"ttcn"
    ~start_state:(fun _ -> { tokenizer = Base; context = Top })
    ~copy_state:(fun { tokenizer; context } -> { tokenizer; context })
    ~language_data:(Mode.data ~line:"#" ~indent_on_input [])
    token
