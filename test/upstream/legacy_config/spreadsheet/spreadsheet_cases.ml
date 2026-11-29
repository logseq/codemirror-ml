module Mode = Codemirror_ml_legacy_modes.Mode
module Spreadsheet = Codemirror_ml_legacy_modes.Spreadsheet
module Stream = Mode.Stream
module Text = Mode.Text

let mode = Spreadsheet.spreadsheet
let text = Mode.text
let styled stop style = (stop, Some style)
let unstyled stop = (stop, None)

let code_units units =
  match Text.of_code_units units with
  | Ok content -> content
  | Error _ -> failwith "Invalid spreadsheet test code units"

(* Stop offsets and raw styles from @codemirror/legacy-modes 6.5.5 and
   @codemirror/streamparser 6.0.0, before driver retries or merging. *)
let oracle_cases =
  [
    ( "formula syntax",
      [
        ( text "=SUM(A1:B2)+obj.field,$x;{12foo 12_3 007}",
          [
            styled 1 "atom";
            styled 4 "keyword";
            styled 5 "bracket";
            styled 7 "variable";
            styled 8 "operator";
            styled 10 "variable";
            styled 11 "bracket";
            styled 12 "atom";
            styled 15 "keyword";
            styled 16 "atom";
            styled 21 "variable";
            styled 22 "atom";
            styled 23 "builtin";
            styled 24 "variable";
            styled 25 "atom";
            styled 26 "bracket";
            styled 31 "error";
            unstyled 32;
            styled 36 "error";
            unstyled 37;
            styled 40 "number";
            styled 41 "bracket";
          ] );
      ] );
    ( "operator and command spellings",
      [
        ( text {|.,;*-+^</=> \alphaZ \ABC \a42 \_ \\ \|},
          [
            styled 1 "atom";
            styled 2 "atom";
            styled 3 "atom";
            styled 4 "atom";
            styled 5 "atom";
            styled 6 "atom";
            styled 7 "atom";
            styled 8 "atom";
            styled 9 "atom";
            styled 10 "atom";
            unstyled 11;
            unstyled 12;
            styled 18 "string.special";
            styled 19 "variable";
            unstyled 20;
            styled 21 "atom";
            styled 24 "variable";
            unstyled 25;
            styled 27 "string.special";
            styled 29 "number";
            unstyled 30;
            styled 31 "atom";
            styled 32 "variable";
            unstyled 33;
            styled 34 "atom";
            styled 35 "atom";
            unstyled 36;
            styled 37 "atom";
          ] );
      ] );
    ( "identifier and number boundaries",
      [
        ( text "_f( a. P ] 2 3__m 2é ٣ 4x9_ 9_9 _9 1.0",
          [
            styled 2 "keyword";
            styled 3 "bracket";
            unstyled 4;
            styled 5 "keyword";
            styled 6 "atom";
            unstyled 7;
            styled 8 "variable";
            unstyled 9;
            styled 10 "bracket";
            unstyled 11;
            styled 12 "number";
            unstyled 13;
            styled 17 "error";
            unstyled 18;
            styled 19 "number";
            unstyled 20;
            unstyled 21;
            unstyled 22;
            unstyled 23;
            styled 27 "error";
            unstyled 28;
            styled 31 "error";
            unstyled 32;
            styled 34 "variable";
            unstyled 35;
            styled 36 "number";
            styled 37 "atom";
            styled 38 "number";
          ] );
      ] );
    ( "strings and quoting",
      [
        ( text {|"a'b\"c" 'a"b\'c' "" ''"😀" next|},
          [
            styled 8 "string";
            unstyled 9;
            styled 17 "string";
            unstyled 18;
            styled 20 "string";
            unstyled 21;
            styled 23 "string";
            styled 27 "string";
            unstyled 28;
            styled 32 "variable";
          ] );
      ] );
    ( "double-quote continuation",
      [
        (text {|"start\|}, [ styled 7 "string" ]);
        (Text.empty, []);
        (text {|tail'\"end"z|}, [ styled 11 "string"; styled 12 "variable" ]);
      ] );
    ( "single-quote continuation",
      [
        (text {|'start "😀|}, [ styled 10 "string" ]);
        (Text.empty, []);
        (text "tail' x", [ styled 5 "string"; unstyled 6; styled 7 "variable" ]);
      ] );
    ( "empty and escaped classes",
      [
        ( text {|[] [a\]b] [[x]] [\😀]x|},
          [
            styled 1 "bracket";
            styled 1 "operator";
            styled 2 "bracket";
            unstyled 3;
            styled 4 "bracket";
            styled 8 "operator";
            styled 9 "bracket";
            unstyled 10;
            styled 11 "bracket";
            styled 13 "operator";
            styled 14 "bracket";
            styled 15 "bracket";
            unstyled 16;
            styled 17 "bracket";
            styled 20 "operator";
            styled 21 "bracket";
            styled 22 "variable";
          ] );
      ] );
    ( "class continuation",
      [
        (text "[abc", [ styled 1 "bracket"; styled 4 "operator" ]);
        (Text.empty, []);
        (text {|def\]g|}, [ styled 6 "operator" ]);
        ( text "]x",
          [ styled 0 "operator"; styled 1 "bracket"; styled 2 "variable" ] );
      ] );
    ( "class escape failure",
      [
        ( text {|[\|},
          [ styled 1 "bracket"; styled 1 "operator"; styled 2 "atom" ] );
        ( text {|x [a\|},
          [
            styled 1 "variable";
            unstyled 2;
            styled 3 "bracket";
            styled 4 "operator";
            styled 5 "atom";
          ] );
        (text "y", [ styled 1 "variable" ]);
      ] );
    ( "ECMAScript whitespace and UTF-16",
      [
        ( Text.concat
            [
              text "\t\u{00a0}\u{1680}\u{2007}\u{2028}\u{2029}\u{feff}😀";
              code_units [| 0xd800 |];
              text "\u{0085}\u{180e}\u{200b} éZ";
            ],
          [
            unstyled 7;
            unstyled 8;
            unstyled 9;
            unstyled 10;
            unstyled 11;
            unstyled 12;
            unstyled 13;
            unstyled 14;
            unstyled 15;
            styled 16 "variable";
          ] );
      ] );
    ( "class dot restriction",
      [
        ( text "[a\\\u{2028}x] [\\\u{2029}x]",
          [
            styled 1 "bracket";
            styled 2 "operator";
            styled 3 "atom";
            unstyled 4;
            styled 5 "variable";
            styled 6 "bracket";
            unstyled 7;
            styled 8 "bracket";
            styled 8 "operator";
            styled 9 "atom";
            unstyled 10;
            styled 11 "variable";
            styled 12 "bracket";
          ] );
      ] );
    ( "string separator after ordinary or escaped content",
      [
        ( text "\"a\u{2028}b\u{2029}c\" \"\\\u{2029}d\"",
          [ styled 7 "string"; unstyled 8; styled 13 "string" ] );
      ] );
  ]

let expect_line name state (content, expected) =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 content in
  if Stream.eol stream then mode.blank_line state 2;
  let show = function
    | Some style -> Printf.sprintf "%S" style
    | None -> "null"
  in
  List.iter
    (fun (stop, style) ->
      let start = Stream.pos stream in
      if Stream.eol stream then
        failwith (Printf.sprintf "%s stopped early at %d" name start);
      Stream.set_start stream start;
      let actual_style = mode.token stream state in
      let actual_stop = Stream.pos stream in
      if (actual_stop, actual_style) <> (stop, style) then
        failwith
          (Printf.sprintf "%s at %d expected (%d, %s), got (%d, %s)" name start
             stop (show style) actual_stop (show actual_style)))
    expected;
  if Stream.pos stream <> Text.length content then
    failwith (Printf.sprintf "%s left unconsumed input" name)

let expect_empty name state style =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 Text.empty in
  if mode.token stream state <> style || Stream.pos stream <> 0 then
    failwith (name ^ " changed the empty stream token")

let () =
  List.iter
    (fun (name, lines) ->
      List.iter (expect_line name (mode.start_state 2)) lines)
    oracle_cases;
  let expect name state line tokens =
    expect_line name state (text line, tokens)
  in
  let string_state = mode.start_state 2 in
  expect "open string" string_state "\"a" [ styled 2 "string" ];
  let string_copy = mode.copy_state string_state in
  expect_empty "open string" string_copy (Some "string");
  expect "close original string" string_state "b\"c"
    [ styled 2 "string"; styled 3 "variable" ];
  expect "close copied string" string_copy "end\" d"
    [ styled 4 "string"; unstyled 5; styled 6 "variable" ];
  let class_state = mode.start_state 2 in
  expect "open class" class_state "[a"
    [ styled 1 "bracket"; styled 2 "operator" ];
  let class_copy = mode.copy_state class_state in
  expect_empty "open class" class_copy (Some "operator");
  expect "close original class" class_state "]x"
    [ styled 0 "operator"; styled 1 "bracket"; styled 2 "variable" ];
  expect "close copied class" class_copy "b] y"
    [ styled 1 "operator"; styled 2 "bracket"; unstyled 3; styled 4 "variable" ];
  let fresh = mode.start_state 4 in
  expect_empty "initial state" fresh None;
  if
    mode.name <> "spreadsheet" || (not mode.merge_tokens)
    || Option.is_some mode.language_data
    || mode.indent fresh (text "  ]") ~unit_width:4 <> None
    || mode.indent class_copy Text.empty ~unit_width:2 <> None
  then failwith "Unexpected spreadsheet callback defaults";
  (* The pinned string loop hangs on these fallback starts. *)
  expect "string separator progress" fresh "\"\u{2028}\" 'x\"\u{2029}y'"
    [ styled 3 "string"; unstyled 4; styled 10 "string" ]
