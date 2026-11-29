(* Golden spans from Legacy Modes 6.5.5 and Streamparser 6.0.0. *)

open Codemirror_ml_legacy_modes
module Parser = Mode.Parser
module Stream = Mode.Stream

let equal name expected actual =
  if expected <> actual then
    failwith (Printf.sprintf "%s: expected %S, got %S" name expected actual)

let tokens (mode : _ Mode.t) state line =
  let text = Mode.text line in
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
          failwith
            (Printf.sprintf "%s: invalid span at %S:%d" mode.name line start);
        let style = match style with None -> "" | Some tag -> ":" ^ tag in
        read (Printf.sprintf "%d-%d%s" start stop style :: acc)
    in
    read []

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

let () = test_cmake ()
