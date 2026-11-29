open Codemirror_ml_legacy_modes
module Stream = Mode.Stream
module Text = Mode.Text
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let mode = Groovy.groovy
let check message ok = if not ok then failwith message
let text = Mode.text

let style_code = function
  | None -> '-'
  | Some "number" -> 'n'
  | Some "operator" -> 'o'
  | Some "keyword" -> 'k'
  | Some "atom" -> 'a'
  | Some "variable" -> 'v'
  | Some "property" -> 'p'
  | Some "meta" -> 'm'
  | Some "string" -> 's'
  | Some "comment" -> 'c'
  | Some style -> failwith ("Unexpected Groovy style " ^ style)

let stream = Stream.create ~tab_size:4 ~indent_unit:2

let tokenize state stream =
  let rec scan acc =
    if Stream.eol stream then String.concat " " (List.rev acc)
    else
      let from = Stream.pos stream in
      Stream.set_start stream from;
      let style = mode.token stream state in
      let stop = Stream.pos stream in
      check "Groovy token must advance" (stop > from);
      scan (Printf.sprintf "%d%c" stop (style_code style) :: acc)
  in
  scan []

let without_leading_space line =
  let cursor = stream line in
  ignore (Stream.eat_space cursor);
  let start = Stream.pos cursor in
  Text.sub line start (Text.length line - start)

let check_tokens name expected actual =
  if expected <> actual then
    failwith
      (Printf.sprintf "%s\nExpected %s\nActual   %s" name expected actual)

(* End offsets and raw token styles from the pinned Groovy mode running on
   @codemirror/language 6.13.1 StringStream. *)
let cases =
  [
    ( "classification",
      [
        ( "package demo; @com.acme.Annotation() @.Tail @42",
          Some 0,
          "7k 8- 12v 13- 14- 34m 35- 36- 37- 43m 44- 47m" );
        ( "def x = [yes: true, no: false, nil: null, self: this]",
          Some 0,
          "3k 4- 5v 6- 7o 8- 9- 13p 14- 18a 19- 20- 23p 24- 29a 30- 31- 35p \
           36- 40a 41- 42- 47p 48- 52a 53-" );
        ( "obj.return.if: next; constructor toString __proto__ \
           propertyIsEnumerable",
          Some 0,
          "3v 4- 10p 11- 13p 14- 15- 19v 20- 21- 32v 33- 41v 42- 51v 52- 72v" );
        ( "foo:bar default: x; if: y; @$foo.Bar",
          Some 0,
          "4p 7v 8- 16p 17- 18v 19- 20- 23p 24- 25v 26- 27- 36m" );
        ( "return break continue def trait interface enum abstract threadsafe in",
          Some 0,
          "6k 7- 12k 13- 21k 22- 25k 26- 31k 32- 41k 42- 46k 47- 55k 56- 66k \
           67- 69k" );
        ( "abc123 $abc _X Ka é_2 😀a",
          Some 2,
          "6v 7- 11v 12- 14v 15- 17v 18- 21v 22- 23v 25v" );
        ("\t\u{feff}a\u{a0}b\u{2028}c", Some 2, "2- 3v 4- 5v 6- 7v");
        ( "123 0xff 0b101 1.2.3 1e-3 0.E+2 9eE+-11 .5",
          Some 2,
          "3n 4- 8n 9- 14n 15- 20n 21- 23n 24o 25n 26- 29n 30o 31n 32- 35n 37o \
           39n 40- 41- 42n" );
        ( "++= !~? <>/& / 2; a/=3; ?!~= ... : []()",
          Some 2,
          "3o 4- 6o 7o 8- 10o 14s 15- 16n 17- 18- 19v 21o 22n 23- 24- 25o 28o \
           29- 30- 31- 32- 33- 34- 35- 36- 37- 38- 39-" );
      ] );
    ( "comment and slash context",
      [
        ("/* a **", Some 0, "7c");
        ("/ still inside", None, "14c");
        ("", None, "");
        ( "*/ return /a\\/b/; x / y // trailing",
          None,
          "2c 3- 9k 10- 16s 17- 18- 19v 20- 21o 22- 23v 24- 35c" );
        ("return // trailing", Some 0, "6k 7- 18c");
        ("/ leading /", Some 0, "11s");
        ("x = /open", Some 0, "1v 2- 3o 4- 9s");
        ( "next; x = /a$foo/; @q / 2",
          Some 0,
          "4v 5- 6- 7v 8- 9o 10- 17s 18- 19- 21m 22- 23o 24- 25n" );
        ( "x.= /a/; x./b/; x ? /c/ : /d/",
          Some 0,
          "1v 2- 3o 4- 7s 8- 9- 10v 11- 14s 15- 16- 17v 18- 19o 20- 23s 24- \
           25- 26- 29s" );
        ( "/* adjacent */ foo: /e/; x)} / f",
          Some 0,
          "14c 15- 19p 20- 23s 24- 25- 26v 27- 28- 29- 30o 31- 32v" );
      ] );
    ( "strings and interpolation",
      [
        ( "\"\" '' \"end\\\"quotes\" '$abc' / ${plain}",
          Some 0,
          "2s 3- 5s 6- 19s 20- 26s 27- 28o 29- 30v 31- 36v 37-" );
        ( "def x = \"$user.name ${[x:{y -> \"inner $y\"}]}.z \\$escaped\"",
          Some 0,
          "3k 4- 5v 6- 7o 8- 10s 15v 19v 20- 22s 23- 25p 26- 27v 28- 30- 31- \
           39s 40v 41s 42- 43- 57s" );
        ( "def y = \"$a..b $a. $a.$field $_x $9 $ $K\"",
          Some 0,
          "3k 4- 5v 6- 7o 8- 10s 12v 14- 15- 18v 19- 22v 28v 29- 30s 32v 33- \
           34s 35v 36- 41s" );
        ("x = \"ordinary", Some 0, "1v 2- 3o 4- 13s");
        ( "x = \"\"\"triple \"\" payload ${ { outer",
          Some 0,
          "1v 2- 3o 4- 27s 28- 29- 30- 35v" );
        ("    inner }", Some 29, "4- 9v 10- 11-");
        ("  } after $foo.bar", Some 0, "2- 11s 15v 18v");
        ("", None, "");
        ("  \"\"\"; x", None, "2- 5s 6- 7- 8v");
        ("y = '''one '' ${ordinary}", Some 0, "1v 2- 3o 4- 25s");
        ("two \\''' end '''; z", None, "16s 17- 18- 19v");
        ("w = \"${ first", Some 0, "1v 2- 3o 4- 7s 8- 13v");
        ("", Some 0, "");
        ("} after\" z", Some 0, "8s 9- 10v");
        ("\"$name.", Some 0, "2s 7v");
        (".field suffix\"", None, "2- 6v 7- 14s");
        ("\".${ x /*c*/ }tail\"", Some 0, "4s 5- 6v 7- 12c 13- 19s");
      ] );
    ( "indentation and statement boundaries",
      [
        ("if (ok)", Some 0, "2k 3- 4- 6v 7-");
        ("  if (x) {", Some 0, "2- 4k 5- 6- 7v 8- 9- 10-");
        ("    a(); b:", Some 4, "4- 5v 6- 7- 8- 9- 11p");
        ("      next", Some 6, "6- 10v");
        ("  }", Some 2, "2- 3-");
        ("}", Some 0, "1-");
        ("def table = [first,", Some 0, "3k 4- 9v 10- 11o 12- 13- 18v 19-");
        ("             second,", Some 13, "13- 19v 20-");
        ("]", Some 12, "1-");
        ("def fun = {x ->", Some 0, "3k 4- 7v 8- 9o 10- 11- 12v 13- 15-");
        ("    x +", Some 2, "4- 5v 6- 7o");
        ("      y", Some 6, "6- 7v");
        ("}", Some 0, "1-");
        ("\tfoo(a,", Some 0, "1- 4v 5- 6v 7-");
        ("\t    b)", Some 8, "5- 6v 7-");
        ("\tbar(", Some 0, "1- 4v 5-");
        ("\t\tx,", Some 6, "2- 3v 4-");
        ("\t)", Some 4, "1- 2-");
        ("[a /* c */", Some 0, "1- 2v 3- 10c");
        ("  b]", Some 1, "2- 3v 4-");
        ("foo( ] )", Some 0, "3v 4- 5- 6- 7- 8-");
        ("a return", Some 0, "1v 2- 8k");
        ("  /step/", Some 0, "2- 8s");
      ] );
  ]

let oracle_cases () =
  List.iter
    (fun (name, lines) ->
      let state = mode.start_state 2 in
      List.iter
        (fun (line, expected_indent, expected_tokens) ->
          let input = text line in
          let label = Printf.sprintf "%s, line %S" name line in
          check (label ^ " indentation")
            (mode.indent state (without_leading_space input) ~unit_width:2
            = expected_indent);
          if Text.length input = 0 then mode.blank_line state 2;
          check_tokens label expected_tokens (tokenize state (stream input)))
        lines)
    cases;
  let surrogate_text =
    Result.get_ok (Text.of_code_units [| 0xd800; 0x69; 0x66; 0x20; 0xdfff |])
  in
  check_tokens "Unpaired surrogates" "3v 4- 5v"
    (tokenize (mode.start_state 2) (stream surrogate_text));
  check "Indent starts with the start width and adds the query width"
    (mode.indent (mode.start_state 3) Text.empty ~unit_width:8 = Some 5)

let checkpoints () =
  let read ?(from = 0) state line =
    let input = stream (text line) in
    Stream.set_pos input from;
    tokenize state input
  in
  let fork prefix =
    let state = mode.start_state 2 in
    ignore (read state prefix);
    (state, mode.copy_state state)
  in
  (* Forks use StreamLanguage 6.13.1's default copyState with the pinned mode. *)
  let state, copy = fork "x = \"${ { nested" in
  check_tokens "Original exits interpolation" "1- 2- 7s" (read state "} }old\"");
  check_tokens "Copy still has the interpolation scanner with decremented depth"
    "1- 2- 3- 6k 7s" (read copy "} }new\"");
  let state, copy = fork "x = \"${value" in
  check_tokens "Original opens a nested brace" "1-" (read state "{");
  check_tokens "Copy sees the incremented depth" "1- 2- 8k 9s"
    (read copy "} return\"");
  let indent state = mode.indent state (text "arg") ~unit_width:2 in
  let state, copy = fork "foo(" in
  check "Pending alignment before either branch advances" (indent copy = Some 2);
  ignore (read ~from:4 state "foo(x");
  check "Original resolves alignment inline" (indent state = Some 4);
  check "Copy observes the inline alignment" (indent copy = Some 4);
  let state, copy = fork "foo(" in
  ignore (read state "x");
  ignore (read ~from:4 copy "foo(x");
  check "Following-line alignment prevents inline alignment in the copy"
    (indent copy = Some 2);
  let state, copy = fork "def f = {x" in
  check "Opening brace is aligned before the arrow" (indent copy = Some 9);
  ignore (read ~from:10 state "def f = {x ->");
  check "Closure arrow resets alignment in the copy" (indent copy = Some 2)

let metadata () =
  check "Mode name" (mode.name = "groovy");
  check "Default token merging" mode.merge_tokens;
  let values = Option.get mode.language_data in
  let find (type a) (key : a Key.t) : a option =
    List.find_map
      (fun (Data.Value (other, value)) : a option ->
        match Key.equal key other with
        | Some Key.Refl -> Some value
        | None -> None)
      values
  in
  check "Comment delimiters"
    (find Mode.comment_tokens
    = Some { line = Some "//"; block = Some { open_ = "/*"; close = "*/" } });
  check "Bracket metadata"
    (find Mode.close_brackets
    = Some [ "("; "["; "{"; "'"; "\""; "'''"; "\"\"\"" ]);
  check "No separate electric input metadata" (find Mode.electric_input = None);
  let trigger = Option.get (find Mode.indent_on_input) in
  List.iter
    (fun (input, expected) ->
      check
        ("Indent-on-input trigger for " ^ input)
        (trigger (text input) = expected))
    [
      ("{", true);
      ("}", true);
      (" \t}", true);
      ("\u{feff}{", true);
      ("\u{2028}{", true);
      ("", false);
      ("{}", false);
      ("{ ", false);
      ("{\n", false);
      (" x}", false);
      ("\u{85}{", false);
      ("\u{180e}}", false);
    ]

let () =
  oracle_cases ();
  checkpoints ();
  metadata ()
