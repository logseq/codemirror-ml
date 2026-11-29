(* Traces derived from Legacy Modes 6.5.5 and StringStream 6.0.0.
   Every position is the exclusive UTF-16 end offset of one tokenizer call. *)

module Legacy = Codemirror_ml_legacy_modes
module Mode = Legacy.Mode
module Stream = Mode.Stream

let mode = Legacy.Mirc.mirc

let trace state text =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 text in
  let rec tokens acc =
    if Stream.eol stream then String.concat " " (List.rev acc)
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = mode.token stream state in
      let stop = Stream.pos stream in
      if start >= stop then failwith "mIRC token made no progress";
      let item =
        match style with
        | None -> string_of_int stop
        | Some style -> Printf.sprintf "%d:%s" stop style
      in
      tokens (item :: acc)
  in
  tokens []

let check state (input, expected) =
  let actual = trace state (Mode.text input) in
  if actual <> expected then
    failwith
      (Printf.sprintf "%S\nExpected: %s\nActual:   %s" input expected actual)

let mirc_cases =
  [
    ( "ALIas Kick KICk $ACTive $tester(foo;bar) ; comment",
      "5:keyword 6 10:keyword 11 15:keyword 16 23:keyword 24 31:builtin 32 35 \
       39 40 41 50:comment" );
    ( "$notKnown (a; b) $abs(a; b) rest",
      "9:builtin 10 11 12 13 14 15 16 17 21:keyword 22 23 32:comment" );
    ( "%var(a; b) %other,more %c{d}!@ (a; b)",
      "4:string 5 6 7 8 9 10 11 17:string 18 22 23 30:string 31 32 33 34 35 36 \
       37" );
    ( "$? $! $$ $& $+ $lower $custom.foo:bar(abc) \\u $",
      "1:builtin 2:operator 3 4:builtin 5:operator 6 8:keyword 9 10:builtin \
       11:operator 12 13:builtin 14:operator 15 21:keyword 22 37:builtin 38 41 \
       42 43 45:number 46 47:builtin" );
    ( "if(a; b) AND(a; b) (x)) [braces] var}rest -!%& 12test.",
      "2:keyword 3 4 54:comment" );
    ( "12test. 5_foo \\A -!%& [braces] var}rest :thing eQ",
      "7:number 8 13:number 14 16:number 17 21:operator 22 23 29 30 31 39 40 \
       46 47 49:keyword" );
    ("\\A \\\\Z \\😀 \\", "2:number 3 6:number 7 9:number 10 11 12:number");
    ("/* comment", "10:comment");
    ( "  still */ / * */ echo \"quote\" \"\"",
      "2 10:comment 11 12:operator 13 14:operator 15 17:operator 18 22:keyword \
       23 24:keyword 29 30:keyword 31 33:keyword" );
    ("; ( ( directives ) ) ; echo foo", "22:meta 23 27:keyword 28 31");
    ("; (( hidden", "11:meta");
    ("\t hi) ) ); not closed", "2 21:meta");
    ("   ) ); after", "3 7:meta 8 13");
    ( "$custom(; (( extra )) ; inner) ; trailing",
      "7:builtin 8 23:meta 24 29 30 31 41:comment" );
    ("/* ends in star*", "16:comment");
    ("/ still comment", "15:comment");
    ("*/ 23", "2:comment 3 5:number");
    ("; // line comment", "17:comment");
    ("x foo %a﻿b", "1 2 5 6 8:string 9 10");
  ]

let () =
  assert (mode.name = "mirc" && mode.merge_tokens && mode.language_data = None);
  let state = mode.start_state 2 in
  assert (mode.indent state Mode.Text.empty ~unit_width:2 = None);
  List.iter (check state) mirc_cases;

  let state = mode.start_state 2 in
  check state ("$something", "10:builtin");
  let saved = mode.copy_state state in
  check state ("/*", "2:comment");
  check saved ("(one; two)", "1 4 5 6 9 10");
  check state ("open", "4:comment");
  let saved = mode.copy_state state in
  check state ("*/", "2:comment");
  check saved ("echo", "4:comment");

  let state = mode.start_state 2 in
  check state ("; ((", "4:meta");
  let saved = mode.copy_state state in
  check state (")); echo", "3:meta 4 8:keyword");
  check saved ("echo", "4:meta");

  (* A backslash only consumes one UTF-16 unit, including a lone surrogate. *)
  let raw =
    Result.get_ok (Mode.Text.of_code_units [| 92; 0xd800; 0xdfff; 32; 49 |])
  in
  assert (trace (mode.start_state 2) raw = "2:number 3 4 5:number")
