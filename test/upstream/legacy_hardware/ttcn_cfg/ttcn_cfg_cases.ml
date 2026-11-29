(* Expected results recorded from Legacy Modes 6.5.5, mode/ttcn-cfg.js
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7), with Streamparser 6.0.0.
   Copy and indent defaults are from Language 6.13.1's fullParser. *)

open Codemirror_ml_legacy_modes
module Stream = Mode.Stream
module Text = Mode.Text
module State = Codemirror_ml_state
module Data = State.Editor_state.Language_data

let mode = Ttcn_cfg.ttcn_cfg
let text = Mode.text
let space = None
let atom = Some "atom"
let comment = Some "comment"
let deleted = Some "deleted"
let keyword = Some "keyword"
let number = Some "number"
let operator = Some "operator"
let punctuation = Some "punctuation"
let string = Some "string"
let variable = Some "variable"
let check condition message = if not condition then failwith message
let show_style = function None -> "null" | Some style -> style

let check_line label state input expected =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 input in
  if Stream.eol stream then mode.blank_line state (Stream.indent_unit stream);
  List.iter
    (fun (from, to_, style) ->
      check (not (Stream.eol stream)) (label ^ ": missing token");
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let actual = mode.token stream state in
      let stop = Stream.pos stream in
      if (start, stop, actual) <> (from, to_, style) then
        failwith
          (Printf.sprintf "%s: expected [%d,%d) %s, got [%d,%d) %s" label from
             to_ (show_style style) start stop (show_style actual)))
    expected;
  check (Stream.eol stream) (label ^ ": unexpected trailing token")

let line label state input expected =
  check_line label state (text input) expected

let token_ranges () =
  let start () = mode.start_state 2 in
  line "assignment and masks" (start ())
    "  \t[LOGGING] LogFile := 12.3oops || LOG_ALL | BeginControlPart # trailing"
    [
      (0, 3, space);
      (3, 12, number);
      (12, 13, space);
      (13, 20, keyword);
      (20, 21, space);
      (21, 22, punctuation);
      (22, 23, punctuation);
      (23, 24, space);
      (24, 32, number);
      (32, 33, space);
      (33, 35, operator);
      (35, 36, space);
      (36, 43, atom);
      (43, 44, space);
      (44, 45, operator);
      (45, 46, space);
      (46, 62, deleted);
      (62, 63, space);
      (63, 73, comment);
    ];
  line "fallback and section prefixes" (start ())
    "[foo]]tail [Ü] [ -7 .5 0x20 foo$bar a.b $macro ;{}(), // /* ?"
    [
      (0, 10, number);
      (10, 11, space);
      (11, 12, number);
      (12, 13, variable);
      (13, 14, variable);
      (14, 15, space);
      (15, 16, number);
      (16, 17, space);
      (17, 19, variable);
      (19, 20, space);
      (20, 22, variable);
      (22, 23, space);
      (23, 27, number);
      (27, 28, space);
      (28, 35, variable);
      (35, 36, space);
      (36, 37, variable);
      (37, 39, variable);
      (39, 40, space);
      (40, 46, variable);
      (46, 47, space);
      (47, 48, variable);
      (48, 49, variable);
      (49, 50, variable);
      (50, 51, variable);
      (51, 52, variable);
      (52, 53, variable);
      (53, 54, space);
      (54, 55, variable);
      (55, 56, variable);
      (56, 57, space);
      (57, 58, variable);
      (58, 59, variable);
      (59, 60, space);
      (60, 61, variable);
    ];
  line "case-sensitive vocabularies" (start ())
    "Yes yes ERROR Error TTCN_DEBUG Debug EndTestCase endTestCase __proto__ \
     constructor"
    [
      (0, 3, keyword);
      (3, 4, space);
      (4, 7, variable);
      (7, 8, space);
      (8, 13, atom);
      (13, 14, space);
      (14, 19, keyword);
      (19, 20, space);
      (20, 30, atom);
      (30, 31, space);
      (31, 36, variable);
      (36, 37, space);
      (37, 48, deleted);
      (48, 49, space);
      (49, 60, variable);
      (60, 61, space);
      (61, 70, variable);
      (70, 71, space);
      (71, 82, variable);
    ];
  let input =
    Text.concat
      [
        text "éYes あLOG_ALL 😀END ";
        Result.get_ok (Text.of_code_units [| 0xd800; 88; 32; 0xdfff |]);
        text " \u{feff}\tNo";
      ]
  in
  check_line "UTF-16 and non-ASCII word boundaries" (start ()) input
    [
      (0, 4, variable);
      (4, 5, space);
      (5, 13, variable);
      (13, 14, space);
      (14, 15, variable);
      (15, 19, variable);
      (19, 20, space);
      (20, 22, variable);
      (22, 23, space);
      (23, 24, variable);
      (24, 27, space);
      (27, 29, keyword);
    ]

let strings_and_checkpoints () =
  let state = mode.start_state 2 in
  line "even backslashes and suffix case" state
    {| "alpha\\"q '101'b '12'O "done"h "x"Other |}
    [
      (0, 1, space);
      (1, 10, string);
      (10, 11, variable);
      (11, 12, space);
      (12, 18, string);
      (18, 19, space);
      (19, 24, string);
      (24, 25, space);
      (25, 32, string);
      (32, 33, space);
      (33, 37, string);
      (37, 41, variable);
      (41, 42, space);
    ];
  line "escaped quotes and comment marker in string" state
    {| "a\"b" 'a\'b' "💡"Q '#'o # tail|}
    [
      (0, 1, space);
      (1, 7, string);
      (7, 8, space);
      (8, 14, string);
      (14, 15, space);
      (15, 19, string);
      (19, 20, variable);
      (20, 21, space);
      (21, 25, string);
      (25, 26, space);
      (26, 32, comment);
    ];
  line "open string with a trailing backslash" state "\u{00a0}'open\\"
    [ (0, 1, space); (1, 7, string) ];
  line "blank line inside string" state "" [];
  line "whitespace-only line inside string" state "\t " [ (0, 2, space) ];
  line "continuation resets escape state" state " \t'B LogFile"
    [ (0, 2, space); (2, 4, string); (4, 5, space); (5, 12, keyword) ];
  line "checkpoint in a string" state "'start" [ (0, 6, string) ];
  let copy = mode.copy_state state in
  line "original closes its string" state "left'O No"
    [ (0, 6, string); (6, 7, space); (7, 9, keyword) ];
  line "copy keeps its string open" copy "right" [ (0, 5, string) ];
  line "original stays closed" state "Error" [ (0, 5, keyword) ];
  line "copy closes independently" copy "end'b Time"
    [ (0, 5, string); (5, 6, space); (6, 10, keyword) ];
  line "double-quoted continuation" state "\"open" [ (0, 5, string) ];
  line "hash in continuation" state "\t# comment text"
    [ (0, 1, space); (1, 15, string) ];
  line "double-quoted continuation ends" state "\tEND\"b No"
    [ (0, 1, space); (1, 6, string); (6, 7, space); (7, 9, keyword) ]

let rec metadata : type a. a State.Typed_key.t -> Mode.metadata -> a option =
 fun lookup -> function
  | [] -> None
  | Data.Value (key, value) :: rest -> (
      match State.Typed_key.equal lookup key with
      | Some Refl -> Some value
      | None -> metadata lookup rest)

let language_contract () =
  check (mode.name = "ttcn") "upstream mode name";
  check mode.merge_tokens "default merge behavior";
  let data = Option.get mode.language_data in
  check
    (metadata Mode.comment_tokens data = Some { line = Some "#"; block = None })
    "line comment metadata";
  check (metadata Mode.electric_input data = None) "no electricInput metadata";
  let indent_on_input = Option.get (metadata Mode.indent_on_input data) in
  let state = mode.start_state 2 in
  line "statement before indentation" state "\tLogFile"
    [ (0, 1, space); (1, 8, keyword) ];
  List.iter
    (fun (input, expected) ->
      let input = text input in
      check (indent_on_input input = expected) "indentOnInput brace pattern";
      check
        (mode.indent state input ~unit_width:2 = None)
        "upstream indent callback defaults to null";
      check
        (mode.indent state input ~unit_width:8 = None)
        "upstream indent default is independent of unit width")
    [
      ("{", true);
      (" \t}", true);
      ("\u{00a0}{", true);
      ("\u{2028}}", true);
      ("\u{feff}{", true);
      ("} ", false);
      ("\t[", false);
      ("{{", false);
      ("{\n", false);
      ("x}", false);
      ("", false);
      ("\u{0085}{", false);
      ("\u{200b}}", false);
    ]

let () =
  token_ranges ();
  strings_and_checkpoints ();
  language_contract ()
