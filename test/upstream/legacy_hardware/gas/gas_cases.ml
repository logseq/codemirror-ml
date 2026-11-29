(* Golden spans from legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7
   run with @codemirror/streamparser 6.0.0. Each pair is a token's UTF-16
   length and style. Adjacent equal styles are intentionally left separate. *)

open Codemirror_ml_legacy_modes
module Stream = Mode.Stream
module Text = Mode.Text
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let show_style = Option.value ~default:"<unstyled>"

let check_line (mode : _ Mode.t) state label line expected =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 line in
  List.iter
    (fun (width, style) ->
      let from = Stream.pos stream in
      Stream.set_start stream from;
      let actual = mode.token stream state in
      let actual_width = Stream.pos stream - from in
      if actual_width <> width || actual <> style then
        failwith
          (Printf.sprintf
             "%s at %d: expected length %d style %s, got length %d style %s"
             label from width (show_style style) actual_width
             (show_style actual)))
    expected;
  if Stream.pos stream <> Text.length line then failwith (label ^ ": suffix")

let check_lines (mode : _ Mode.t) lines =
  let state = mode.start_state 2 in
  List.iter
    (fun (line, expected) ->
      check_line mode state line (Mode.text line) expected)
    lines

let unstyled width = (width, None)
let styled width style = (width, Some style)
let number width = styled width "number"
let tag width = styled width "tag"
let comment width = styled width "comment"
let builtin width = styled width "builtin"
let register width = styled width "variable"
let special width = styled width "variableName.special"
let space = unstyled 1

let shared_cases =
  [
    ( "\t.TEXT .p2align .UNKNOWN .syntax",
      [
        space; builtin 5; space; builtin 8; space; unstyled 8; space; unstyled 7;
      ] );
    ( "0xFa 0X1f 0xQ 12_34 .1 =VALUE =7 9: _9: 1f 123",
      [
        number 4;
        space;
        number 1;
        unstyled 3;
        space;
        number 2;
        unstyled 1;
        space;
        number 2;
        unstyled 3;
        space;
        unstyled 2;
        space;
        tag 6;
        space;
        tag 2;
        space;
        number 1;
        unstyled 1;
        space;
        tag 3;
        space;
        number 1;
        unstyled 1;
        space;
        number 3;
      ] );
    ( {| "esc\"ape" "unfinished\|},
      [ space; styled 10 "string"; space; styled 12 "string" ] );
    ({|after" ff|}, [ unstyled 5; styled 4 "string" ]);
    ("/ /***/ /* first *", [ unstyled 1; space; comment 5; space; comment 10 ]);
    (" / still comment", [ comment 16 ]);
    ("end */ .word", [ comment 6; space; builtin 5 ]);
    ("constructor: __proto__:", [ tag 12; space; tag 10 ]);
  ]

let x86_cases =
  [
    ( "Label: MOV %EAX, %al {Fs}",
      [
        tag 6;
        space;
        unstyled 3;
        space;
        unstyled 1;
        special 3;
        unstyled 1;
        space;
        unstyled 1;
        register 2;
        space;
        styled 1 "bracket";
        styled 2 "keyword";
        styled 1 "bracket";
      ] );
    ("x # x86 comment", [ unstyled 1; space; comment 13 ]);
    ( "x @ arm comment",
      [ unstyled 1; space; unstyled 1; space; unstyled 3; space; unstyled 7 ] );
    ("#42 #dead #-4 #_value # text", [ comment 28 ]);
    ("﻿/*", [ space; comment 2 ]);
    ("*/eax", [ comment 2; special 3 ]);
  ]

let arm_cases =
  [
    ("x @ arm comment", [ unstyled 1; space; comment 13 ]);
    ( "r0 R12 r13 LR PC SP r16",
      [
        register 2;
        space;
        register 3;
        space;
        special 3;
        space;
        special 2;
        space;
        special 2;
        space;
        special 2;
        space;
        unstyled 3;
      ] );
    ( "#42 #dead #-4 #_value # text",
      [
        number 3;
        space;
        number 5;
        space;
        number 1;
        unstyled 1;
        number 1;
        space;
        number 7;
        space;
        number 1;
        space;
        unstyled 4;
      ] );
    ("﻿/*", [ space; comment 2 ]);
    ("*/eax", [ comment 2; unstyled 3 ]);
  ]

let check_utf16 mode state =
  (* x, slash, NBSP, e-acute, a surrogate pair, a lone high surrogate, space. *)
  let line =
    [|
      0x78;
      0x2f;
      0xa0;
      0xe9;
      0xd835;
      0xdc9c;
      0xd800;
      0x20;
      0x2e;
      0x57;
      0x4f;
      0x52;
      0x44;
    |]
  in
  match Text.of_code_units line with
  | Ok text ->
      check_line mode state "UTF-16" text
        (List.init 8 (fun _ -> unstyled 1) @ [ builtin 5 ])
  | Error _ -> failwith "Invalid test fixture"

let expect_comments (type a) (key : a Key.t) (value : a) expected_line =
  match Key.equal Mode.comment_tokens key with
  | Some Key.Refl ->
      let ({ line; block } : Mode.comment_tokens) = value in
      assert (line = Some expected_line);
      assert (block = Some { open_ = "/*"; close = "*/" })
  | None -> failwith "Missing comment metadata"

let check_mode (mode : _ Mode.t) expected_line =
  assert (mode.name = "gas");
  assert mode.merge_tokens;
  (match mode.language_data with
  | Some [ Data.Value (key, value) ] -> expect_comments key value expected_line
  | _ -> failwith "Unexpected language metadata");
  let state = mode.start_state 2 in
  assert (mode.indent state (Mode.text "}") ~unit_width:2 = None);
  check_utf16 mode state;
  check_line mode state "/* open" (Mode.text "/* open") [ comment 7 ];
  let copied = mode.copy_state state in
  mode.blank_line state 2;
  check_line mode copied "*/ .word" (Mode.text "*/ .word")
    [ comment 2; space; builtin 5 ];
  check_line mode state ".word" (Mode.text ".word") [ comment 5 ];
  check_line mode copied ".word" (Mode.text ".word") [ builtin 5 ];
  List.iter
    (fun name ->
      let stream = Stream.create ~tab_size:4 ~indent_unit:2 (Mode.text name) in
      (* These inherited JavaScript object members yield non-string styles
         upstream, which StreamLanguage rejects. The typed port rejects them
         at the callback, after consuming the same span. *)
      (match mode.token stream copied with
      | exception Invalid_argument _ -> ()
      | _ -> failwith ("Expected invalid style for " ^ name));
      assert (Stream.pos stream = String.length name))
    [ "Constructor"; "__proto__" ]

let () =
  check_lines Gas.gas shared_cases;
  check_lines Gas.gas_arm shared_cases;
  check_lines Gas.gas x86_cases;
  check_lines Gas.gas_arm arm_cases;
  check_mode Gas.gas "#";
  check_mode Gas.gas_arm "@"
