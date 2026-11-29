(* Golden spans from Legacy Modes 6.5.5 and Streamparser 6.0.0. *)

open Codemirror_ml_legacy_modes
module Parser = Mode.Parser
module Stream = Mode.Stream

let equal name expected actual =
  if expected <> actual then
    failwith (Printf.sprintf "%s: expected %S, got %S" name expected actual)

let token_spans (mode : _ Mode.t) state text =
  if Mode.Text.length text = 0 then (
    mode.blank_line state 2;
    "")
  else
    let stream = Stream.create ~tab_size:4 ~indent_unit:2 text in
    let rec read acc =
      if Stream.eol stream then String.concat " " (List.rev acc)
      else
        let start = Stream.pos stream in
        Stream.set_start stream start;
        let style = mode.token stream state in
        let stop = Stream.pos stream in
        if stop <= start || stop > Mode.Text.length text then
          failwith (Printf.sprintf "%s: invalid span at %d" mode.name start);
        let style = match style with None -> "" | Some tag -> ":" ^ tag in
        read (Printf.sprintf "%d-%d%s" start stop style :: acc)
    in
    read []

let tokens mode state line = token_spans mode state (Mode.text line)

let expect_line (mode : _ Mode.t) state (line, expected) =
  equal (mode.name ^ " " ^ line) expected (tokens mode state line)

let expect_group (mode : _ Mode.t) lines =
  let state = mode.start_state 2 in
  List.iter (expect_line mode state) lines

let expect_defaults name (mode : _ Mode.t) =
  equal "mode name" name mode.name;
  assert mode.merge_tokens;
  assert (mode.language_data = None);
  assert (mode.indent (mode.start_state 2) (Mode.text "}") ~unit_width:2 = None)

let test_cmake () =
  let mode = Cmake.cmake in
  expect_defaults "cmake" mode;
  expect_group mode
    [
      ( "cmake_minimum_required (VERSION 2.8.8)",
        "0-23:def 23-24:bracket 24-31 31-32 32-33:number 33-35 35-37 \
         37-38:bracket" );
      ( "f() x( z\t( A  (",
        "0-1 1-2:bracket 2-5:def 5-6:bracket 6-7 7-8 8-9 9-10:bracket 10-11 \
         11-12 12-14 14-15:bracket" );
      ("# comment", "0-9:comment");
      ("#note(", "0-5:def 5-6:bracket");
      ("(foo)", "0-1:bracket 1-4 4-5:bracket");
      (")foo(", "0-4:def 4-5:bracket");
    ];
  expect_group mode
    [
      ( "$a ${abc} ${unclosed $tail} $- ${} $É",
        "0-2:variableName.special 2-3 3-9:variableName.special 9-10 \
         10-20:variableName.special 20-21 21-27:variableName.special 27-28 \
         28-29:variable 29-30 30-31 31-32:variable 32-33 33-34 34-35 \
         35-36:variable 36-37" );
      ( "123 8x9 102(",
        "0-1:number 1-2:number 2-3:number 3-4 4-5:number 5-7 7-8 8-11:def \
         11-12:bracket" );
      ( "a-b1 -name () éé(",
        "0-4 4-5 5-11:def 11-12:bracket 12-13:bracket 13-14 14-15 15-16 \
         16-17:bracket" );
      ("a🙂z(\t )", "0-1 1-2 2-4:def 4-5:bracket 5-7 7-8:bracket");
    ];
  expect_group mode
    [
      ( "\"pre ${V} rest",
        "0-5:string 5-9:variableName.special 9-10 10-14:string" );
      ( "   after\\$X $Y\" suffix",
        "0-3 3-12:string 12-14:variableName.special 14-15:string 15-16 16-22" );
      ("'one $V", "0-7:string");
      ("", "");
      ("  two' 9", "0-2 2-6:string 6-7 7-8:number");
      ("\"end\\\" x", "0-6:string 6-7 7-8");
    ];
  let state = mode.start_state 2 in
  ignore (tokens mode state "\"continuation");
  let copy = mode.copy_state state in
  List.iter (expect_line mode copy)
    [ ("x\"", "0-2:string"); ("(a)", "0-1:bracket 1-2 2-3:bracket") ];
  List.iter (expect_line mode state)
    [ ("(a)", "0-3:string"); ("end\"", "0-4:string") ]

module State = Codemirror_ml_state
module Data = State.Editor_state.Language_data
module Key = State.Typed_key

let metadata (type a) (key : a Key.t) (mode : _ Mode.t) =
  let lookup (Data.Value (candidate, value)) : a option =
    match Key.equal candidate key with
    | Some Key.Refl -> Some value
    | None -> None
  in
  Option.bind mode.language_data (List.find_map lookup)

let test_dtd () =
  let mode = Dtd.dtd in
  equal "mode name" "dtd" mode.name;
  assert mode.merge_tokens;
  assert (metadata Mode.electric_input mode = None);
  assert (metadata Mode.comment_tokens mode = None);
  let indent_on_input = Option.get (metadata Mode.indent_on_input mode) in
  List.iter
    (fun (input, expected) ->
      assert (indent_on_input (Mode.text input) = expected))
    [
      (" \t]", true);
      (">", true);
      ("] ", false);
      (" ]>", false);
      (" >", true);
      ("\n>", true);
      (">\n", false);
    ];
  expect_group mode
    [
      ("<!DOCTYPE html [", "0-9:keyword 9-10 10-14:tag 14-15 15-16");
      ( "  <!ELEMENT root (child|other)+>",
        "0-2 2-11:keyword 11-12 12-16:tag 16-17 17-18 18-23:tag 23-24:keyword \
         24-29:tag 29-30 30-31 31-32" );
      ( "  <!ATTLIST root id CDATA #REQUIRED>",
        "0-2 2-11:keyword 11-12 12-16:tag 16-17 17-19:tag 19-20 20-25:tag \
         25-26 26-35:atom 35-36" );
      ("]>", "0-1 1-2");
    ];
  expect_group mode
    [
      ("<?xml", "0-2:meta 2-5:meta");
      (" version='1.0' ?> [x]", "0-1 1-17:meta 17-18 18-19 19-20 20-21");
      ("<!---->", "0-7:comment");
      ("<!-comment--", "0-12:comment");
      ("> kept", "0-6:comment");
      ("close-->", "0-8:comment");
      ( "# #PCDATA % * %entity;",
        "0-1 1-2 2-9:atom 9-10 10-11:number 11-12 12-13:number 13-14 14-21:tag \
         21-22" );
    ];
  expect_group mode
    [
      ("\"a\\\" quoted", "0-11:string");
      ("", "");
      ( "  more\" - + ? [ ] | >",
        "0-2 2-7:string 7-8 8-9 9-10 10-11 11-12 12-13 13-14 14-15 15-16 16-17 \
         17-18 18-19:keyword 19-20 20-21" );
      ( "a aa+ bb? cc1 _a \\a",
        "0-1 1-2 2-4:tag 4-5 5-6 6-8:tag 8-9 9-10 10-13:tag 13-14 14-16:tag \
         16-17 17-19:tag" );
      ("é🙂@", "0-1 1-2 2-3 3-4");
    ];
  let state = mode.start_state 2 in
  let expect_indent state cases =
    List.iter
      (fun (input, expected) ->
        let actual =
          Option.get (mode.indent state (Mode.text input) ~unit_width:3)
        in
        equal ("dtd indent " ^ input) (string_of_int expected)
          (string_of_int actual))
      cases
  in
  ignore (tokens mode state "<!DOCTYPE root [");
  expect_indent state
    [ ("", 6); (">", 6); ("]", 3); ("x>", 3); ("<x>", 6); ("] >", 3) ];
  ignore (tokens mode state "<!ELEMENT");
  expect_indent state [ ("", 9); (">", 6); ("]", 6); ("x>", 9); ("<x>", 9) ];
  ignore (tokens mode state "root");
  expect_indent state [ ("", 9); (">", 6); ("]", 6); ("x>", 9); ("<x>", 9) ];
  let other = mode.start_state 2 in
  ignore (tokens mode other "<?");
  ignore (tokens mode other "body?>");
  expect_indent state [ (">", 9) ];
  ignore (tokens mode other "?");
  expect_indent state [ ("", 9); (">", 9); ("]", 6); ("x>", 6); ("<x>", 9) ];
  ignore (tokens mode other "<");
  expect_indent state [ (">", 6); ("x>", 3); ("<x>", 6) ];
  expect_indent other [ (">", -6); ("]", -3) ];
  let copy = mode.copy_state state in
  ignore (tokens mode copy "]");
  expect_indent copy [ ("", 6) ];
  expect_indent state [ ("", 9) ];
  ignore (tokens mode state "<!-- continued");
  let copy = mode.copy_state state in
  expect_line mode copy ("end--> a", "0-6:comment 6-7 7-8");
  expect_line mode state ("a", "0-1:comment")

let test_webidl () =
  let mode = Webidl.web_idl in
  equal "mode name" "webidl" mode.name;
  assert mode.merge_tokens;
  assert (metadata Mode.electric_input mode = None);
  assert (metadata Mode.comment_tokens mode = None);
  assert (metadata Mode.indent_on_input mode = None);
  assert (mode.indent (mode.start_state 2) (Mode.text "}") ~unit_width:2 = None);
  let autocomplete = Option.get (metadata Mode.autocomplete mode) in
  equal "webidl autocomplete"
    "Clamp Constructor EnforceRange Exposed ImplicitThis Global PrimaryGlobal \
     LegacyArrayClass LegacyUnenumerableNamedProperties LenientThis \
     NamedConstructor NewObject NoInterfaceObject OverrideBuiltins PutForwards \
     Replaceable SameObject TreatNonObjectAsNull TreatNullAs EmptyString \
     Unforgeable Unscopeable unsigned short long unrestricted float double \
     boolean byte octet Promise ArrayBuffer DataView Int8Array Int16Array \
     Int32Array Uint8Array Uint16Array Uint32Array Uint8ClampedArray \
     Float32Array Float64Array ByteString DOMString USVString sequence object \
     RegExp Error DOMException FrozenArray any void attribute callback const \
     deleter dictionary enum getter implements inherit interface iterable \
     legacycaller maplike partial required serializer setlike setter static \
     stringifier typedef optional readonly or true false Infinity NaN null"
    (String.concat " " autocomplete);
  expect_group mode
    [
      ( "[Exposed=Window, TreatNullAs=EmptyString] interface Thing : DOMString {",
        "0-1 1-8:builtin 8-9:operator 9-15:variable 15-16 16-17 17-28:builtin \
         28-29:operator 29-40:builtin 40-41 41-42 42-51:keyword 51-52 \
         52-57:def 57-58 58-59:operator 59-60 60-69:builtin 69-70 70-71" );
      ( "  readonly attribute sequence<DOMString> values;",
        "0-2 2-10:keyword 10-11 11-20:keyword 20-21 21-29:type 29-30:operator \
         30-39:type 39-40:operator 40-41 41-47:variable 47-48" );
      ("};", "0-1 1-2");
      ( "long implements DOMString; long =x long = x long-x unsigned_foo",
        "0-4:builtin 4-5 5-15:keyword 15-16 16-25:builtin 25-26 26-27 \
         27-31:builtin 31-32 32-33:operator 33-34:variable 34-35 35-39:type \
         39-40 40-41:operator 41-42 42-43:variable 43-44 44-48:type 48-49 \
         49-50:variable 50-51 51-63:variable" );
    ];
  expect_group mode
    [
      ("typedef unsigned long", "0-7:keyword 7-8 8-16:type 16-17 17-21:type");
      ( "  NewType \t; callback /* note */ Fn = void();",
        "0-2 2-9:def 9-11 11-12 12-13 13-21:keyword 21-22 22-32:comment 32-33 \
         33-35:variable 35-36 36-37:operator 37-38 38-42:type 42-43 43-44 \
         44-45" );
      ("dictionary /* unterminated", "0-10:keyword 10-11 11-26:comment");
      ("", "");
      ( "\tclose */ DOMString enum Enum {\"a\",\"b\"};",
        "0-1 1-9:comment 9-10 10-19:type 19-20 20-24:keyword 24-25 25-29:def \
         29-30 30-31 31-34:string 34-35 35-38:string 38-39 39-40" );
      ( "interface partial interface-thing",
        "0-9:keyword 9-10 10-17:def 17-18 18-27:keyword 27-28 28-33:def" );
    ];
  expect_group mode
    [
      ( "0 08 0xAF 0x 1.2 1e+10 .12e-2 .-4 -.4 012 -Infinity NaN true false null",
        "0-1:number 1-2 2-3:number 3-4:number 4-5 5-9:number 9-10 10-11:number \
         11-12:variable 12-13 13-14:number 14-16:number 16-17 17-18:number \
         18-19:variable 19-20 20-22:number 22-23 23-29:number 29-30 30-31 \
         31-33:number 33-34 34-37:number 37-38 38-41:number 41-42 42-43 \
         43-51:atom 51-52 52-55:atom 55-56 56-60:atom 60-61 61-66:atom 66-67 \
         67-71:atom" );
      ( "\"\" \"x\\\"y\" @?=<> é🙂_x äid",
        "0-2:string 2-3 3-7:string 7-8:variable 8-9 9-10 10-11 11-12:operator \
         12-13:operator 13-14:operator 14-15:operator 15-16 16-17 17-18 18-19 \
         19-21:variable 21-22 22-23 23-25:variable" );
      ("// line", "0-7:comment");
      ( "/* open\xE2\x80\xA8end */ x",
        "0-7:comment 7-8 8-14:comment 14-15 15-16:variable" );
    ];
  let state = mode.start_state 2 in
  ignore (tokens mode state "typedef /* open");
  let copy = mode.copy_state state in
  List.iter (expect_line mode copy)
    [
      ("*/ Alias;", "0-2:comment 2-3 3-8:def 8-9");
      ("Other;", "0-5:variable 5-6");
    ];
  List.iter (expect_line mode state)
    [
      ("still comment", "0-13:comment");
      ("*/ Source;", "0-2:comment 2-3 3-9:def 9-10");
    ]

let test_ntriples () =
  let mode = Ntriples.ntriples in
  expect_defaults "ntriples" mode;
  expect_group mode
    [
      ( "<urn:s#fragment> <urn:p> <urn:o> .",
        "0-6:variable 6-15:url 15-16:variable 16-17 17-24:variable 24-25 \
         25-32:variable 32-33 33-34" );
      ( "_:blank <urn:p> \"hello\"@en-GB .",
        "0-8:builtin 8-15:variable 15-16 16-23:string 23-30:string.special \
         30-31" );
      ( "<urn:s> <urn:p> \"42\"^^<urn:type> .",
        "0-7:variable 7-8 8-15:variable 15-16 16-20:string 20-32:variable \
         32-33 33-34" );
      ( "<urn:s> <urn:p> _:blank .",
        "0-7:variable 7-8 8-15:variable 15-16 16-24:builtin 24-25" );
    ];
  expect_group mode
    [
      ("<unterminated", "0-13:variable");
      ("#a b##c>", "0-2:url 2-3 3-4 4-7:url 7-8:variable");
      ("_:one\tinside", "0-12:builtin");
      ("\"a\\\"b\"@en", "0-4:string 4-5 5-9:string");
      ("^x> ^", "0-3:variable 3-4 4-5:variable");
      ("<α🙂#新🙂>", "0-4:variable 4-8:url 8-9:variable");
      ("\t .?", "0-1 1-2 2-3 3-4");
      ( "# comment word",
        "0-1:url 1-2 2-3 3-4 4-5 5-6 6-7 7-8 8-9 9-10 10-11 11-12 12-13 13-14"
      );
    ];
  let state = mode.start_state 2 in
  expect_line mode state ("<a#frag", "0-2:variable 2-7:url");
  let copy = mode.copy_state state in
  let rest =
    [
      ("> <p> \"no closing", "0-1:variable 1-2 2-5:variable 5-6 6-17:string");
      ("", "");
      ("@fr. .", "0-5:string.special 5-6");
      ( "<s><p>\"\"^^<t#fragment>.",
        "0-3:variable 3-6:variable 6-8:string 8-22:variable 22-23" );
    ]
  in
  List.iter (expect_line mode copy) rest;
  List.iter (expect_line mode state) rest

let test_orphan_surrogates () =
  let high = 0xd800 and low = 0xdfff in
  let ascii ch = Char.code ch in
  let check (mode : _ Mode.t) code_units expected =
    let text =
      Result.get_ok (Mode.Text.of_code_units (Array.of_list code_units))
    in
    equal
      (mode.name ^ " orphan surrogates")
      expected
      (token_spans mode (mode.start_state 2) text)
  in
  check Cmake.cmake
    [
      ascii '"';
      high;
      ascii '$';
      ascii '{';
      ascii 'X';
      ascii '}';
      low;
      ascii '"';
    ]
    "0-2:string 2-6:variableName.special 6-8:string";
  check Dtd.dtd
    [
      ascii '<';
      ascii '?';
      ascii 'x';
      high;
      ascii '?';
      ascii '>';
      low;
      ascii '[';
    ]
    "0-2:meta 2-6:meta 6-7 7-8";
  check Webidl.web_idl
    (low :: ascii ':'
    :: (List.of_seq (String.to_seq "DOMString" |> Seq.map ascii) @ [ high ]))
    "0-1 1-2:operator 2-11:builtin 11-12";
  check Ntriples.ntriples
    [ ascii '<'; high; ascii '#'; low; ascii '>' ]
    "0-2:variable 2-4:url 4-5:variable"

let () =
  test_cmake ();
  test_dtd ();
  test_webidl ();
  test_ntriples ();
  test_orphan_surrogates ();
  print_endline "Legacy config parity: CMake, DTD, WebIDL, and N-Triples passed"
