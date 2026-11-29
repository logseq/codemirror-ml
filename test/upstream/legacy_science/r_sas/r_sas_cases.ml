(* Derived from the @codemirror/legacy-modes 6.5.5 and
   @codemirror/streamparser 6.0.0 callbacks used by CodeMirror.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Codemirror_ml_legacy_modes
module State = Codemirror_ml_state.Editor_state
module Stream = Mode.Stream
module Text = Mode.Text

let stream text = Stream.create ~tab_size:4 ~indent_unit:2 text

(* Record every advancing token, including whitespace and adjacent equal styles.
   The numbers are UTF-16 end offsets. *)
let tokenize (mode : _ Mode.t) state line =
  let stream = stream line in
  let rec advance start attempts =
    let style = mode.token stream state in
    if Stream.pos stream > start then style
    else if attempts = 1 then failwith (mode.name ^ ": no token progress")
    else advance start (attempts - 1)
  in
  let rec loop tokens =
    if Stream.eol stream then String.concat " " (List.rev tokens)
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = advance start 10 in
      let tag = Option.value ~default:"-" style in
      loop (Printf.sprintf "%d:%s" (Stream.pos stream) tag :: tokens)
  in
  if Stream.eol stream then mode.blank_line state 2;
  loop []

let assert_tokens label mode state line expected =
  let actual = tokenize mode state line in
  if actual <> expected then
    failwith
      (Printf.sprintf "%s\nexpected %s\nactual   %s" label expected actual)

let stripped text =
  let length = Text.length text in
  let rec skip pos =
    if pos < length && Stream.is_whitespace_code_unit (Text.get text pos) then
      skip (pos + 1)
    else Text.sub text pos (length - pos)
  in
  skip 0

let editor_data (mode : _ Mode.t) =
  let data = Option.get mode.language_data in
  ( data,
    State.create
      ~extensions:
        (Codemirror_ml_state.Facet.of_ State.language_data (fun _ _ _ ->
             [ data ]))
      () )

let r_cases =
  [
    ( "lexical rules",
      [
        ( "NULL NA Inf NaN NA_integer_ NA_real_ NA_complex_ NA_character_ TRUE \
           FALSE",
          0,
          "4:atom 5:- 7:atom 8:- 11:atom 12:- 15:atom 16:- 27:atom 28:- \
           36:atom 37:- 48:atom 49:- 62:atom 63:- 67:atom 68:- 73:atom" );
        ( "list quote bquote eval return call parse deparse if else repeat \
           while function for in next break",
          0,
          "4:builtin 5:- 10:builtin 11:- 17:builtin 18:- 22:builtin 23:- \
           29:builtin 30:- 34:builtin 35:- 40:builtin 41:- 48:builtin 49:- \
           51:keyword 52:- 56:keyword 57:- 63:keyword 64:- 69:keyword 70:- \
           78:keyword 79:- 82:keyword 83:- 85:keyword 86:- 90:keyword 91:- \
           96:keyword" );
        ( ".5e2 .5e-2 .5E2 12e2 12e+2 01.25L 3. .a123 ... ..n .abc _x .a. .😀",
          2,
          "4:number 5:- 10:number 11:- 13:number 15:variable 16:- 18:number \
           20:variable 21:- 26:number 27:- 33:number 34:- 35:number 38:keyword \
           42:variable 43:- 46:keyword 47:- 50:variable 51:- 55:variable 56:- \
           57:- 58:variable 59:- 62:keyword 63:- 64:variable 65:- 66:-" );
        ( "0xf 0xGG 0XFF $+ -> ->> <<- <- <<= == != && :: %x% %% % #start",
          2,
          "3:number 4:- 6:number 8:variable 9:- 10:number 13:variable 14:- \
           15:operator 16:operator 17:- 19:operator 20:- 23:operator 24:- \
           27:operator 28:- 30:operator 31:- 34:operator 35:- 37:operator 38:- \
           40:operator 41:- 43:operator 44:- 46:operator 47:- \
           50:variableName.special 51:- 53:variableName.special 54:- \
           55:variableName.special 56:- 62:comment" );
        ( "`foo bar` `` `unclosed",
          2,
          "9:string.special 10:- 11:string.special 14:string.special \
           22:variable" );
      ] );
    ( "indentation and bracket contexts",
      [
        ("if (x)", 0, "2:keyword 3:- 4:- 5:variable 6:-");
        ("\tprint(y)", 2, "1:- 6:variable 7:- 8:variable 9:-");
        ( "else if (z) {",
          0,
          "4:keyword 5:- 7:keyword 8:- 9:- 10:variable 11:- 12:- 13:-" );
        ( "\tfoo(a=1, b=2,",
          2,
          "1:- 4:variable 5:- 6:variable 7:operator 8:number 9:- 10:- \
           11:variable 12:operator 13:number 14:-" );
        ("\t\tmore)", 8, "2:- 6:variable 7:-");
        ("}", 0, "1:-");
        ("f(", 0, "1:variable 2:-");
        ("\t# unaligned", 2, "1:- 12:comment");
        ("\tx==1", 2, "1:- 2:variable 3:operator 4:operator 5:number");
        (")", 0, "1:-");
        ("next;", 0, "4:keyword 5:punctuation");
        ("x[1,", 0, "1:variable 2:- 3:number 4:-");
        ("]", 1, "1:-");
      ] );
    ( "strings and escapes",
      [
        ( "x <- \"a\\x41\\u03bb\\U0001F600\\u{2a}\\123\\8\\q\\x4z",
          0,
          "1:variable 2:- 4:operator 5:- 6:string 7:string 11:string.special \
           17:string.special 27:string.special 33:string.special \
           37:string.special 39:string.special 41:string.special \
           43:string.special 45:string" );
        ("", 0, "");
        ( "  # bo\\u{missing\\u{again",
          0,
          "2:- 6:string 9:string.special 16:string 19:string.special 24:string"
        );
        ("end\"", 0, "4:string");
        ( "'a\\U{abc} b\\7\\77\\777\\' done'",
          0,
          "1:string 2:string 9:string.special 10:- 11:string 13:string.special \
           16:string.special 20:string.special 22:string.special 23:- \
           28:string" );
        ("\"\\", 0, "1:string 2:string.special");
      ] );
    ( "alignment, braceless, and adjacent assignment",
      [
        ("call(=+x)", 0, "4:builtin 5:- 7:operator 8:variable 9:-");
        ("fun(=+x)", 0, "3:variable 4:- 5:operator 6:operator 7:variable 8:-");
        ( "fun(x =+ 1)",
          0,
          "3:variable 4:- 5:variable 6:- 8:operator 9:- 10:number 11:-" );
        ("f( # a", 0, "1:variable 2:- 3:- 6:comment");
        ("=+1)", 2, "1:operator 2:operator 3:number 4:-");
        ("for", 0, "3:keyword");
        ("{x[", 0, "1:- 2:variable 3:-");
        ("] ;}", 0, "1:- 2:- 3:punctuation 4:-");
        ("if\tif(x)", 0, "2:keyword 3:- 5:keyword 6:- 7:variable 8:-");
        ("x", 2, "1:variable");
        ("if if (y)", 2, "2:keyword 3:- 5:keyword 6:- 7:- 8:variable 9:-");
        (";", 2, "1:punctuation");
      ] );
  ]

let test_r () =
  let mode = R.r in
  List.iter
    (fun (name, lines) ->
      let state = mode.start_state 2 in
      List.iter
        (fun (input, indent, tokens) ->
          let line = Mode.text input in
          let label = Printf.sprintf "%s: %S" name input in
          if mode.indent state (stripped line) ~unit_width:2 <> Some indent then
            failwith (label ^ ": unexpected indent");
          assert_tokens label mode state line tokens)
        lines)
    r_cases;
  let line state input = tokenize mode state (Mode.text input) in
  let state = mode.start_state 4 in
  assert (mode.indent state Text.empty ~unit_width:2 = Some (-2));
  ignore (line state "f(");
  let copy = mode.copy_state state in
  assert (line state "=+x)" = "1:operator 2:operator 3:variable 4:-");
  assert (line copy "=+2" = "1:operator 2:operator 3:number");
  assert (mode.indent copy (Mode.text ")") ~unit_width:2 = Some 0);
  ignore (line state "\"open");
  let copy = mode.copy_state state in
  assert (line state "close\"" = "6:string");
  assert (line state "# next" = "6:comment");
  assert (line copy "# next" = "6:string");
  (* The pinned mode reuses its module-level punctuation during a continuation. *)
  let first = mode.start_state 2 and second = mode.start_state 2 in
  ignore (line first "\"");
  ignore (line second "(");
  assert (line first "continued\"" = "10:string");
  assert (mode.indent first Text.empty ~unit_width:2 = Some 2);
  assert (mode.name = "r" && mode.merge_tokens);
  let data, editor = editor_data mode in
  assert (List.length data = 3);
  assert (
    State.language_data_at editor Mode.comment_tokens 0
    = [ ({ Mode.line = Some "#"; block = None } : Mode.comment_tokens) ]);
  (match State.language_data_at editor State.Language_data.word_chars 0 with
  | [ value ] -> assert (Text.equal value (Mode.text "."))
  | _ -> failwith "R word characters");
  assert (
    State.language_data_at editor Mode.autocomplete 0
    = [
        [
          "NULL";
          "NA";
          "Inf";
          "NaN";
          "NA_integer_";
          "NA_real_";
          "NA_complex_";
          "NA_character_";
          "TRUE";
          "FALSE";
          "list";
          "quote";
          "bquote";
          "eval";
          "return";
          "call";
          "parse";
          "deparse";
          "if";
          "else";
          "repeat";
          "while";
          "function";
          "for";
          "in";
          "next";
          "break";
        ];
      ]);
  assert (State.language_data_at editor Mode.electric_input 0 = []);
  assert (State.language_data_at editor Mode.indent_on_input 0 = [])

let sas_cases =
  [
    ( "number, symbol and whitespace rules",
      [
        ( "0x1f 0XCAFE 0x 012 0012 09 1.2e-3 4E+8 .25e2 .foo . 15E+ 1. 1e9",
          "4:number 5:- 11:number 12:- 13:number 14:- 15:- 16:number 18:number \
           19:- 23:number 24:- 25:number 26:number 27:- 33:number 34:- \
           38:number 39:- 44:number 45:- 46:number 49:- 50:- 51:number 52:- \
           54:number 55:- 56:operator 57:- 59:number 60:- 63:number" );
        ( "<= >= != <> = (:),{}.*< > + - / ^ []",
          "2:operator 3:- 5:operator 6:- 8:operator 9:- 11:operator 12:- \
           13:operator 14:- 15:operator 16:operator 17:operator 18:operator \
           19:operator 20:operator 21:number 22:operator 23:operator 24:- \
           25:operator 26:- 27:operator 28:- 29:operator 30:- 31:operator 32:- \
           33:operator 34:- 35:operator 36:operator" );
        ( "eq lt le gt ge in ne or EQ AND and not or; order info notify in\tnew",
          "2:operator 3:- 5:operator 6:- 8:operator 9:- 11:operator 12:- \
           14:operator 15:- 17:operator 18:- 20:operator 21:- 23:operator 24:- \
           26:- 27:- 30:- 31:- 34:- 35:- 38:- 39:- 42:- 43:- 48:- 49:- 53:- \
           54:- 60:- 61:- 63:- 64:- 67:-" );
        ( "élan 😀 &value &&x %web !name +ε word Keep",
          "4:- 5:- 6:- 7:- 8:- 14:variable 15:- 18:variable 19:- 23:- 24:- \
           29:- 30:- 31:operator 32:- 33:- 37:- 38:- 42:-" );
      ] );
    ( "comments and strings",
      [
        ("  * statement comment ; data no", "2:- 31:comment");
        ( "/* outer * interior / **/ \"a*b",
          "2:comment 3:- 10:comment 11:- 23:comment 25:comment 26:- 27:string \
           30:string" );
        ("  * preempts continued string", "2:- 29:comment");
        ( " c\" 'a''b' end /* many",
          "1:- 3:string 4:- 5:string 7:string 8:string 10:string 11:- 14:- \
           15:- 17:comment 18:- 22:comment" );
        ("", "");
        ( " */data example;",
          "1:- 3:comment 7:builtin 8:- 16:variableName.special" );
        ( "/* /* starts again */ x",
          "2:comment 3:- 5:comment 6:- 21:comment 22:- 23:-" );
        ("\"slashes \\\" tail\"", "1:string 11:string 12:- 17:-");
      ] );
    ( "data steps and formatting",
      [
        ("data only", "4:builtin 5:- 9:variableName.special");
        ("data= equality", "4:- 5:operator 6:- 14:-");
        ( "data lib.demo; set lib.source; run;",
          "4:builtin 5:- 14:variableName.special 15:- 18:def 19:- \
           23:variableName.special 31:- 35:builtin" );
        ( "data      next.name",
          "4:builtin 10:- 14:variableName.special 15:number 19:-" );
        ( "_n_ _error_ firstobs floor LABEL label KEEP keep and not",
          "3:def 4:- 11:def 12:- 20:def 21:- 26:def 27:- 32:def 33:- 38:def \
           39:- 43:def 44:- 48:def 49:- 52:operator 53:- 56:operator" );
        ( "a.b a. lone? var* floor. floor.; floor",
          "2:variableName.special 4:- 6:variable 7:- 12:- 13:- 16:def \
           17:operator 18:- 24:variable 25:- 31:variable 33:- 38:def" );
        ("unknown? unknown! unknown abc", "8:- 9:- 17:- 18:- 26:- 29:-");
        ("Keep foo.", "4:def 5:- 9:variableName.special");
        ("x.y Keep", "2:variableName.special 4:- 8:def");
        ("run;", "4:builtin");
      ] );
    ( "proc and macro transitions",
      [
        ( "proc print data=sashelp.class;",
          "4:builtin 5:- 10:variableName.special 11:- 15:def 16:operator 23:- \
           24:number 30:-" );
        ( "by sex; var age; quit;",
          "2:def 3:- 7:- 8:- 11:def 12:- 16:- 17:- 22:builtin" );
        ("by sex; missing", "2:- 3:- 7:- 8:- 15:-");
        ( "%macro main(arg);",
          "6:builtin 7:- 11:variableName.special 12:operator 15:atom \
           16:operator 17:atom" );
        ("%if &arg %then %do;", "3:def 4:- 8:variable 9:- 14:def 15:- 19:def");
        ( "unknown %let x=1; %end;",
          "7:atom 8:- 12:def 13:- 14:atom 15:operator 16:number 17:atom 18:- \
           23:def" );
        ("%mend;", "6:atom");
        ("%mend ;", "5:builtin 6:- 7:-");
        ("%put &sysdate9;", "4:def 5:- 15:variable");
        ("output", "6:-");
      ] );
    ( "overlapping contexts and dictionaries",
      [
        ( "libname filename options footnote title1 title",
          "7:def 8:- 16:- 17:- 24:builtin 25:- 33:def 34:- 40:- 41:- 46:def" );
        ("data", "4:builtin");
        ( "&skip 1 .25 real.name",
          "5:variable 6:- 7:number 8:- 11:number 12:- 16:variableName.special \
           17:number 21:-" );
        ("proc print", "4:builtin 5:- 10:-");
        ("run ;", "3:builtin 4:- 5:-");
        ("proc report", "4:builtin 5:- 11:-");
        ("data other", "4:builtin 5:- 10:variableName.special");
        ( "do end putc alter floor",
          "2:def 3:- 6:def 7:- 11:def 12:- 17:def 18:- 23:def" );
        ("quit;", "5:builtin");
        ("run;", "4:builtin");
        ("%macro nested", "6:builtin 7:- 13:variableName.special");
        ("data inner", "4:atom 5:- 10:atom");
        ("run;", "4:builtin");
        ("%mend", "5:builtin");
      ] );
  ]

let test_sas () =
  let mode = Sas.sas in
  List.iter
    (fun (name, lines) ->
      let state = mode.start_state 2 in
      List.iter
        (fun (input, tokens) ->
          let label = Printf.sprintf "%s: %S" name input in
          assert_tokens label mode state (Mode.text input) tokens)
        lines)
    sas_cases;
  let line state input = tokenize mode state (Mode.text input) in
  let state = mode.start_state 2 in
  assert (line state "data input;" = "4:builtin 5:- 11:variableName.special");
  assert (line state "/* open" = "2:comment 3:- 7:comment");
  let copy = mode.copy_state state in
  assert (line state "*/run;" = "2:comment 6:builtin");
  assert (line state "floor" = "5:-");
  assert (line copy "floor" = "5:comment");
  assert (line copy "*/floor" = "2:comment 7:def");
  assert (line state "'one" = "1:string 4:string");
  let copy = mode.copy_state state in
  assert (line state "two'" = "4:string");
  assert (line state "floor" = "5:-");
  assert (line copy "floor" = "5:string");
  assert (mode.indent copy (Mode.text "next") ~unit_width:2 = None);
  assert (mode.name = "sas" && mode.merge_tokens);
  let data, editor = editor_data mode in
  assert (List.length data = 1);
  assert (
    State.language_data_at editor Mode.comment_tokens 0
    = [
        ({ Mode.line = None; block = Some { open_ = "/*"; close = "*/" } }
          : Mode.comment_tokens);
      ]);
  assert (State.language_data_at editor Mode.electric_input 0 = []);
  assert (State.language_data_at editor Mode.indent_on_input 0 = [])

let () =
  test_r ();
  test_sas ()
