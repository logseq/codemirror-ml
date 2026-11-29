open Codemirror_ml_legacy_modes
module Stream = Mode.Stream
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let mode = Coffeescript.coffee_script
let unit_width = 2
let fresh () = mode.start_state unit_width
let text = Mode.text

let style_code = function
  | None -> "_"
  | Some "punctuation" -> "p"
  | Some "operator" -> "o"
  | Some "number" -> "n"
  | Some "property" -> "q"
  | Some "keyword" -> "k"
  | Some "variable" -> "v"
  | Some "atom" -> "a"
  | Some "string" -> "s"
  | Some "string.special" -> "r"
  | Some "comment" -> "c"
  | Some "error" -> "e"
  | Some style -> failwith ("unexpected style " ^ style)

let tokens state line =
  let stream = Stream.create ~tab_size:4 ~indent_unit:unit_width line in
  if Stream.eol stream then mode.blank_line state unit_width;
  let rec scan spans =
    if Stream.eol stream then String.concat " " (List.rev spans)
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = style_code (mode.token stream state) in
      let finish = Stream.pos stream in
      if finish <= start || finish > Mode.Text.length line then
        failwith "invalid token boundary";
      scan ((string_of_int (finish - start) ^ style) :: spans)
  in
  scan []

let expect_tokens label state line expected =
  let actual = tokens state line in
  if actual <> expected then
    failwith (Printf.sprintf "%s expected %S, got %S" label expected actual)

let expect_indents label state expected =
  let probes = [ ""; ")"; "]"; "}"; " )" ] in
  List.iter2
    (fun probe expected ->
      let actual = mode.indent state (text probe) ~unit_width in
      if actual <> Some expected then
        failwith
          (Printf.sprintf "%s indent at %S expected %d, got %s" label probe
             expected
             (Option.fold ~none:"None" ~some:string_of_int actual)))
    probes expected

(* Derived from the pinned CoffeeScript StreamParser. Each word is a UTF-16
   token width followed by its style code. Indents follow the probe order. *)
let fixtures =
  [
    ( "operators and words",
      [
        ( "and or not is isnt in instanceof typeof AND andy $if if$ @ @2 @a \
           @if @NaN",
          "3o 1_ 2o 1_ 3o 1_ 2o 1_ 4o 1_ 2o 1_ 10o 1_ 6o 1_ 3v 1_ 4v 1_ 3v 1_ \
           2k 1v 1_ 1e 1_ 1k 1n 1_ 2q 1_ 3q 1_ 4q",
          [ 2; 0; 0; 0; 2 ] );
        ( "x.and x.or= x.if x.NaN x.and$ y. @c x. # retain property",
          "1v 1p 3o 1_ 1v 1p 3o 1_ 1v 1p 2q 1_ 1v 1p 3a 1_ 1v 1p 3o 1v 1_ 1v \
           1p 1_ 2q 1_ 1v 1p 1_ 17c",
          [ 2; 0; 0; 0; 2 ] );
        ( "while2 unless a; Infinity NaN undefined null true false on off yes \
           no yes$",
          "6q 1_ 6k 1_ 1v 1p 1_ 8a 1_ 3a 1_ 9a 1_ 4a 1_ 4a 1_ 5a 1_ 2a 1_ 3a \
           1_ 3a 1_ 2a 1_ 3a 1v",
          [ 2; 0; 0; 0; 2 ] );
        ( "-> => ++ += + -- -= - ** *= * // /= / == != < <= <> <>= << <<= > >= \
           >> >>= % %= & &= | |= ^ ^= ~ ! ? or= and= ||= &&= ?=",
          "2o 1_ 2o 1_ 2o 1_ 2o 1_ 1o 1_ 2o 1_ 2o 1_ 1o 1_ 2o 1_ 2o 1_ 1o 1_ \
           2r 1_ 4r 1_ 2o 1_ 2o 1_ 1o 1_ 2o 1_ 2o 1_ 3o 1_ 2o 1_ 3o 1_ 1o 1_ \
           2o 1_ 2o 1_ 3o 1_ 1o 1_ 2o 1_ 1o 1_ 2o 1_ 1o 1_ 2o 1_ 1o 1_ 2o 1_ \
           1o 1_ 1o 1_ 1o 1_ 3o 1_ 4o 1_ 1o 2o 1_ 1o 2o 1_ 1o 1p",
          [ 0; 0; 0; 0; 0 ] );
        ( "( )[ ]{ }, : ` = ; . .. ... .... é😀",
          "1p 1_ 1p 1p 1_ 1p 1p 1_ 1p 1p 1_ 1p 1_ 1p 1_ 1p 1_ 1p 1_ 1p 1_ 2p \
           1_ 3p 1_ 3p 1p 1_ 1e 1e 1e",
          [ 0; 0; 0; 0; 0 ] );
      ] );
    ( "number order and boundaries",
      [
        ( "0 01 00 0x 0Xf 0XG -0x1 -09 -0 0e3 9e2 9E2 -8e-3",
          "1n 1_ 1e 1n 1_ 1e 1n 1_ 1e 1v 1_ 3n 1_ 1e 2v 1_ 4n 1_ 1o 1e 1n 1_ \
           2n 1_ 1n 2v 1_ 3n 1_ 1n 2v 1_ 5n",
          [ 0; 0; 0; 0; 0 ] );
        ( ".7 .7e-2 3.2E4 -3.2e+2 1. 1..2 1...3 .1.2 .1-2.3-.4",
          "2n 1_ 5n 1_ 5n 1_ 7n 1_ 2n 1_ 4n 1_ 1n 3p 1n 1_ 4n 1_ 9n",
          [ 0; 0; 0; 0; 0 ] );
        ( "1e 1e- .2e+ .2E- 0e-2 17 1.23-4.01 . -.",
          "1n 1v 1_ 1n 1v 1o 1_ 2n 1v 1o 1_ 2n 1v 1o 1_ 1n 1v 2n 1_ 2n 1_ 9n \
           1_ 1p 1_ 1o 1p",
          [ 0; 0; 0; 0; 0 ] );
      ] );
    ( "comments and strings",
      [
        ("#### doc ### x", "14c", [ 0; 0; 0; 0; 0 ]);
        ("### opener", "10c", [ 0; 0; 0; 0; 0 ]);
        ("still # comment #### after", "19c 7c", [ 0; 0; 0; 0; 0 ]);
        ("# one", "5c", [ 0; 0; 0; 0; 0 ]);
        ("\"a\\\"b\" 'a\\'b' \"\"\"long", "6s 1_ 6s 1_ 7s", [ 0; 0; 0; 0; 0 ]);
        ("if", "2s", [ 0; 0; 0; 0; 0 ]);
        ("with \"double\" quotes\"\"\" then", "23s 1_ 4k", [ 0; 0; 0; 0; 0 ]);
        ("'''one", "6s", [ 0; 0; 0; 0; 0 ]);
        ("", "", [ 0; 0; 0; 0; 0 ]);
        ("class", "5s", [ 0; 0; 0; 0; 0 ]);
        ( "end''' if value then out",
          "6s 1_ 2k 1_ 5v 1_ 4k 1_ 3v",
          [ 0; 0; 0; 0; 0 ] );
        ("'open", "5s", [ 0; 0; 0; 0; 0 ]);
        ("abc", "3s", [ 0; 0; 0; 0; 0 ]);
        ("close' next", "6s 1_ 4v", [ 0; 0; 0; 0; 0 ]);
      ] );
    ( "division, slash lookahead and escapes",
      [
        ("value / divisor", "5v 1_ 1o 1_ 7v", [ 0; 0; 0; 0; 0 ]);
        ("value / divisor / flags", "5v 1_ 11r 1_ 5v", [ 0; 0; 0; 0; 0 ]);
        ("/unfinished", "1o 10v", [ 0; 0; 0; 0; 0 ]);
        ("after", "5v", [ 0; 0; 0; 0; 0 ]);
        ("/a\\/b/gi ///long", "6r 2v 1_ 7r", [ 0; 0; 0; 0; 0 ]);
        ("again", "5v", [ 0; 0; 0; 0; 0 ]);
        ("x /y\u{2028} / z", "1v 1_ 1o 1v 2_ 1o 1_ 1v", [ 0; 0; 0; 0; 0 ]);
        ("x /y\u{2029} / z", "1v 1_ 1o 1v 2_ 1o 1_ 1v", [ 0; 0; 0; 0; 0 ]);
        ("///backslash\\", "13r", [ 0; 0; 0; 0; 0 ]);
        ("", "", [ 0; 0; 0; 0; 0 ]);
        ("here/// x", "7r 1_ 1v", [ 0; 0; 0; 0; 0 ]);
        ("/a\\/", "4r", [ 0; 0; 0; 0; 0 ]);
        ("still/ tail", "6r 1_ 4v", [ 0; 0; 0; 0; 0 ]);
        ("/\\/a", "4r", [ 0; 0; 0; 0; 0 ]);
        ("next", "4v", [ 0; 0; 0; 0; 0 ]);
        ("///a\\z", "6r", [ 0; 0; 0; 0; 0 ]);
        ("next///", "7r", [ 0; 0; 0; 0; 0 ]);
      ] );
    ( "blocks, tabs, alignment and closers",
      [
        ("if a", "2k 1_ 1v", [ 2; 0; 0; 0; 2 ]);
        ("\tloop", "1_ 4k", [ 6; 0; 0; 0; 6 ]);
        ("      value", "6_ 5v", [ 6; 0; 0; 0; 6 ]);
        ("   next", "3e 4v", [ 6; 0; 0; 0; 6 ]);
        ("  else", "2_ 4k", [ 4; 0; 0; 0; 4 ]);
        ("return", "6k", [ 0; 0; 0; 0; 0 ]);
        ("x ->", "1v 1_ 2o", [ 2; 0; 0; 0; 2 ]);
        ("  f(", "2_ 1v 1p", [ 4; 2; 4; 4; 4 ]);
        ("", "", [ 4; 2; 4; 4; 4 ]);
        ("    y", "4_ 1v", [ 4; 2; 4; 4; 4 ]);
        ("    g(x,", "4_ 1v 1p 1v 1p", [ 6; 5; 6; 6; 6 ]);
        ("      z", "6_ 1v", [ 6; 5; 6; 6; 6 ]);
        ("   ])", "3_ 1p 1p", [ 2; 0; 0; 0; 2 ]);
        ("end", "3v", [ 0; 0; 0; 0; 0 ]);
        ("\tf(a,", "1_ 1v 1p 1v 1p", [ 6; 5; 6; 6; 6 ]);
        ("  {b:", "2_ 1p 1v 1p", [ 3; 3; 3; 2; 3 ]);
        ("c}", "1v 1p", [ 0; 0; 0; 0; 0 ]);
        ("])", "1p 1p", [ 0; 0; 0; 0; 0 ]);
        ("if a then value", "2k 1_ 1v 1_ 4k 1_ 5v", [ 0; 0; 0; 0; 0 ]);
        ("  return a # after", "2_ 6k 1_ 1v 1_ 7c", [ 0; 0; 0; 0; 0 ]);
        ("x => ", "1v 1_ 2o 1_", [ 0; 0; 0; 0; 0 ]);
        ("x =>", "1v 1_ 2o", [ 2; 0; 0; 0; 2 ]);
        ("  for x in xs", "2_ 3k 1_ 1v 1_ 2o 1_ 2v", [ 4; 0; 0; 0; 4 ]);
        ("", "", [ 4; 0; 0; 0; 4 ]);
        ("x", "1v", [ 0; 0; 0; 0; 0 ]);
        ("if$ z", "2k 1v 1_ 1v", [ 2; 0; 0; 0; 2 ]);
        (" x", "1e 1v", [ 2; 0; 0; 0; 2 ]);
      ] );
    ( "pending alignment and suspended state",
      [
        ("fn([", "2v 1p 1p", [ 2; 2; 2; 2; 2 ]);
        ("  n, {", "2_ 1v 1p 1_ 1p", [ 2; 2; 2; 2; 2 ]);
        ("a: ### comment", "1v 1p 1_ 11c", [ 0; 0; 0; 0; 0 ]);
        ("### a, b", "3c 1_ 1v 1p 1_ 1v", [ 2; 2; 2; 2; 2 ]);
        ("class", "5k", [ 2; 0; 2; 2; 2 ]);
        ("c })", "1v 1_ 1p 1p", [ 0; 0; 0; 0; 0 ]);
        ("]", "1p", [ 0; 0; 0; 0; 0 ]);
        ("f(\u{a0}x", "1v 1p 1_ 1v", [ 2; 1; 2; 2; 2 ]);
        (" [if z", "1_ 1p 2k 1_ 1v", [ 2; 2; 1; 2; 2 ]);
        ("   else", "3_ 4k", [ 6; 2; 1; 2; 6 ]);
        ("  ]", "2_ 1p", [ 0; 0; 0; 0; 0 ]);
        (")", "1p", [ 0; 0; 0; 0; 0 ]);
        ("return foo(", "6k 1_ 3v 1p", [ 2; 0; 2; 2; 2 ]);
        (")", "1p", [ 0; 0; 0; 0; 0 ]);
      ] );
  ]

let tokenization_and_indentation () =
  List.iter
    (fun (label, lines) ->
      let state = fresh () in
      List.iter
        (fun (line, spans, indents) ->
          let label = Printf.sprintf "%s on %S" label line in
          expect_tokens label state (text line) spans;
          expect_indents label state indents)
        lines)
    fixtures;
  let lone_surrogates =
    Result.get_ok (Mode.Text.of_code_units [| 0xd800; 0x23; 0xdc00 |])
  in
  expect_tokens "lone surrogates" (fresh ()) lone_surrogates "1e 2c"

let copying () =
  let parent = fresh () in
  let stream =
    Stream.create ~tab_size:4 ~indent_unit:unit_width (text "call(x")
  in
  let step state expected =
    Stream.set_start stream (Stream.pos stream);
    if mode.token stream state <> Some expected then failwith "copy token style"
  in
  step parent "variable";
  step parent "punctuation";
  let copy = mode.copy_state parent in
  expect_indents "pending alignment" parent [ 2; 0; 2; 2; 2 ];
  step copy "variable";
  expect_indents "shared alignment in copy" copy [ 5; 4; 5; 5; 5 ];
  expect_indents "shared alignment in parent" parent [ 5; 4; 5; 5; 5 ];
  expect_tokens "close copy scope" copy (text ")") "1p";
  expect_indents "copy scope pointer" copy [ 0; 0; 0; 0; 0 ];
  expect_indents "parent scope pointer" parent [ 5; 4; 5; 5; 5 ];
  let parent = fresh () in
  expect_tokens "enter Coffee block" parent (text "if x") "2k 1_ 1v";
  expect_tokens "open continued string" parent (text "  \"start") "2_ 6s";
  let copy = mode.copy_state parent in
  expect_tokens "keyword as string" copy (text "if") "2s";
  expect_tokens "close copy string" copy (text "end\" tail") "4s 1_ 4v";
  expect_indents "copy returns to base" copy [ 4; 0; 0; 0; 4 ];
  expect_tokens "parent still in string" parent (text "plain") "5s";
  expect_indents "parent string" parent [ 0; 0; 0; 0; 0 ]

let metadata () =
  let check_comment : type a. a Key.t -> a -> unit =
   fun key value ->
    match Key.equal key Mode.comment_tokens with
    | Some Key.Refl ->
        if value.line <> Some "#" || value.block <> None then
          failwith "unexpected CoffeeScript comment markers"
    | None -> failwith "unexpected CoffeeScript language data key"
  in
  if mode.name <> "coffeescript" || not mode.merge_tokens then
    failwith "unexpected CoffeeScript parser defaults";
  match mode.language_data with
  | Some [ Data.Value (key, value) ] -> check_comment key value
  | _ -> failwith "unexpected CoffeeScript language data"

let () =
  tokenization_and_indentation ();
  copying ();
  metadata ()
