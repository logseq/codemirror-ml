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

let () = test_r ()
