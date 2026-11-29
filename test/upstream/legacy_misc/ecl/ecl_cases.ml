(* Observable fixtures from the ECL mode at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7 and @codemirror/language 6.13.1.
   Upstream copyright (C) 2018-2022 by Marijn Haverbeke and others. See LICENSE. *)

open Codemirror_ml_legacy_modes
module Stream = Mode.Stream
module Text = Mode.Text
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let mode = Ecl.ecl
let text = Mode.text

let trace ?(pos = 0) ?override_indent state line =
  let stream = Stream.create ?override_indent ~tab_size:4 ~indent_unit:2 line in
  Stream.set_pos stream pos;
  let rec read tokens =
    if Stream.eol stream then List.rev tokens
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = mode.token stream state in
      let stop = Stream.pos stream in
      if stop <= start then failwith "ECL did not advance";
      read ((stop, style) :: tokens)
  in
  read []

let keyword = Some "keyword"
let variable = Some "variable"
let modifier = Some "modifier"
let typ = Some "type"
let builtin = Some "builtin"
let atom = Some "atom"
let number = Some "number"
let operator = Some "operator"
let comment = Some "comment"
let meta = Some "meta"
let string = Some "string"

let show_trace =
  List.map (fun (stop, style) ->
      Printf.sprintf "%d:%s" stop (Option.value style ~default:"-"))

let expect_tokens label state line expected =
  let actual = trace state line in
  if actual <> expected then
    failwith
      (Printf.sprintf "%s: expected %s, got %s" label
         (String.concat " " (show_trace expected))
         (String.concat " " (show_trace actual)))

let check_tokens () =
  let check_lines label cases =
    let state = mode.start_state 2 in
    List.iter
      (fun (line, expected) -> expect_tokens label state (text line) expected)
      cases
  in
  check_lines "word priority and sized types"
    [
      ( "ABS Apply All False TRUE null ASCII BOOLEAN Record SOaPCall \
         deprecated WAIΤ wait",
        [
          (3, keyword);
          (4, None);
          (9, variable);
          (10, None);
          (13, modifier);
          (14, None);
          (19, modifier);
          (20, None);
          (24, modifier);
          (25, None);
          (29, atom);
          (30, None);
          (35, keyword);
          (36, None);
          (43, typ);
          (44, None);
          (50, modifier);
          (51, None);
          (59, keyword);
          (60, None);
          (70, builtin);
          (71, None);
          (74, None);
          (75, None);
          (76, None);
          (80, variable);
        ] );
      ( "Record12 SET16 token_8 ascii123 varunicode_07 udecimal_ INTEGER_02 \
         unsigned_integer string",
        [
          (8, typ);
          (9, None);
          (14, typ);
          (15, None);
          (22, typ);
          (23, None);
          (31, typ);
          (32, None);
          (45, typ);
          (46, None);
          (55, typ);
          (56, None);
          (66, typ);
          (67, None);
          (83, None);
          (84, None);
          (90, typ);
        ] );
      ( "$abs abs$ Keydiff iKeydiff Keydiff_ Keydiff😀 1.2E-5 2_ab.c 0xFF",
        [
          (4, None);
          (5, None);
          (9, None);
          (10, None);
          (17, variable);
          (18, None);
          (19, None);
          (26, variable);
          (27, None);
          (35, None);
          (36, None);
          (43, variable);
          (44, None);
          (45, None);
          (46, None);
          (50, number);
          (51, operator);
          (52, number);
          (53, None);
          (59, number);
          (60, None);
          (64, number);
        ] );
    ];
  check_lines "punctuation and operator precedence"
    [
      ( "[]{}(),;:. +--*/%/=!?|&<> *= /+/* // comment",
        [
          (1, None);
          (2, None);
          (3, None);
          (4, None);
          (5, None);
          (6, None);
          (7, None);
          (8, None);
          (9, None);
          (10, None);
          (11, None);
          (25, operator);
          (26, None);
          (28, operator);
          (29, None);
          (33, operator);
          (34, None);
          (44, comment);
        ] );
      ( "a+b#notMeta #dataset",
        [
          (1, None); (2, operator); (3, None); (11, None); (12, None); (20, None);
        ] );
      ("\t #pragma", [ (2, None); (9, meta) ]);
    ];
  check_lines "comments and start of line"
    [
      ("/**/#pragma", [ (4, comment); (11, meta) ]);
      ("x/*carry", [ (1, None); (8, comment) ]);
      ("\tfoo*", [ (1, None); (5, comment) ]);
      ("/ still open */ #notMeta", [ (15, comment); (16, None); (24, meta) ]);
      ("/*", [ (2, comment) ]);
      ("*/ #isMeta", [ (2, comment); (3, None); (10, meta) ]);
      ("// #comment", [ (11, comment) ]);
      ("/*/", [ (3, comment) ]);
      ("x", [ (1, comment) ]);
    ];
  check_lines "literal recovery"
    [
      ( {|"quo\"te"'x\'y' "plain|},
        [ (9, string); (15, string); (16, None); (22, string) ] );
      ({|after "carry\|}, [ (5, None); (6, None); (13, string) ]);
      ("\t", [ (1, None) ]);
      ("\tclose\" null", [ (1, None); (7, string); (8, None); (12, atom) ]);
      ({|'double\\|}, [ (9, string) ]);
      ({|word "open\|}, [ (4, None); (5, None); (11, string) ]);
      ({|close" // tail|}, [ (6, string); (7, None); (14, comment) ]);
    ];
  let text =
    Text.concat
      [
        text "😀x ";
        Text.from_code_point 0xd800;
        text "ABS ";
        Text.from_code_point 0xdc00;
        text "a a😀b \u{feff}\u{2028}false";
      ]
  in
  expect_tokens "raw UTF-16 boundaries" (mode.start_state 2) text
    [
      (1, None);
      (3, None);
      (4, None);
      (8, None);
      (9, None);
      (11, None);
      (12, None);
      (13, None);
      (14, None);
      (16, None);
      (19, None);
      (24, modifier);
    ]

let expect_indent state after unit_width expected =
  match mode.indent state (text after) ~unit_width with
  | Some actual when actual = expected -> ()
  | actual ->
      failwith
        (Printf.sprintf "indent before %S with unit %d: expected %d, got %s"
           after unit_width expected
           (Option.fold ~none:"None" ~some:string_of_int actual))

let check_indents () =
  List.iter
    (fun (lines, checks) ->
      let state = mode.start_state 2 in
      List.iter (fun line -> ignore (trace state (text line))) lines;
      List.iter
        (fun (after, narrow, wide) ->
          expect_indent state after 2 narrow;
          expect_indent state after 6 wide)
        checks)
    [
      ([], [ ("", 0, 4); ("x", 0, 4); ("}", 0, 4) ]);
      ([ "name" ], [ ("", 2, 6); ("x", 2, 6); ("{", 0, 0); ("}", 0, 4) ]);
      ([ "foo:" ], [ ("", 0, 4); ("}", 0, 4) ]);
      ([ "if if if" ], [ ("", 2, 6); ("}", 2, 6); ("{", 0, 0) ]);
      ([ "if if if"; ";" ], [ ("", 2, 6); ("{", 0, 0) ]);
      ([ "{" ], [ ("x", 2, 6); ("}", 0, 0); (")", 2, 6) ]);
      ([ "{"; "  call" ], [ ("x", 4, 8); ("}", 0, 0); ("{", 2, 2) ]);
      ([ "{"; "  call"; "}" ], [ ("x", 0, 4); ("}", 0, 4); ("{", 0, 4) ]);
      ([ "{ one"; "  [" ], [ ("x", 4, 8); ("]", 2, 2); ("}", 4, 8) ]);
      ([ "{ one"; "  ["; "]}" ], [ ("x", 0, 4); ("}", 0, 4); ("{", 0, 4) ]);
      ([ "{ one"; "  ["; "}" ], [ ("x", 4, 8); ("]", 2, 2); ("}", 4, 8) ]);
      ([ "\tfoo( abc" ], [ ("x", 8, 8); (")", 7, 7); (" )", 8, 8) ]);
      ([ "\tfoo(" ], [ ("x", 6, 10); (")", 4, 4) ]);
      ([ "\tfoo("; "\t  /* comment */ abc" ], [ ("x", 6, 10); (")", 4, 4) ]);
      ([ "\tfoo(/* comment */" ], [ ("x", 6, 10); (")", 4, 4) ]);
      ([ "  {"; "/*" ], [ ("x", 0, 0); ("}", 0, 0) ]);
      ([ "  {"; "/*"; "*/" ], [ ("x", 4, 8); ("}", 2, 2) ]);
      ([ "  {"; {|"abc\|} ], [ ("x", 0, 0); ("}", 0, 0) ]);
      ([ "  {"; {|"abc\|}; {|end"|} ], [ ("x", 2, 6); ("}", 2, 2) ]);
    ];
  let state = mode.start_state 2 in
  ignore (trace ~override_indent:11 state (text "\t{"));
  expect_indent state "x" 2 13;
  expect_indent state "}" 2 11

let check_copy () =
  let root = mode.start_state 2 in
  ignore (trace root (text "["));
  let fork = mode.copy_state root in
  expect_indent root "x" 2 2;
  ignore (trace ~pos:1 fork (text "[ x"));
  (* StreamLanguage's upstream default copy shares the pending context frame. *)
  expect_indent root "x" 2 1;
  ignore (trace fork (text "/*"));
  expect_indent root "x" 2 1;
  expect_indent fork "x" 2 0;
  mode.blank_line fork 2;
  expect_tokens "copied comment state across a blank line" fork (text "*/]")
    [ (2, comment); (3, None) ];
  expect_indent root "x" 2 1;
  expect_indent fork "x" 2 0

let check_metadata () =
  let check_indent_on_input accepts =
    List.iter
      (fun (line, expected) ->
        if accepts (text line) <> expected then
          failwith
            (Printf.sprintf "unexpected indentOnInput result for %S" line))
      [
        ("{", true);
        (" \t}", true);
        ("\n{", true);
        ("\u{feff}\u{2028}}", true);
        ("{\n", false);
        ("}\r", false);
        ("{}", false);
        (" { ", false);
        ("x{", false);
        ("\u{85}{", false);
        ("\u{180e}}", false);
      ]
  in
  if mode.name <> "ecl" || not mode.merge_tokens then
    failwith "ECL mode defaults";
  match mode.language_data with
  | Some [ Data.Value (key, value) ] -> (
      match Key.equal key Mode.indent_on_input with
      | Some Key.Refl -> check_indent_on_input value
      | None -> failwith "ECL metadata should expose only indentOnInput")
  | _ -> failwith "ECL metadata should expose only indentOnInput"

let () =
  check_tokens ();
  check_indents ();
  check_copy ();
  check_metadata ()
