(* Ported from @codemirror/legacy-modes mode/cobol.js at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type lexer_mode = Normal | In_string

(* The upstream indent stack is initialized to null and never changes. *)
type state = { mutable indentation : int; mutable mode : lexer_mode }

let keyword = Some "keyword"
let builtin = Some "builtin"
let atom = Some "atom"
let number = Some "number"
let string = Some "string"
let def = Some "def"
let header = Some "header"
let comment = Some "comment"
let period = Some "link"

let keyword_words =
  "ACCEPT ACCESS ACQUIRE ADD ADDRESS ADVANCING AFTER ALIAS ALL ALPHABET \
   ALPHABETIC ALPHABETIC-LOWER ALPHABETIC-UPPER ALPHANUMERIC \
   ALPHANUMERIC-EDITED ALSO ALTER ALTERNATE AND ANY ARE AREA AREAS ARITHMETIC \
   ASCENDING ASSIGN AT ATTRIBUTE AUTHOR AUTO AUTO-SKIP AUTOMATIC B-AND B-EXOR \
   B-LESS B-NOT B-OR BACKGROUND-COLOR BACKGROUND-COLOUR BEEP BEFORE BELL \
   BINARY BIT BITS BLANK BLINK BLOCK BOOLEAN BOTTOM BY CALL CANCEL CD CF CH \
   CHARACTER CHARACTERS CLASS CLOCK-UNITS CLOSE COBOL CODE CODE-SET COL \
   COLLATING COLUMN COMMA COMMIT COMMITMENT COMMON COMMUNICATION COMP COMP-0 \
   COMP-1 COMP-2 COMP-3 COMP-4 COMP-5 COMP-6 COMP-7 COMP-8 COMP-9 \
   COMPUTATIONAL COMPUTATIONAL-0 COMPUTATIONAL-1 COMPUTATIONAL-2 \
   COMPUTATIONAL-3 COMPUTATIONAL-4 COMPUTATIONAL-5 COMPUTATIONAL-6 \
   COMPUTATIONAL-7 COMPUTATIONAL-8 COMPUTATIONAL-9 COMPUTE CONFIGURATION \
   CONNECT CONSOLE CONTAINED CONTAINS CONTENT CONTINUE CONTROL CONTROL-AREA \
   CONTROLS CONVERTING COPY CORR CORRESPONDING COUNT CRT CRT-UNDER CURRENCY \
   CURRENT CURSOR DATA DATE DATE-COMPILED DATE-WRITTEN DAY DAY-OF-WEEK DB \
   DB-ACCESS-CONTROL-KEY DB-DATA-NAME DB-EXCEPTION DB-FORMAT-NAME \
   DB-RECORD-NAME DB-SET-NAME DB-STATUS DBCS DBCS-EDITED DE DEBUG-CONTENTS \
   DEBUG-ITEM DEBUG-LINE DEBUG-NAME DEBUG-SUB-1 DEBUG-SUB-2 DEBUG-SUB-3 \
   DEBUGGING DECIMAL-POINT DECLARATIVES DEFAULT DELETE DELIMITED DELIMITER \
   DEPENDING DESCENDING DESCRIBED DESTINATION DETAIL DISABLE DISCONNECT \
   DISPLAY DISPLAY-1 DISPLAY-2 DISPLAY-3 DISPLAY-4 DISPLAY-5 DISPLAY-6 \
   DISPLAY-7 DISPLAY-8 DISPLAY-9 DIVIDE DIVISION DOWN DROP DUPLICATE \
   DUPLICATES DYNAMIC EBCDIC EGI EJECT ELSE EMI EMPTY EMPTY-CHECK ENABLE END \
   END. END-ACCEPT END-ACCEPT. END-ADD END-CALL END-COMPUTE END-DELETE \
   END-DISPLAY END-DIVIDE END-EVALUATE END-IF END-INVOKE END-MULTIPLY \
   END-OF-PAGE END-PERFORM END-READ END-RECEIVE END-RETURN END-REWRITE \
   END-SEARCH END-START END-STRING END-SUBTRACT END-UNSTRING END-WRITE END-XML \
   ENTER ENTRY ENVIRONMENT EOP EQUAL EQUALS ERASE ERROR ESI EVALUATE EVERY \
   EXCEEDS EXCEPTION EXCLUSIVE EXIT EXTEND EXTERNAL EXTERNALLY-DESCRIBED-KEY \
   FD FETCH FILE FILE-CONTROL FILE-STREAM FILES FILLER FINAL FIND FINISH FIRST \
   FOOTING FOR FOREGROUND-COLOR FOREGROUND-COLOUR FORMAT FREE FROM FULL \
   FUNCTION GENERATE GET GIVING GLOBAL GO GOBACK GREATER GROUP HEADING \
   HIGH-VALUE HIGH-VALUES HIGHLIGHT I-O I-O-CONTROL ID IDENTIFICATION IF IN \
   INDEX INDEX-1 INDEX-2 INDEX-3 INDEX-4 INDEX-5 INDEX-6 INDEX-7 INDEX-8 \
   INDEX-9 INDEXED INDIC INDICATE INDICATOR INDICATORS INITIAL INITIALIZE \
   INITIATE INPUT INPUT-OUTPUT INSPECT INSTALLATION INTO INVALID INVOKE IS \
   JUST JUSTIFIED KANJI KEEP KEY LABEL LAST LD LEADING LEFT LEFT-JUSTIFY \
   LENGTH LENGTH-CHECK LESS LIBRARY LIKE LIMIT LIMITS LINAGE LINAGE-COUNTER \
   LINE LINE-COUNTER LINES LINKAGE LOCAL-STORAGE LOCALE LOCALLY LOCK MEMBER \
   MEMORY MERGE MESSAGE METACLASS MODE MODIFIED MODIFY MODULES MOVE MULTIPLE \
   MULTIPLY NATIONAL NATIVE NEGATIVE NEXT NO NO-ECHO NONE NOT NULL \
   NULL-KEY-MAP NULL-MAP NULLS NUMBER NUMERIC NUMERIC-EDITED OBJECT \
   OBJECT-COMPUTER OCCURS OF OFF OMITTED ON ONLY OPEN OPTIONAL OR ORDER \
   ORGANIZATION OTHER OUTPUT OVERFLOW OWNER PACKED-DECIMAL PADDING PAGE \
   PAGE-COUNTER PARSE PERFORM PF PH PIC PICTURE PLUS POINTER POSITION POSITIVE \
   PREFIX PRESENT PRINTING PRIOR PROCEDURE PROCEDURE-POINTER PROCEDURES \
   PROCEED PROCESS PROCESSING PROGRAM PROGRAM-ID PROMPT PROTECTED PURGE QUEUE \
   QUOTE QUOTES RANDOM RD READ READY REALM RECEIVE RECONNECT RECORD \
   RECORD-NAME RECORDS RECURSIVE REDEFINES REEL REFERENCE REFERENCE-MONITOR \
   REFERENCES RELATION RELATIVE RELEASE REMAINDER REMOVAL RENAMES REPEATED \
   REPLACE REPLACING REPORT REPORTING REPORTS REPOSITORY REQUIRED RERUN \
   RESERVE RESET RETAINING RETRIEVAL RETURN RETURN-CODE RETURNING \
   REVERSE-VIDEO REVERSED REWIND REWRITE RF RH RIGHT RIGHT-JUSTIFY ROLLBACK \
   ROLLING ROUNDED RUN SAME SCREEN SD SEARCH SECTION SECURE SECURITY SEGMENT \
   SEGMENT-LIMIT SELECT SEND SENTENCE SEPARATE SEQUENCE SEQUENTIAL SET SHARED \
   SIGN SIZE SKIP1 SKIP2 SKIP3 SORT SORT-MERGE SORT-RETURN SOURCE \
   SOURCE-COMPUTER SPACE-FILL SPECIAL-NAMES STANDARD STANDARD-1 STANDARD-2 \
   START STARTING STATUS STOP STORE STRING SUB-QUEUE-1 SUB-QUEUE-2 SUB-QUEUE-3 \
   SUB-SCHEMA SUBFILE SUBSTITUTE SUBTRACT SUM SUPPRESS SYMBOLIC SYNC \
   SYNCHRONIZED SYSIN SYSOUT TABLE TALLYING TAPE TENANT TERMINAL TERMINATE \
   TEST TEXT THAN THEN THROUGH THRU TIME TIMES TITLE TO TOP TRAILING \
   TRAILING-SIGN TRANSACTION TYPE TYPEDEF UNDERLINE UNEQUAL UNIT UNSTRING \
   UNTIL UP UPDATE UPON USAGE USAGE-MODE USE USING VALID VALIDATE VALUE VALUES \
   VARYING VLR WAIT WHEN WHEN-COMPILED WITH WITHIN WORDS WORKING-STORAGE WRITE \
   XML XML-CODE XML-EVENT XML-NTEXT XML-TEXT ZERO ZERO-FILL "

let atom_words =
  "TRUE FALSE ZEROES ZEROS ZERO SPACES SPACE LOW-VALUE LOW-VALUES "

let builtin_words = "- * ** / + < <= = > >= "

let dictionary, single_unit_styles =
  let entries = Hashtbl.create 512 in
  let add words style =
    String.split_on_char ' ' words
    |> List.iter (fun word -> Hashtbl.replace entries word style)
  in
  add atom_words atom;
  add builtin_words builtin;
  add keyword_words keyword;
  let entries = Hashtbl.to_seq entries |> Array.of_seq in
  Array.sort (fun (a, _) (b, _) -> String.compare a b) entries;
  let single_unit_styles = Array.make 128 None in
  Array.iter
    (fun (word, style) ->
      if String.length word = 1 then
        single_unit_styles.(Char.code word.[0]) <- style)
    entries;
  (entries, single_unit_styles)

let is_digit unit = unit >= 0x30 && unit <= 0x39
let is_lowercase unit = unit >= 0x61 && unit <= 0x7a
let uppercase unit = if is_lowercase unit then unit - 0x20 else unit
let is_uppercase unit = unit >= 0x41 && unit <= 0x5a
let is_sign = function 0x2b | 0x2d -> true | _ -> false
let is_quote = function 0x22 | 0x27 -> true | _ -> false
let is_hex_prefix = function 0x58 | 0x78 -> true | _ -> false

let is_hex unit =
  is_digit unit
  || (unit >= 0x41 && unit <= 0x46)
  || (unit >= 0x61 && unit <= 0x66)

(* Upstream [\w*+\-] is ASCII. A leading non-ASCII code unit is a lone
   token, and no such code unit uppercases to a word in these dictionaries. *)
let is_symbol unit =
  is_digit unit || is_lowercase unit || is_uppercase unit || unit = 0x5f
  || unit = 0x2a || is_sign unit

let rec compare_word line pos stop word index length =
  if pos = stop then index - length
  else if index = length then 1
  else
    let unit = uppercase (Text.get line pos) in
    let difference = unit - Char.code word.[index] in
    if difference = 0 then
      compare_word line (pos + 1) stop word (index + 1) length
    else difference

let rec lookup line pos stop low high =
  if low >= high then None
  else
    let mid = low + ((high - low) / 2) in
    let word, style = dictionary.(mid) in
    let order = compare_word line pos stop word 0 (String.length word) in
    if order = 0 then style
    else if order < 0 then lookup line pos stop low mid
    else lookup line pos stop (mid + 1) high

let word_style line first pos stop =
  if stop = pos + 1 then
    if first >= 0 && first < 128 then single_unit_styles.(uppercase first)
    else None
  else lookup line pos stop 0 (Array.length dictionary)

let code_unit line length pos =
  if pos < 0 || pos >= length then -1 else Text.get line pos

let rec scan_while line stop predicate pos =
  if pos < stop && predicate (Text.get line pos) then
    scan_while line stop predicate (pos + 1)
  else pos

let scan_number line length first next =
  if first = 0x30 && is_hex_prefix (code_unit line length next) then
    scan_while line length is_hex (next + 1)
  else if
    is_digit first || (is_sign first && is_digit (code_unit line length next))
  then
    let stop = scan_while line length is_digit next in
    let stop =
      if code_unit line length stop = 0x2e then
        scan_while line length is_digit (stop + 1)
      else stop
    in
    match code_unit line length stop with
    | 0x45 | 0x65 ->
        let next = stop + 1 in
        let next =
          if is_sign (code_unit line length next) then next + 1 else next
        in
        scan_while line length is_digit next
    | _ -> stop
  else -1

let rec closing_quote line length pos =
  if pos >= length then -1
  else
    let next = pos + 1 in
    if
      is_quote (Text.get line pos)
      && not (is_quote (code_unit line length next))
    then next
    else closing_quote line length next

let token_in_string stream state line length pos =
  let stop = closing_quote line length pos in
  if stop < 0 then Stream.skip_to_end stream
  else (
    state.mode <- Normal;
    Stream.set_pos stream stop);
  string

let consume stream stop style =
  Stream.set_pos stream stop;
  style

let token_normal stream state line length pos =
  let first = code_unit line length pos in
  let next = if pos < length then pos + 1 else pos in
  let column = Stream.column stream in
  if column >= 0 && column <= 5 then consume stream next def
  else if column >= 72 && column <= 79 then (
    Stream.skip_to_end stream;
    header)
  else if first = 0x2a && column = 6 then (
    Stream.skip_to_end stream;
    comment)
  else if is_quote first then (
    state.mode <- In_string;
    consume stream next string)
  else if first = 0x2e then consume stream next period
  else
    let stop = scan_number line length first next in
    if stop >= 0 then consume stream stop number
    else
      let stop =
        if column < 71 && is_symbol first then
          scan_while line (min length (next + 71 - column)) is_symbol next
        else next
      in
      consume stream stop (word_style line first pos stop)

let token stream state =
  if Stream.sol stream then state.indentation <- 6;
  if Stream.eat_space stream then None
  else
    let line = Stream.string stream in
    let length = Text.length line in
    let pos = Stream.pos stream in
    match state.mode with
    | Normal -> token_normal stream state line length pos
    | In_string -> token_in_string stream state line length pos

let cobol =
  Mode.Parser.create ~name:"cobol"
    ~start_state:(fun _ -> { indentation = 0; mode = Normal })
    ~copy_state:(fun { indentation; mode } -> { indentation; mode })
    ~indent:(fun state _ ~unit_width:_ -> Some state.indentation)
    token
