(* Token ranges were recorded with @codemirror/legacy-modes 6.5.5 cobol and
   @codemirror/streamparser 6.0.0 StringStream. Ranges count UTF-16 code units. *)

open Codemirror_ml_legacy_modes
module Stream = Mode.Stream

let parser = Cobol.cobol
let def = Some "def"
let comment = Some "comment"
let header = Some "header"
let keyword = Some "keyword"
let atom = Some "atom"
let builtin = Some "builtin"
let period = Some "link"
let number = Some "number"
let string = Some "string"

let check_tokens ?(tab_size = 4) label state text expected =
  let stream = Stream.create ~tab_size ~indent_unit:2 text in
  let describe (from, to_, style) =
    Printf.sprintf "[%d,%d) %s" from to_
      (Option.value style ~default:"unstyled")
  in
  let rec loop = function
    | [] ->
        if not (Stream.eol stream) then
          failwith
            (Printf.sprintf "%s: unexpected token at %d" label
               (Stream.pos stream))
    | want :: rest ->
        let from = Stream.pos stream in
        if Stream.eol stream then failwith (label ^ ": missing " ^ describe want);
        Stream.set_start stream from;
        let style = parser.token stream state in
        let to_ = Stream.pos stream in
        let actual = (from, to_, style) in
        if to_ <= from || actual <> want then
          failwith
            (Printf.sprintf "%s: expected %s, got %s" label (describe want)
               (describe actual));
        loop rest
  in
  loop expected

let fresh ?tab_size label line expected =
  check_tokens ?tab_size label (parser.start_state 2) (Mode.text line) expected

let padded column line = String.make column ' ' ^ line

let fixed_columns () =
  fresh "sequence and indicator comment" "123456* comment 😀"
    [
      (0, 1, def);
      (1, 2, def);
      (2, 3, def);
      (3, 4, def);
      (4, 5, def);
      (5, 6, def);
      (6, 18, comment);
    ];
  fresh "sequence precedes quotes and comments" "A'1.-* MOVE"
    [
      (0, 1, def);
      (1, 2, def);
      (2, 3, def);
      (3, 4, def);
      (4, 5, def);
      (5, 6, def);
      (6, 7, None);
      (7, 11, keyword);
    ];
  fresh ~tab_size:8 "tab reaches area A" "\tMOVE X"
    [ (0, 1, None); (1, 5, keyword); (5, 6, None); (6, 7, None) ];
  fresh ~tab_size:3 "tabs reach the indicator" "\t\t* c"
    [ (0, 2, None); (2, 5, comment) ];
  fresh "BOM and NBSP are skipped as whitespace" "\u{FEFF}\u{00A0}     MOVE"
    [ (0, 7, None); (7, 11, keyword) ];
  fresh "word stops at the header" (padded 68 "MOVEEND")
    [ (0, 68, None); (68, 72, keyword); (72, 75, header) ];
  fresh "last header column consumes the whole suffix" (padded 79 "ABC😀")
    [ (0, 79, None); (79, 84, header) ];
  fresh "outside the header area" (padded 80 "MOVE . 123 *")
    [
      (0, 80, None);
      (80, 81, None);
      (81, 82, None);
      (82, 83, None);
      (83, 84, None);
      (84, 85, None);
      (85, 86, period);
      (86, 87, None);
      (87, 90, number);
      (90, 91, None);
      (91, 92, builtin);
    ];
  fresh "number crosses the header area"
    (padded 70 "1234567890123 MOVE")
    [
      (0, 70, None);
      (70, 83, number);
      (83, 84, None);
      (84, 85, None);
      (85, 86, None);
      (86, 87, None);
      (87, 88, None);
    ];
  fresh "asterisk outside the indicator area" "ABCD** *"
    [
      (0, 1, def);
      (1, 2, def);
      (2, 3, def);
      (3, 4, def);
      (4, 5, def);
      (5, 6, def);
      (6, 7, None);
      (7, 8, builtin);
    ]

let lexical_tokens () =
  fresh "case and dictionary precedence"
    "       display true ZERO low-values high-values zero-fill word"
    [
      (0, 7, None);
      (7, 14, keyword);
      (14, 15, None);
      (15, 19, atom);
      (19, 20, None);
      (20, 24, keyword);
      (24, 25, None);
      (25, 35, atom);
      (35, 36, None);
      (36, 47, keyword);
      (47, 48, None);
      (48, 57, keyword);
      (57, 58, None);
      (58, 62, None);
    ];
  fresh "symbol boundaries"
    "       add+move DISPLAY_1 end-if. END-ACCEPT. MOVE* **-"
    [
      (0, 7, None);
      (7, 15, None);
      (15, 16, None);
      (16, 25, None);
      (25, 26, None);
      (26, 32, keyword);
      (32, 33, period);
      (33, 34, None);
      (34, 44, keyword);
      (44, 45, period);
      (45, 46, None);
      (46, 51, None);
      (51, 52, None);
      (52, 55, None);
    ];
  fresh "builtin boundaries" "       * ** *** / + - < <= = > >= : , ( ) [ ] ; !"
    [
      (0, 7, None);
      (7, 8, builtin);
      (8, 9, None);
      (9, 11, builtin);
      (11, 12, None);
      (12, 15, None);
      (15, 16, None);
      (16, 17, builtin);
      (17, 18, None);
      (18, 19, builtin);
      (19, 20, None);
      (20, 21, builtin);
      (21, 22, None);
      (22, 23, builtin);
      (23, 24, None);
      (24, 25, builtin);
      (25, 26, builtin);
      (26, 27, None);
      (27, 28, builtin);
      (28, 29, None);
      (29, 30, builtin);
      (30, 31, None);
      (31, 32, builtin);
      (32, 33, builtin);
      (33, 34, None);
      (34, 35, None);
      (35, 36, None);
      (36, 37, None);
      (37, 38, None);
      (38, 39, None);
      (39, 40, None);
      (40, 41, None);
      (41, 42, None);
      (42, 43, None);
      (43, 44, None);
      (44, 45, None);
      (45, 46, None);
      (46, 47, None);
      (47, 48, None);
      (48, 49, None);
    ];
  fresh "numbers" "       0x 0Xaf10G 0xZ 001.2e-03 -12E+ +4. -0x10 .5 3e-x"
    [
      (0, 7, None);
      (7, 9, number);
      (9, 10, None);
      (10, 16, number);
      (16, 17, None);
      (17, 18, None);
      (18, 20, number);
      (20, 21, None);
      (21, 22, None);
      (22, 31, number);
      (31, 32, None);
      (32, 37, number);
      (37, 38, None);
      (38, 41, number);
      (41, 42, None);
      (42, 44, number);
      (44, 47, None);
      (47, 48, None);
      (48, 49, period);
      (49, 50, number);
      (50, 51, None);
      (51, 54, number);
      (54, 55, None);
    ];
  let line =
    match
      Stream.Text.of_code_units
        [|
          32;
          32;
          32;
          32;
          32;
          32;
          32;
          0xd83d;
          0xde00;
          0xd800;
          0x017f;
          0xfb06;
          0x0131;
          0x00df;
          32;
          77;
          79;
          86;
          69;
        |]
    with
    | Ok text -> text
    | Error _ -> failwith "invalid UTF-16 fixture"
  in
  check_tokens "UTF-16 code-unit boundaries" (parser.start_state 2) line
    [
      (0, 7, None);
      (7, 8, None);
      (8, 9, None);
      (9, 10, None);
      (10, 11, None);
      (11, 12, None);
      (12, 13, None);
      (13, 14, None);
      (14, 15, None);
      (15, 19, keyword);
    ];
  fresh "header can split a surrogate pair" (padded 71 "😀MOVE")
    [ (0, 71, None); (71, 72, None); (72, 77, header) ]

let strings_and_copy () =
  fresh "either quote can close the string" "       'a\" MOVE \"b' END"
    [
      (0, 7, None);
      (7, 8, string);
      (8, 10, string);
      (10, 11, None);
      (11, 15, keyword);
      (15, 16, None);
      (16, 17, string);
      (17, 19, string);
      (19, 20, None);
      (20, 23, keyword);
    ];
  fresh "adjacent quotes" "       \"x''y'\"z"
    [
      (0, 7, None);
      (7, 8, string);
      (8, 11, string);
      (11, 12, None);
      (12, 13, string);
      (13, 14, string);
      (14, 15, None);
    ];
  fresh "string crosses the header area"
    (padded 70 "'abcdef' MOVE")
    [
      (0, 70, None);
      (70, 71, string);
      (71, 78, string);
      (78, 79, None);
      (79, 83, header);
    ];
  let state = parser.start_state 4 in
  let check label line = check_tokens label state (Mode.text line) in
  check "string opener" "       \"open"
    [ (0, 7, None); (7, 8, string); (8, 12, string) ];
  let snapshot = parser.copy_state state in
  check "multiline leading whitespace" "   next"
    [ (0, 3, None); (3, 7, string) ];
  parser.blank_line state 4;
  check "indicator inside a continued string" "      * not a comment"
    [ (0, 6, None); (6, 21, string) ];
  check "close original string" "      'MOVE"
    [ (0, 6, None); (6, 7, string); (7, 11, keyword) ];
  check "original returns to normal mode" "      * now a comment"
    [ (0, 6, None); (6, 21, comment) ];
  check_tokens "snapshot stays in string mode" snapshot
    (Mode.text "      * still string")
    [ (0, 6, None); (6, 20, string) ]

let indent_and_metadata () =
  let state = parser.start_state 4 in
  let indent state = parser.indent state (Mode.text "   END.") ~unit_width:10 in
  if
    parser.name <> "cobol" || (not parser.merge_tokens)
    || parser.language_data <> None
  then failwith "unexpected COBOL metadata";
  let snapshot = parser.copy_state state in
  parser.blank_line state 4;
  if indent state <> Some 0 then failwith "initial indentation should be zero";
  check_tokens "whitespace sets fixed indentation" state (Mode.text "   ")
    [ (0, 3, None) ];
  if indent state <> Some 6 || indent snapshot <> Some 0 then
    failwith "fixed indentation or copied indentation differs from upstream"

let () =
  fixed_columns ();
  lexical_tokens ();
  strings_and_copy ();
  indent_and_metadata ()
