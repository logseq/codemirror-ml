(* Token spans and indentation derived from the pinned CodeMirror npm modules. *)
open Codemirror_ml_legacy_modes
module Stream = Mode.Stream
module Parser = Mode.Parser
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let short = function
  | None -> "_"
  | Some "type" -> "t"
  | Some "keyword" -> "k"
  | Some "variable" -> "v"
  | Some "def" -> "d"
  | Some "number" -> "n"
  | Some "atom" -> "a"
  | Some "operator" -> "o"
  | Some "meta" -> "m"
  | Some "string" -> "s"
  | Some "comment" -> "c"
  | Some "builtin" -> "b"
  | Some "character" -> "h"
  | Some "string.special" -> "ss"
  | Some "variableName.special" -> "vs"
  | Some other -> other

let check_line ?(from = 0) mode state (line, probes, expected) =
  List.iter
    (fun (after, expected) ->
      let actual = mode.Parser.indent state (Mode.text after) ~unit_width:2 in
      if actual <> expected then
        let display = function None -> "None" | Some n -> string_of_int n in
        failwith
          (Printf.sprintf "%s: indentation of %S before %S is %s, expected %s"
             mode.name after line (display actual) (display expected)))
    probes;
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 (Mode.text line) in
  Stream.set_pos stream from;
  let rec scan stalled acc =
    if Stream.eol stream then List.rev acc
    else
      let from = Stream.pos stream in
      Stream.set_start stream from;
      let style = mode.Parser.token stream state in
      let to_ = Stream.pos stream in
      if from = to_ then (
        if stalled = 9 then failwith (mode.name ^ ": stalled tokenizer");
        scan (stalled + 1) acc)
      else scan 0 (Printf.sprintf "%d:%s" to_ (short style) :: acc)
  in
  let actual = String.concat " " (scan 0 []) in
  if actual <> expected then
    failwith
      (Printf.sprintf "%s: spans for %S\nexpected %s\nactual   %s" mode.name
         line expected actual)

let check mode lines =
  List.iter (check_line mode (mode.Parser.start_state 2)) lines

let rec lookup : type a. a Key.t -> Mode.metadata -> a option =
 fun wanted -> function
  | [] -> None
  | Data.Value (key, value) :: rest -> (
      match Key.equal key wanted with
      | Some Key.Refl -> Some value
      | None -> lookup wanted rest)

let completion_signature words =
  let extend hash code = ((hash * 31) + code) land 0x3fffffff in
  let add hash word =
    let result = ref hash in
    String.iter (fun ch -> result := extend !result (Char.code ch)) word;
    extend !result 256
  in
  (List.length words, List.fold_left add 0 words)

let check_data mode name completion triple_brackets electric =
  let data = Option.get mode.Parser.language_data in
  let test ok subject = if not ok then failwith (name ^ ": " ^ subject) in
  test (mode.name = name) "name";
  test
    (lookup Mode.comment_tokens data
    = Some
        {
          Mode.line = Some "//";
          block = Some { Mode.open_ = "/*"; close = "*/" };
        })
    "comment tokens";
  test
    (Option.map completion_signature (lookup Mode.autocomplete data)
    = completion)
    "completion entries/order";
  let brackets =
    if triple_brackets then Some [ "("; "["; "{"; "'"; "\""; "\"\"\"" ]
    else None
  in
  test (lookup Mode.close_brackets data = brackets) "close brackets";
  test (lookup Mode.electric_input data = None) "electric input field";
  let indent_on_input = Option.get (lookup Mode.indent_on_input data) in
  List.iter
    (fun (input, expected) ->
      test
        (indent_on_input (Mode.text input) = expected)
        ("indentOnInput for " ^ input))
    electric

let check_copy mode seed branch original =
  let state = mode.Parser.start_state 2 in
  List.iter (check_line mode state) seed;
  let snapshot = mode.copy_state state in
  List.iter (check_line mode snapshot) branch;
  List.iter (check_line mode state) original

let check_shared_state () =
  let check_alignment mode =
    let original = mode.Parser.start_state 2 in
    check_line mode original ("f(", [], "1:v 2:_");
    let copied = mode.copy_state original in
    check_line ~from:2 mode copied ("f(x", [ (")", Some 0) ], "3:v");
    check_line mode original (")", [ (")", Some 1) ], "1:_")
  in
  check_alignment Clike.c;
  check_alignment D.d;
  let mode = Clike.ceylon in
  let first = mode.start_state 2 in
  let second = mode.start_state 2 in
  check_line mode first ("\"x ``name", [], "5:s 9:v");
  check_line mode second ("``tail\"", [], "7:s");
  check_line mode first ("``tail\"", [], "1:_ 2:_ 6:v 7:s")

let check_copy_and_custom_hooks () =
  check_copy Clike.cpp
    [ ("R\"tag(one", [ ("", Some 0) ], "9:s") ]
    [ (")tag\";", [ ("", None) ], "5:s 6:_") ]
    [
      ("  continued", [ ("", None) ], "2:_ 11:s");
      ("   )tag\";", [ ("", None) ], "3:_ 8:s 9:_");
    ];
  check_copy D.d
    [ ("/+ unfinished", [ ("", Some 0) ], "13:c") ]
    [ ("+/ end", [ ("", None) ], "2:c 3:_ 6:v") ]
    [ ("/ paths", [ ("", None) ], "7:c"); (" +/", [ ("", None) ], "1:_ 3:c") ];
  check_copy Go.go
    [
      ("switch x {", [ ("", Some 0) ], "6:k 7:_ 8:v 9:_ 10:_");
      ("  case 1:", [ ("", Some 2) ], "2:_ 6:k 7:_ 8:n 9:_");
    ]
    [ ("  item", [ ("case 2:", Some 0) ], "2:_ 6:v") ]
    [ ("case 2:", [ ("case 2:", Some 2) ], "4:k 5:_ 6:n 7:_") ];
  let declaration = Clike.words [ "make" ] in
  let hook stream _ =
    ignore (Stream.match_string stream (Mode.text "x"));
    Clike.Token (Some "meta")
  in
  let custom =
    Clike.config ~name:"custom" ~keywords:declaration ~def_keywords:declaration
      ~style_defs:false ~namespace_separator:(Mode.text "::")
      ~number_start:(fun ch -> ch = Char.code '%')
      ~number:(Mode.regexp {|^%[01]+|})
      ~hooks:[ (Char.code '@', hook) ]
      ()
    |> Clike.clike
  in
  check custom
    [
      ( "make A::B = %10 @x;",
        [ ("", Some 0) ],
        "4:k 5:_ 9:v 10:_ 11:o 12:_ 15:n 16:_ 18:m 19:_" );
    ]

let check_edge_code_units () =
  let open Mode.Text in
  let stream text = Stream.create ~tab_size:4 ~indent_unit:2 text in
  let check_surrogate mode =
    let text = append (Mode.text "x") (from_code_point 0xd800) in
    let line = stream text in
    let style = mode.Parser.token line (mode.start_state 2) in
    if style <> Some "variable" || Stream.pos line <> 2 then
      failwith (mode.name ^ ": unpaired code unit in identifier")
  in
  check_surrogate Clike.c;
  check_surrogate D.d;
  check_surrogate Go.go;
  let mode = Clike.ceylon in
  let line = stream (Mode.text "#") in
  let style = mode.token line (mode.start_state 2) in
  if style <> Some "number" || Stream.pos line <> 0 then
    failwith
      "ceylon: the upstream empty numeric match must leave the cursor unchanged"

let () =
  check Clike.c
    [
      ( "int sum(int x);",
        [ ("", Some 0) ],
        "3:t 4:_ 7:d 8:_ 11:t 12:_ 13:v 14:_ 15:_" );
      ("struct Point {", [ ("", Some 0) ], "6:k 7:_ 12:d 13:_ 14:_");
      ( "\tint x;",
        [ ("}", Some 0); ("", Some 2); ("case 2:", Some 2) ],
        "1:_ 4:t 5:_ 6:v 7:_" );
      ("};", [ ("", Some 2) ], "1:_ 2:_");
      ("typedef my_type *", [ ("", Some 0) ], "7:k 8:_ 15:v 16:_ 17:o");
      ("compute(void);", [ ("", None) ], "7:d 8:_ 12:t 13:_ 14:_");
      ("#define X \\", [ ("", Some 0) ], "11:m");
      ("  X + 1 // stop", [ ("", None) ], "2:_ 8:m 15:c");
      ("if (x) {\"a\\", [ ("", Some 0) ], "2:k 3:_ 4:_ 5:v 6:_ 7:_ 8:_ 11:s");
      ("  b\"; // tail", [ ("", None) ], "2:_ 4:s 5:_ 6:_ 13:c");
      ("}", [ ("", Some 8) ], "1:_");
      ("switch (n) {", [ ("", Some 0) ], "6:k 7:_ 8:_ 9:v 10:_ 11:_ 12:_");
      ( "case 1:",
        [
          ("case 1:", Some 2);
          ("default:", Some 2);
          ("wrong", Some 4);
          ("}", Some 0);
        ],
        "4:k 5:_ 6:n 7:_" );
      ( "  ++x;",
        [ ("}", Some 0); ("", Some 4); ("default:", Some 2) ],
        "2:_ 4:o 5:v 6:_" );
      ("}", [ ("", Some 4) ], "1:_");
      ("foo(bar,", [ ("", Some 0) ], "3:v 4:_ 7:v 8:_");
      ( " baz);",
        [ (")", Some 3); ("", Some 4); ("  )", Some 4) ],
        "1:_ 4:v 5:_ 6:_" );
      ( "🙂 __ok _Ä x_t 0xfUL 0b100 2E+1F .3 0xe+5 +/* x */-//x",
        [ ("", Some 0) ],
        "2:v 3:_ 7:b 8:_ 10:b 11:_ 14:t 15:_ 19:n 20:v 21:_ 26:n 27:_ 32:n \
         33:_ 35:n 36:_ 39:n 40:o 41:n 42:_ 43:o 50:c 51:o 54:c" );
    ];
  check_data Clike.c "c"
    (Some (30, 469605434))
    false
    [
      ("{", true);
      ("  }", true);
      ("{}", true);
      ("case 2:", true);
      ("  default:", true);
      (" default :", false);
      (" case ", false);
      (" {", true);
      ("  {", true);
      ("x", false);
      ("}", true);
      ("case ", false);
      (" \n", false);
    ];
  check Clike.cpp
    [
      ("namespace n {", [ ("", Some 0) ], "9:k 10:_ 11:d 12:_ 13:_");
      ("int f();", [ ("", Some 2) ], "3:t 4:_ 5:d 6:_ 7:_ 8:_");
      ("}", [ ("", Some 2) ], "1:_");
      ( "template <typename T>",
        [ ("", Some 0) ],
        "8:k 9:_ 10:o 18:k 19:_ 20:v 21:o" );
      ( "Foo::Foo()",
        [ ("{", Some 0); ("(", Some 0); ("", Some 0) ],
        "8:v 9:_ 10:_" );
      ("{}", [ ("", Some 0) ], "1:_ 2:_");
      ("Foo::~Foo() {}", [ ("", Some 0) ], "9:d 10:_ 11:_ 12:_ 13:_ 14:_");
      ( "u8\"hi\" L'a' R\"tag!(raw",
        [ ("", Some 0) ],
        "2:s 6:s 7:_ 8:s 11:s 12:_ 22:s" );
      ( "  )tag!\" 1'234 0x3f 42abc .45 _Name",
        [ ("", None) ],
        "2:_ 8:s 9:_ 14:n 15:_ 19:n 20:_ 25:n 26:_ 29:n 30:_ 35:b" );
      ("u8R\"bad delimiter(x)bad delimiter\"", [ ("", Some 2) ], "3:v 34:s");
    ];
  check_data Clike.cpp "cpp"
    (Some (82, 201525807))
    false
    [
      ("{", true);
      ("  }", true);
      ("{}", true);
      ("case 2:", true);
      ("  default:", true);
      (" default :", false);
      (" case ", false);
      (" {", true);
      ("  {", true);
      ("x", false);
      ("}", true);
      ("case ", false);
      (" \n", false);
    ];
  check Clike.java
    [
      ("@interface A {}", [ ("", Some 0) ], "10:k 11:_ 12:d 13:_ 14:_ 15:_");
      ( "@interfaceX @Override String fun() {",
        [ ("", Some 0) ],
        "11:v 12:_ 21:m 22:_ 28:t 29:_ 32:d 33:_ 34:_ 35:_ 36:_" );
      ( "  var z = 2_0.1e+2_5F + 0x_2 + 0b_1;",
        [ ("", Some 2) ],
        "2:_ 5:t 6:_ 7:v 8:_ 9:o 10:_ 21:n 22:_ 23:o 24:_ 28:n 29:_ 30:o 31:_ \
         35:n 36:_" );
      ("  var t = \"\"\"", [ ("", Some 2) ], "2:_ 5:t 6:_ 7:v 8:_ 9:o 10:_ 13:s");
      ("    a\"\\\"b", [ ("", None) ], "4:_ 9:s");
      ("    \"\"\";", [ ("", None) ], "4:_ 7:s 8:_");
      ("  \"\"\"not a text block\"\"\"", [ ("", Some 2) ], "2:_ 4:s 22:s 24:s");
      ("}", [ ("", Some 4) ], "1:_");
    ];
  check_data Clike.java "java"
    (Some (69, 1007013315))
    false
    [
      ("{", true);
      ("  }", true);
      ("{}", true);
      ("case 2:", true);
      ("  default:", true);
      (" default :", false);
      (" case ", false);
      (" {", true);
      ("  {", true);
      ("x", false);
      ("}", true);
      ("case ", false);
      (" \n", false);
    ];
  check Clike.csharp
    [
      ( "record Thing(string X) {",
        [ ("", Some 0) ],
        "6:k 7:_ 12:d 13:_ 19:t 20:_ 21:v 22:_ 23:_ 24:_" );
      ("  @name @\"a\"\"b", [ ("", Some 2) ], "2:_ 7:m 8:_ 14:s");
      ( "    c\" var value = 1.2ll;",
        [ ("", None) ],
        "4:_ 6:s 7:_ 10:k 11:_ 16:k 17:_ 18:o 19:_ 24:n 25:_" );
      ("}", [ ("", Some 2) ], "1:_");
      ( "class x; var q;",
        [ ("", Some 0) ],
        "5:k 6:_ 7:d 8:_ 9:_ 12:k 13:_ 14:d 15:_" );
    ];
  check_data Clike.csharp "csharp"
    (Some (124, 172375256))
    false
    [
      ("{", true);
      ("  }", true);
      ("{}", true);
      ("case 2:", true);
      ("  default:", true);
      (" default :", false);
      (" case ", false);
      (" {", true);
      ("  {", true);
      ("x", false);
      ("}", true);
      ("case ", false);
      (" \n", false);
    ];
  check Clike.scala
    [
      ("package foo", [ ("", Some 0) ], "7:k 8:_ 11:d");
      ( "object Obj { x =>",
        [ ("", Some 0) ],
        "6:k 7:_ 10:d 11:_ 12:_ 13:_ 14:v 15:_ 17:o" );
      ( "  val a = 'x' + 'symbol + '\\n'",
        [ ("}", Some 0); ("", Some 2); ("x", Some 2) ],
        "2:_ 5:k 6:_ 7:d 8:_ 9:o 10:_ 13:h 14:_ 15:o 16:_ 23:a 24:_ 25:o 26:_ \
         30:h" );
      ("   /* outer /* inner", [ ("", Some 2) ], "3:_ 20:c");
      ( "  */ inner end */ val b = \"\"\"one",
        [ ("", None) ],
        "2:_ 17:c 18:_ 21:k 22:_ 23:d 24:_ 25:o 26:_ 32:s" );
      ( "      \\\"\"\" not end \"\"\"; @ann #foo",
        [ ("", None) ],
        "6:_ 22:s 23:_ 24:_ 28:m 29:_ 30:o 33:v" );
      ("}", [ ("", Some 2) ], "1:_");
    ];
  check_data Clike.scala "scala"
    (Some (138, 548309128))
    true
    [
      ("{", true);
      ("  }", true);
      ("{}", false);
      ("case 2:", false);
      ("  default:", false);
      (" default :", false);
      (" case ", false);
      (" {", true);
      ("  {", true);
      ("x", false);
      ("}", true);
      ("case ", false);
      (" \n", false);
    ];
  check Clike.kotlin
    [
      ("import foo.*", [ ("", Some 0) ], "6:k 7:_ 10:v 11:_ 12:v");
      ( "fun f(x: Int) = x +",
        [ ("", Some 0) ],
        "3:k 4:_ 5:d 6:_ 7:v 8:_ 9:_ 12:t 13:_ 14:_ 15:o 16:_ 17:v 18:_ 19:o" );
      ("foo", [ ("", Some 2); ("}", Some 0); (".", Some 2) ], "3:v");
      ( "val s = \"a${func(\"x\")}z\" + 0x_AB + 1_2.0e2ul",
        [ ("", Some 0) ],
        "3:k 4:_ 5:d 6:_ 7:o 8:_ 24:s 25:_ 26:o 27:_ 32:n 33:_ 34:o 35:_ 44:n"
      );
      ( "val r = \"\"\"a${f(\"}\")}",
        [ ("", Some 0) ],
        "3:k 4:_ 5:d 6:_ 7:o 8:_ 21:s" );
      ("   b\"\"\"", [ ("", None) ], "3:_ 7:s");
      ("/* outer /* inner */ ", [ ("", Some 0) ], "21:c");
      ( "  end */ class K { val x = 1 }",
        [ ("", None) ],
        "2:_ 8:c 9:_ 14:k 15:_ 16:d 17:_ 18:_ 19:_ 22:k 23:_ 24:d 25:_ 26:o \
         27:_ 28:n 29:_ 30:_" );
      (".x", [ ("", Some 2); (".", Some 2); ("}", Some 0) ], "1:_ 2:v");
    ];
  check_data Clike.kotlin "kotlin"
    (Some (132, 23988014))
    true
    [
      ("{", true);
      ("  }", true);
      ("{}", true);
      ("case 2:", true);
      ("  default:", true);
      (" default :", false);
      (" case ", false);
      (" {", true);
      ("  {", true);
      ("x", false);
      ("}", true);
      ("case ", false);
      (" \n", false);
    ];
  check Clike.shader
    [
      ("#version 100", [ ("", Some 0) ], "12:m");
      ("uniform vec4 value;", [ ("", Some 0) ], "7:k 8:_ 12:t 13:_ 18:v 19:_");
      ("void main() {", [ ("", Some 0) ], "4:t 5:_ 9:v 10:_ 11:_ 12:_ 13:_");
      ( "  gl_FragColor = mix(a, b, 0.5);",
        [ ("", Some 2) ],
        "2:_ 14:a 15:_ 16:o 17:_ 20:b 21:_ 22:v 23:_ 24:_ 25:v 26:_ 27:_ 30:n \
         31:_ 32:_" );
      ("}", [ ("", Some 2) ], "1:_");
    ];
  check_data Clike.shader "shader"
    (Some (183, 579766299))
    false
    [
      ("{", true);
      ("  }", true);
      ("{}", false);
      ("case 2:", false);
      ("  default:", false);
      (" default :", false);
      (" case ", false);
      (" {", true);
      ("  {", true);
      ("x", false);
      ("}", true);
      ("case ", false);
      (" \n", false);
    ];
  check Clike.nes_c
    [
      ("#define N 1", [ ("", Some 0) ], "11:m");
      ("configuration Blink {", [ ("", Some 0) ], "13:k 14:_ 19:v 20:_ 21:_");
      ( "  provides interface Timer;",
        [ ("", Some 2) ],
        "2:_ 10:k 11:_ 20:k 21:_ 26:v 27:_" );
      ("}", [ ("", Some 2) ], "1:_");
      ( "task void on() {}",
        [ ("", Some 0) ],
        "4:k 5:_ 9:t 10:_ 12:v 13:_ 14:_ 15:_ 16:_ 17:_" );
    ];
  check_data Clike.nes_c "nesc"
    (Some (55, 11254536))
    false
    [
      ("{", true);
      ("  }", true);
      ("{}", true);
      ("case 2:", true);
      ("  default:", true);
      (" default :", false);
      (" case ", false);
      (" {", true);
      ("  {", true);
      ("x", false);
      ("}", true);
      ("case ", false);
      (" \n", false);
    ];
  check Clike.objective_c
    [
      ( "@interface Thing : NSObject",
        [ ("", Some 0) ],
        "10:k 11:_ 16:d 17:_ 18:_ 19:_ 27:v" );
      ( "@property(nonatomic) int value;",
        [ ("", None); ("{", None); ("}", None) ],
        "9:k 10:_ 19:k 20:_ 21:_ 24:t 25:_ 30:v 31:_" );
      ("@end", [ ("", Some 0) ], "4:k");
      ( "FOUNDATION_EXPORT BOOL *f(id obj); YES nil _É",
        [ ("", Some 0) ],
        "17:b 18:_ 22:t 23:_ 24:t 25:d 26:_ 28:t 29:_ 32:v 33:_ 34:_ 35:_ 38:a \
         39:_ 42:a 43:_ 45:b" );
    ];
  check_data Clike.objective_c "objectivec"
    (Some (98, 262570269))
    false
    [
      ("{", true);
      ("  }", true);
      ("{}", true);
      ("case 2:", true);
      ("  default:", true);
      (" default :", false);
      (" case ", false);
      (" {", true);
      ("  {", true);
      ("x", false);
      ("}", true);
      ("case ", false);
      (" \n", false);
    ];
  check Clike.objective_cpp
    [
      ("@implementation Thing", [ ("", Some 0) ], "15:k 16:_ 21:d");
      ("Thing::Thing() {}", [ ("", Some 0) ], "12:d 13:_ 14:_ 15:_ 16:_ 17:_");
      ( "Thing::~Thing() {}",
        [ ("", Some 0) ],
        "7:v 13:d 14:_ 15:_ 16:_ 17:_ 18:_" );
      ("u8R\"((abc))\" 4'2;", [ ("", Some 0) ], "12:s 13:_ 16:n 17:_");
      ("@end", [ ("", Some 0) ], "4:k");
    ];
  check_data Clike.objective_cpp "objectivecpp"
    (Some (149, 527087897))
    false
    [
      ("{", true);
      ("  }", true);
      ("{}", true);
      ("case 2:", true);
      ("  default:", true);
      (" default :", false);
      (" case ", false);
      (" {", true);
      ("  {", true);
      ("x", false);
      ("}", true);
      ("case ", false);
      (" \n", false);
    ];
  check Clike.squirrel
    [
      ( "local Foo = class X {",
        [ ("", Some 0) ],
        "5:k 6:_ 9:d 10:_ 11:o 12:_ 17:k 18:_ 19:d 20:_ 21:_" );
      ( "  function run(v) {",
        [ ("", Some 2) ],
        "2:_ 10:k 11:_ 14:d 15:_ 16:v 17:_ 18:_ 19:_" );
      ( "    foreach (m in v) { yield m; }",
        [ ("", Some 4) ],
        "4:_ 11:k 12:_ 13:_ 14:v 15:_ 17:k 18:_ 19:v 20:_ 21:_ 22:_ 23:_ 28:k \
         29:_ 30:v 31:_ 32:_ 33:_" );
      ("  }", [ ("", Some 4) ], "2:_ 3:_");
      ("}; true null", [ ("", Some 2) ], "1:_ 2:_ 3:_ 7:a 8:_ 12:a");
    ];
  check_data Clike.squirrel "squirrel"
    (Some (26, 414027850))
    false
    [
      ("{", true);
      ("  }", true);
      ("{}", true);
      ("case 2:", true);
      ("  default:", true);
      (" default :", false);
      (" case ", false);
      (" {", true);
      ("  {", true);
      ("x", false);
      ("}", true);
      ("case ", false);
      (" \n", false);
    ];
  check Clike.ceylon
    [
      ( "shared class Result(value s) {",
        [ ("", Some 0) ],
        "6:b 7:_ 12:k 13:_ 19:t 20:_ 25:k 26:_ 27:v 28:_ 29:_ 30:_" );
      ( "  Result.Thing obj.member #ff $010 1_2k 1.2 ǅake Élan",
        [ ("", Some 2) ],
        "2:_ 8:t 9:_ 14:vs 15:_ 18:v 19:_ 25:vs 26:_ 29:n 30:_ 34:n 35:_ 39:n \
         40:_ 41:n 42:_ 43:n 44:_ 48:v 49:_ 53:t" );
      ( "  value s = \"start ``person.name`` end\"",
        [ ("", Some 4) ],
        "2:_ 7:k 8:_ 9:v 10:_ 11:o 12:_ 21:s 27:v 28:_ 32:vs 39:s" );
      ( "  value t = \"\"\"a \"x ``name`` tail",
        [ ("", Some 4) ],
        "2:_ 7:k 8:_ 9:v 10:_ 11:o 12:_ 22:s 26:v 33:s" );
      ("  b\"\"\" 'a' 'label", [ ("", None) ], "2:_ 6:s 7:_ 10:ss 11:_ 17:a");
      ("}", [ ("", Some 4) ], "1:_");
    ];
  check_data Clike.ceylon "ceylon"
    (Some (73, 281607579))
    true
    [
      ("{", true);
      ("  }", true);
      ("{}", false);
      ("case 2:", false);
      ("  default:", false);
      (" default :", false);
      (" case ", false);
      (" {", true);
      ("  {", true);
      ("x", false);
      ("}", true);
      ("case ", false);
      (" \n", false);
    ];
  check Clike.dart
    [
      ( "@pkg.Meta class Thing {",
        [ ("", Some 0) ],
        "9:m 10:_ 15:k 16:_ 21:t 22:_ 23:_" );
      ( "  final s = \"first $short ${foo({1: \"nested $x\"})} end\";",
        [ ("", Some 2) ],
        "2:_ 7:k 8:_ 9:v 10:_ 11:o 12:_ 19:s 20:_ 25:v 26:_ 28:_ 31:v 32:_ \
         33:_ 34:n 35:_ 36:_ 44:s 45:_ 46:v 47:s 48:_ 55:s 56:_" );
      ("  r\"raw $hi\" \"\"\"multi", [ ("", Some 33) ], "2:_ 12:s 13:_ 21:s");
      ("    line $next\"\"\"", [ ("", None) ], "4:_ 9:s 10:_ 14:v 17:s");
      ("  /* outer /* inner */", [ ("", Some 4) ], "2:_ 22:c");
      ( "  */ int i = 1_2.3_4 + 0xA_;",
        [ ("", None) ],
        "2:_ 4:c 5:_ 8:b 9:_ 10:v 11:_ 12:o 13:_ 20:n 21:_ 22:o 23:_ 27:n 28:_"
      );
      ("}", [ ("", Some 33) ], "1:_");
    ];
  check_data Clike.dart "dart"
    (Some (73, 827458863))
    false
    [
      ("{", true);
      ("  }", true);
      ("{}", true);
      ("case 2:", true);
      ("  default:", true);
      (" default :", false);
      (" case ", false);
      (" {", true);
      ("  {", true);
      ("x", false);
      ("}", true);
      ("case ", false);
      (" \n", false);
    ];
  check D.d
    [
      ("struct Point {", [ ("", Some 0) ], "6:k 7:_ 12:v 13:_ 14:_");
      ( "\t@safe int x = 1_000.2L;",
        [ ("", Some 2) ],
        "1:_ 6:m 7:_ 10:b 11:_ 12:v 13:_ 14:o 15:_ 23:n 24:_" );
      ( "  if (x) { a;",
        [ ("}", Some 0); ("case 1:", Some 2); ("", Some 2) ],
        "2:_ 4:k 5:_ 6:_ 7:v 8:_ 9:_ 10:_ 11:_ 12:v 13:_" );
      ("  }", [ ("", Some 10) ], "2:_ 3:_");
      ("}", [ ("", Some 2) ], "1:_");
      ("auto t = `first\\", [ ("", Some 0) ], "4:k 5:_ 6:v 7:_ 8:o 9:_ 16:s");
      ("  second`;", [ ("", None) ], "2:_ 9:s 10:_");
      ( "/+ outer /+ inner +/ after +/ /* a",
        [ ("", Some 0) ],
        "20:c 21:_ 26:v 27:_ 29:o 30:_ 34:c" );
      ( "  b */ true __traits bool false typeof",
        [ ("", None) ],
        "2:_ 6:c 7:_ 11:a 12:_ 20:k 21:_ 25:b 26:_ 31:a 32:_ 38:k" );
      ("f(a,", [ ("", Some 2) ], "1:v 2:_ 3:v 4:_");
      (")", [ (")", Some 1); ("", Some 2) ], "1:_");
    ];
  check_data D.d "d" None false
    [
      ("{", true);
      ("  }", true);
      ("{}", false);
      ("case 2:", false);
      ("  default:", false);
      (" default :", false);
      (" case ", false);
      (" {", true);
      ("  {", true);
      ("x", false);
      ("}", true);
      ("case ", false);
      (" \n", false);
    ];
  check Go.go
    [
      ("package main", [ ("", Some 0) ], "7:k 8:_ 12:v");
      ("func f() {", [ ("", Some 0) ], "4:k 5:_ 6:v 7:_ 8:_ 9:_ 10:_");
      ("  switch x {", [ ("", Some 2) ], "2:_ 8:k 9:_ 10:v 11:_ 12:_");
      ( "  case 1:",
        [
          ("case 2:", Some 4); ("default:", Some 4); ("x", Some 4); ("}", Some 2);
        ],
        "2:_ 6:k 7:_ 8:n 9:_" );
      ( "    x := .45e+2 + 0x1f + 0123 + 0012 + 0.3 + 2.0e-1 + .",
        [
          ("case 1:", Some 2);
          ("default:", Some 2);
          ("body", Some 4);
          ("}", Some 4);
        ],
        "4:_ 5:v 6:_ 7:_ 8:o 9:_ 15:n 16:_ 17:o 18:_ 22:n 23:_ 24:o 25:_ 26:n \
         29:n 30:_ 31:o 32:_ 36:n 37:_ 38:o 39:_ 40:n 42:n 43:_ 44:o 45:_ 51:n \
         52:_ 53:o 54:_ 55:n" );
      ("  default:", [ ("", Some 4) ], "2:_ 9:k 10:_");
      ( "    x = append(x, nil)",
        [ ("", Some 4) ],
        "4:_ 5:v 6:_ 7:o 8:_ 14:a 15:_ 16:v 17:_ 18:_ 21:a 22:_" );
      ("  }", [ ("", Some 4) ], "2:_ 3:_");
      ("  y := `a\\", [ ("", Some 2) ], "2:_ 3:v 4:_ 5:_ 6:o 7:_ 10:s");
      ("  b` // hi", [ ("", None) ], "2:_ 4:s 5:_ 10:c");
      ("  /* a", [ ("", Some 2) ], "2:_ 6:c");
      ("  b */ y +=3", [ ("", None) ], "2:_ 6:c 7:_ 8:v 9:_ 11:o 12:n");
      ("}", [ ("", Some 2) ], "1:_");
      ( "🙂 rune comparable real",
        [ ("", Some 0) ],
        "2:v 3:_ 7:k 8:_ 18:k 19:_ 23:a" );
    ];
  check_data Go.go "go" None false
    [
      ("{", false);
      ("  }", false);
      ("{}", false);
      ("case 2:", false);
      ("  default:", false);
      (" default :", true);
      (" case ", true);
      (" {", true);
      ("  {", false);
      ("x", false);
      ("}", false);
      ("case ", false);
      (" \n", false);
    ];
  check_shared_state ();
  check_copy_and_custom_hooks ();
  check_edge_code_units ()
