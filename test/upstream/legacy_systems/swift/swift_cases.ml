module Mode = Codemirror_ml_legacy_modes.Mode
module Stream = Mode.Stream
module Text = Stream.Text
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let swift = Codemirror_ml_legacy_modes.Swift.swift
let text = Mode.text
let lone unit = Result.get_ok (Text.of_code_units [| unit |])

(* Each marker records the UTF-16 end position followed by the raw style. *)
let style_code = function
  | None -> '-'
  | Some "keyword" -> 'k'
  | Some "def" -> 'd'
  | Some "variable" -> 'v'
  | Some "atom" -> 'a'
  | Some "type" -> 't'
  | Some "number" -> 'n'
  | Some "comment" -> 'c'
  | Some "builtin" -> 'b'
  | Some "attribute" -> '@'
  | Some "property" -> 'p'
  | Some "operator" -> 'o'
  | Some "punctuation" -> 'u'
  | Some "string" -> 's'
  | Some style -> failwith ("Unexpected Swift style " ^ style)

let check condition message = if not condition then failwith message

let check_line ?override_indent state input expected =
  let stream =
    Stream.create ?override_indent ~tab_size:4 ~indent_unit:2 input
  in
  let trace = Buffer.create 64 in
  if Stream.eol stream then swift.blank_line state 2;
  while not (Stream.eol stream) do
    let start = Stream.pos stream in
    Stream.set_start stream start;
    let code = style_code (swift.token stream state) in
    let stop = Stream.pos stream in
    check
      (stop > start && stop <= Stream.Text.length input)
      "Invalid Swift token span";
    if Buffer.length trace > 0 then Buffer.add_char trace ' ';
    Printf.bprintf trace "%d%c" stop code
  done;
  let actual = Buffer.contents trace in
  if actual <> expected then
    failwith (Printf.sprintf "Expected Swift tokens %S; got %S" expected actual)

let check_lines name lines =
  let state = swift.start_state 2 in
  List.iteri
    (fun i (input, expected) ->
      try check_line state input expected
      with Failure message ->
        failwith (Printf.sprintf "Swift %s line %d: %s" name (i + 1) message))
    lines

(* Traces from Legacy Modes 6.5.5 and Streamparser 6.0.0. *)
let lexing () =
  check_lines "identifiers"
    [
      ( text "let /* before */ example = Array<Int>.init($42, nil, _)",
        "3k 4- 16c 17- 24d 25- 26o 27- 32t 33o 36t 37o 42p 43u 46v 47u 48- 51a \
         52u 53- 54a 55u" );
      ( Text.concat
          [
            text "func \u{1f680}";
            lone 0xd800;
            text "\u{00a0}\u{2028}name_42() {}";
          ],
        "4k 5- 6- 7- 8- 10- 17d 18u 19u 20- 21u 22u" );
      (text "var // across", "3k 4- 13c");
      (text "", "");
      ( text "  binding let Int after for value let self other",
        "2- 9d 10- 13k 14- 17t 18- 23v 24- 27k 28- 33d 34- 37k 38- 42a 43- 48v"
      );
      ( text
          "let `let` `Int` `x` `open `` `$7` $12extra x$3 constructor \
           hasOwnProperty __proto__",
        "3k 4- 9d 10- 15v 16- 19v 20- 21- 25k 26- 27- 28- 29- 30- 32v 33- 34- \
         37v 42v 43- 46v 47- 58v 59- 73v 74- 83v" );
      ( text
          "let unowned(safe) unowned(unsafe) Self AnyObject actor Worker async \
           await",
        "3k 4- 11k 12u 16v 17u 18- 25k 26u 32v 33u 34- 38k 39- 48k 49- 54k 55- \
         61d 62- 67k 68- 73k" );
    ];
  check_lines "prefixes"
    [
      ( text
          "#if #Preview42 #_a # $ @available @`class` @$9 @`unclosed @2 .value \
           .`let` .$7 .1",
        "3b 4- 12b 14n 15- 16- 18v 19- 20- 21- 22- 23- 33@ 34- 42@ 43- 46@ 47- \
         48- 49- 57v 58- 59- 60n 61- 67p 68- 74p 75- 78p 79- 80u 81n" );
      ( text
          "-0b01_10 0b2 0o71_ -0o3 0o8 -0xA_B.Fp-1_ 0x9.8P1 0x9.8 0xF 0xQ \
           0x1P+5",
        "8n 9- 10n 12v 13- 18n 19- 23n 24- 25n 27v 28- 40n 41- 48n 49- 52n 53u \
         54n 55- 58n 59- 60n 62v 63- 66n 67v 68o 69n" );
      ( text "01_2.3_4e-5_6 12E+9 1. .1 -1.5 4e 3e- 3_ 1_2_3 ٠",
        "13n 14- 16n 17v 18o 19n 20- 21n 22u 23- 24u 25n 26- 30n 31- 32n 33v \
         34- 35n 36v 37o 38- 40n 41- 46n 47- 48-" );
      ( text "+-/* outer /* inner */ mid */ + - / * % = | & < > ~ ^ ? !",
        "1o 2o 22c 29c 30- 31o 32- 33o 34- 35o 36- 37o 38- 39o 40- 41o 42- 43o \
         44- 45o 46- 47o 48- 49o 50- 51o 52- 53o 54- 55o 56- 57o" );
      ( text ":..;..,..(..)..{..}..[..].. ... .. . :;,.(){}[]",
        "3u 6u 9u 12u 15u 18u 21u 24u 27u 28- 31u 32- 33u 34u 35- 36u 37- 38u \
         39u 40u 41u 42u 43u 44u 45u 46u 47u" );
      ( Text.append (text "x // all including // /* \" ") (lone 0xdc00),
        "1v 2- 28c" );
    ];
  check_lines "comments"
    [
      (text "let /* one /* two", "3k 4- 17c");
      (text " /* three", "9c");
      (text "", "");
      (text "   */ two */ one */ name", "5c 12c 19c 20- 24d");
      (text "/*/**/*/tail", "6c 8c 12v");
    ];
  check_lines "strings"
    [
      ( text
          "\"one \\\\\" 'two \\' z' \"with \\\\(ignored) and \\(call((a), \
           \"inner \\(b)\"))!\" tail",
        "8s 9- 19s 20- 44s 48v 49u 50u 51v 52u 53u 54- 63s 64v 66s 67u 70s 71- \
         75v" );
      (text "\"open \\(first( ...", "8s 13v 14u 15- 18u");
      (text "", "");
      (text "  arg))rest\" tail", "2- 5v 6u 12s 13- 17v");
      ( text "'open \\(x(.. ).. y)rest' rest",
        "8s 9v 12u 13- 16u 17- 18v 24s 25- 29v" );
      (text "\"unterminated", "13s");
      (text "var fresh = 'unterminated", "3k 4- 9d 10- 11o 12- 25s");
      (text "last = \"\"\"", "4v 5- 6o 7- 10s");
      (Text.append (text "  \u{1f9ea}") (lone 0xdc00), "5s");
      ( text "  \\( /* interp comment */ some(3)) end",
        "4s 5- 25c 26- 30v 31u 32n 33u 38s" );
      (text "  \\", "3s");
      (text "\"\"\" after", "3s 4- 9v");
      (text "\"\" \"\"\"\" \"\"\"\"\" end", "2s 3- 11s 13s 14- 17v");
    ]

let check_indent state (continuation, closing) =
  List.iter
    (fun (input, expected) ->
      let actual = swift.indent state (text input) ~unit_width:3 in
      check (actual = Some expected)
        (Printf.sprintf "Expected Swift indent %d before %S" expected input))
    [ ("x", continuation); ("]", closing); (" ]", continuation) ]

let indentation () =
  let state = swift.start_state 2 in
  check_indent state (0, 0);
  List.iter
    (fun (input, override_indent, trace, expected) ->
      check_line ?override_indent state (text input) trace;
      check_indent state expected)
    [
      ("\tlet xs = [a,", None, "1- 4k 5- 7d 8- 9o 10- 11u 12v 13u", (14, 13));
      ("\t  call( // trailing", None, "3- 7v 8u 9- 20c", (9, 6));
      ("  )", None, "2- 3u", (14, 13));
      ("  ]", None, "2- 3u", (0, 0));
      (" {\u{00a0}/* comment", None, "1- 2u 3- 13c", (4, 1));
      ("", None, "", (4, 1));
      (" */", None, "3c", (4, 1));
      ("  [\u{00a0}]", None, "2- 3u 4- 5u", (4, 1));
      ("  (.. ", None, "2- 5u 6-", (5, 2));
      ("  ].. ", None, "2- 5u 6-", (4, 1));
      ("}", None, "1u", (0, 0));
      ("  [", Some 10, "2- 3u", (13, 10));
      ("  }", None, "2- 3u", (0, 0));
    ]

let copy_state () =
  let state = swift.start_state 2 in
  check_line state (text "\"\\(") "3s";
  let copy = swift.copy_state state in
  check_line state (text "(") "1u";
  check_indent state (3, 0);
  check_line copy (text ")tail\"") "1u 5v 6s";
  check_indent copy (0, 0);
  check_line state (text ")tail\"") "6s";
  check_indent state (3, 0);
  let state = swift.start_state 2 in
  check_line state (text "let [ /* outer /* inner") "3k 4- 5u 6- 23c";
  let copy = swift.copy_state state in
  check_line state (text "*/ still */ done ]") "2c 11c 12- 16v 17- 18u";
  check_indent state (0, 0);
  check_line copy (text "still /* another */ nested") "19c 26c";
  check_indent copy (3, 0);
  check_line copy (text "*/ still */ later ]") "2c 11c 12- 17v 18- 19u";
  check_indent copy (0, 0)

let metadata () =
  check
    (swift.name = "swift" && swift.merge_tokens)
    "Swift parser configuration";
  let data = Option.get swift.language_data in
  let get (type a) (key : a Key.t) =
    let find (Data.Value (candidate, value)) : a option =
      match Key.equal candidate key with
      | Some Key.Refl -> Some value
      | None -> None
    in
    List.find_map find data
  in
  let comments : Mode.comment_tokens =
    { line = Some "//"; block = Some { open_ = "/*"; close = "*/" } }
  in
  check (get Mode.comment_tokens = Some comments) "Swift comment delimiters";
  check
    (get Mode.close_brackets = Some [ "("; "["; "{"; "'"; "\""; "\x60" ])
    "Swift auto-closing pairs";
  check (get Mode.electric_input = None) "Swift leaves electricInput unset";
  let indent_on_input = Option.get (get Mode.indent_on_input) in
  List.iter
    (fun (input, expected) ->
      check
        (indent_on_input (text input) = expected)
        (Printf.sprintf "Swift indentOnInput for %S" input))
    [
      (")", true);
      ("}", true);
      ("]", true);
      (" \t]", true);
      ("\u{00a0}\u{feff}\u{2028})", true);
      ("", false);
      (" ", false);
      ("[", false);
      ("x]", false);
      ("] ", false);
      ("]\n", false);
      ("})", false);
      ("\u{0085}]", false);
    ]

let () =
  lexing ();
  indentation ();
  copy_state ();
  metadata ()
