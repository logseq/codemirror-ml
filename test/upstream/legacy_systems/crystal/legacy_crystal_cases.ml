open Codemirror_ml_legacy_modes
module Stream = Mode.Stream
module Text = Mode.Text
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let mode = Crystal.crystal
let text = Mode.text
let units input = Result.get_ok (Text.of_code_units input)

let style_code = function
  | None -> '_'
  | Some "comment" -> 'c'
  | Some "atom" -> 'a'
  | Some "property" -> 'p'
  | Some "keyword" -> 'k'
  | Some "variable" -> 'v'
  | Some "propertyName" -> 'P'
  | Some "tag" -> 't'
  | Some "operator" -> 'o'
  | Some "string" -> 's'
  | Some "string.special" -> 'r'
  | Some "number" -> 'n'
  | Some "def" -> 'd'
  | Some "meta" -> 'm'
  | Some unexpected -> failwith ("Unknown style: " ^ unexpected)

let tokenize state line =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 line in
  let actual = Buffer.create 32 in
  let rec loop retries =
    if not (Stream.eol stream) then (
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = mode.token stream state in
      let length = Stream.pos stream - start in
      if retries = 9 && length = 0 then failwith "Too many zero-width tokens";
      Printf.bprintf actual "%d%c" length (style_code style);
      loop (if length = 0 then retries + 1 else 0))
  in
  if Stream.eol stream then mode.blank_line state 2 else loop 0;
  Buffer.contents actual

let check_line name state index (line, tokens, indent) =
  let actual = tokenize state line in
  if actual <> tokens then
    failwith
      (Printf.sprintf "%s, line %d: expected tokens %s, got %s" name index
         tokens actual);
  if mode.indent state Text.empty ~unit_width:2 <> Some indent then
    failwith
      (Printf.sprintf "%s, line %d: expected indent %d" name index indent)

let check_lines name state = List.iteri (check_line name state)

(* Output from the pinned Legacy Modes module with Streamparser 6.0.0.
   Each token is encoded as a UTF-16 length followed by its style code. *)
let oracle_cases =
  [
    ( "names and keywords",
      [
        ( text "true false nil self false? selective ifx if! ifΩ end? lib! Lib",
          "4a1_5a1_3a1_4a1_6a1_9v1_3v1_3k1_3k1_4k1_4k1_3t",
          2 );
        ( text "abstract alias as asm begin break case class X def meth? do",
          "8k1_5k1_2k1_3k1_5k1_5k1_4k1_5k1_1d1_3k1_5d1_2k",
          8 );
        ( text
            "else elsif end ensure enum E extend for fun []= if include \
             instance_sizeof",
          "4k1_5k1_3k1_6k1_4k1_1d1_6k1_3k1_3k1_3d1_2k1_7k1_15k",
          12 );
        ( text
            "lib L macro def generate! module M next of out pointerof private \
             protected",
          "3k1_1d1_5k1_3k1_9d1_6k1_1d1_4k1_2k1_3k1_9k1_7k1_9k",
          18 );
        ( text
            "rescue return require select sizeof struct S super then type \
             typeof uninitialized",
          "6k1_6k1_7k1_6k1_6k1_6k1_1d1_5k1_4k1_4k1_6k1_13k",
          20 );
        ( text
            "union U unless until when while with yield __DIR__ __END_LINE__ \
             __FILE__ __LINE__",
          "5k1_1d1_6k1_5k1_4k1_5k1_4k1_5k1_7k1_12k1_8k1_8k",
          22 );
        ( text
            "__LINE__foo __DIR__! _local nil: item: item:: .if .nil .word? \
             Capital::Name",
          "11v1_8k1_6v1_4a1_5a1_5a1o1_1o2p1_1o3p1_1o5p1_7t2o4t",
          22 );
      ] );
    ( "unicode identifiers and whitespace",
      [
        ( text "Ω 😃 alphaΩ AΩ _😃! a\u{9e}\u{9f}bc",
          "1v1_2v1_6v1_2t1_4v1_1v1_3v",
          0 );
        ( text "ifΩ if_Ω iff if?Ω elseif\u{a0}end!\u{feff}else",
          "3k1_4v1_3v1_3k1v1_11v1_4k",
          0 );
        (text "\u{85}\u{9e}\u{9f} \u{180e}\u{2028}Ω", "1_1_1v1_3v", 0);
      ] );
    ( "members and comments",
      [
        (text "obj . # preserve previous significant token", "3v1_1o1_37c", 0);
        (text "", "", 0);
        ( text "  if prop: .K ._name? .foo! .arg: true",
          "2_2p1_5a1_1o1t1_1o6p1_1o4p1_1o4a1_4a",
          0 );
        (text "abstract # keep abstract", "8k1_15c", 0);
        (text "def valid", "3k1_5d", 0);
        (text "obj . abstract def second", "3v1_1o1_8p1_3k1_6d", 0);
      ] );
    ( "definitions and fallback",
      [
        (text "def", "3k", 2);
        (text " \t", "2_", 2);
        (text "   **=", "3_2d1o", 2);
        ( text "def []? def []= def [] def <= def ~ def . def Ω!",
          "3k1_3d1_3k1_3d1_3k1_2d1_3k1_2d1_3k1_1d1_3k1_0d1o1_3p1_2v",
          14 );
        ( text "fun 123 class lowercase macro 0 macro def def name!",
          "3k1_0d3n1_5k1_0d9v1_5k1_0d1n1_5k1_3k1_3k1_5d",
          22 );
        ( text "module FoO::Bar struct 😃 lib LibC enum HTTP union",
          "6k1_3d2o3t1_6k1_2d1_3k1_4d1_4k1_4d1_5k",
          32 );
      ] );
    ( "numbers and operators",
      [
        ( text "0 00 01 0.5 0xAF__z 0o17_8 0b10_2 0X12 0B 0x 0o 0b",
          "1n1_1n1n1_1n1n1_1n1o1n1_6n1v1_5n1n1_5n1n1_1n3t1_1n1t1_2n1_2n1_2n",
          0 );
        ( text "12_ 9_._ 1.2e-12 1. 1..2 1e+ 1e3_4 123e-12 123.5E+6 ١",
          "3n1_4n1_7n1_1n1o1_1n1o1o1n1_1n1v1o1_3n2v1_7n1_8n1_1v",
          0 );
        ( text
            "-= += %= /= *= **= |= &= ^= << >>= <> >< && ||= === ==== != !~ =~ \
             <=> -> . ... .. ? : ::",
          "2o1_2o1_1o1o1_2o1_2o1_3o1_2o1_2o1_2o1_2o1_3o1_2o1_2o1_1o1o1_1o2o1_3o1_3o1o1_2o1_2o1_2o1_3o1_1o1o1_1o1_3o1_1o1o1_1o1_1o1_2o",
          0 );
        ( text ":foo :foo? :Type :== :<<= :%= :[]= :[]? :[] :-> :Ω",
          "4a1_4a1o1_5a1_3a1_3a1o1_2a1o1_4a1_4a1_3a1_2a1o1_2a",
          0 );
        ( text "'a' '' '😃' '\\n' '\\'' '\\u0041' '",
          "3a1_2a1_2a1v3a2m3a2m3a2m1n1n2n3a",
          0 );
      ] );
    ( "annotations and nesting",
      [
        ( text "@var @@CLASS @ @42 @@!? @Ω @[Attr([x], {y: 2})] [({})] << <",
          "4P1_7P1_1P1_1P2n1_2P1o1o1_2P1_2m4t1_1_1v1_1_1_1_2a1_1n1_1_1m1_1_1_1_1_1_1_1_2o1_1o",
          0 );
        (text "@[", "2m", 2);
        (text "   %[inner]", "3_8s", 2);
        (text "].name", "1m1o4p", 0);
        (text "} ] )", "1_1_1_1_1_", 0);
      ] );
    ( "unquoted macros",
      [
        (text "{% if x %}", "2m1_2k1_1v1_2m", 0);
        (text "{{ %var }}", "2m1_4m1_2m", 0);
        (text "{{ { hello } }}", "2m1_1_1_5v1_1_1_2m", 0);
        (text "{% {{name}} %}", "2m1_2m4v2m1_2m", 0);
        (text "{% another # comment", "2m1_7v1_9c", 2);
        (text "", "", 2);
        (text "  %}", "2_2m", 0);
        (text "\\{% no_macro_after_consumed_open", "2m1o1_28v", 0);
        (text "\\", "1m", 0);
        (text "{% suppressed_macro %}", "1_1o1_16v1_2s", 2);
        (text "{{ recovered_macro }}", "0s2m1_15v1_2m", 2);
      ] );
    ( "strings and quoted symbols",
      [
        ( text
            "\"a #{obj.foo} b {% if %} c {{value}} d\" :\"sym #{raw} {% m %}\"",
          "3s2m3v1o3p1m3s2m1_2k1_2m3s2m5v2m3s1_13a2m1_1v1_2m1a",
          0 );
        ( text "\"edge \\\"token\\\" #{if x ? y : z}\"",
          "16s2m2k1_1v1_1o1_1v1_1o1_1v1m1s",
          0 );
        (text "\"line continuation \\", "20s", 0);
        (text "", "", 0);
        ( text "#{[1, 2]} {{other}} tail\" .property",
          "0s2m1_1n1_1_1n1_1m1s2m5v2m6s1_1o8p",
          0 );
        (text "\"", "1s", 0);
        (text ".", "1s", 0);
        (text "#{after_dot}\" def name", "0s2m9v1m1s1_3k1_4d", 2);
      ] );
    ( "percent literals",
      [
        ( text "%(a (b) c) %{a#{obj}} %<a>b %/a/ %|b|",
          "7s1_1v1_1_3s2m3v1m1s1_4s1v1_4s1_4s",
          0 );
        ( text "%r{rx #{val}} %w[#{raw} {{x}}] %q<#{raw} {% x %}>",
          "6r2m3v1m1r1_10s2m1v2m1s1_10s2m1_1v1_2m1s",
          0 );
        (text "%= %var %_x %Ωxyz/", "1o1o1_4m1_3m1_6s", 0);
        (text "tailΩ %1 %=x %\u{a0}var", "5s1_1o1n1_1o1o1v1_5m", 0);
        (text "%q=equal= %w any %r/regexp\\/tail/", "9s1_7s16r", 0);
        (text "%(first", "7s", 0);
        (text "second #{a} {% m %} end)", "7s2m1v1m1s2m1_1v1_2m5s", 0);
      ] );
    ( "percent operator and Unicode precedence",
      [
        (text "%1 %=x %\u{a0}var %var %_x", "1o1n1_1o1o1v1_5m1_4m1_3m", 0);
        (text "%ΩinsideΩ tail", "9s1_4v", 0);
      ] );
    ( "surrogate percent delimiter",
      [
        (text "%💡after", "8s", 0);
        (text "💡still open", "1s6v1_4v", 0);
        (text "\\💡escaped", "2m8v", 0);
        (units [| 101; 110; 100; 55357; 32; 116; 97; 105; 108 |], "4k1_4v", 0);
      ] );
    ( "missing percent delimiter",
      [
        (text "%r", "2r", 0);
        (text "next #{x}", "5r2m1v1m", 0);
        (text "%!", "2r", 0);
        (text "abc", "3r", 0);
        (text "end", "3r", 0);
      ] );
    ( "plain heredoc",
      [
        (text "x = <<-DOC here #{x}", "1v1_1o1_12s2m1v1m", 0);
        (text "", "", 0);
        ( text "  content \\#{plain} #{embedded} {% m %}",
          "20s2m8v1m1s2m1_1v1_2m",
          0 );
        (text "   DOCtail + 1", "6s4v1_1o1_1n", 0);
      ] );
    ( "quoted heredoc",
      [
        (text "x = <<-'TAG'inline #{raw}", "1v1_1o1_21s", 0);
        (text "  \\{{ macro }} #{raw}", "3s2m1_5k1_0d2m7s", 2);
        (text "     TAG_more", "8s5v", 2);
        (text "<<-'BAD + 1", "2o1o2a2t1_1o1_1n", 2);
        (text "<<-lower", "2o1o5v", 2);
        (text "<<-X_1abc", "9s", 2);
        (text "  X_1abcWord", "8s4t", 2);
      ] );
    ( "foreign functions and block boundaries",
      [
        (text "lib C", "3k1_1d", 2);
        (text "  fun foo", "2_3k1_3d", 2);
        (text "  class S", "2_5k1_1d", 4);
        (text "  fun bar", "2_3k1_3d", 4);
        (text "  end", "2_3k", 2);
        (text "  fun baz", "2_3k1_3d", 2);
        (text "end", "3k", 0);
        (text "fun normal", "3k1_6d", 2);
        (text "end", "3k", 0);
        (text "end", "3k", -2);
        (text "end", "3k", -4);
        (text "lib! C", "4k1_1t", -2);
        (text "fun opens", "3k1_5d", 0);
      ] );
    ( "expression indentation",
      [
        (text "if true", "2k1_4a", 2);
        (text "unless false", "6k1_5a", 2);
        (text "x = while foo", "1v1_1o1_5k1_3v", 4);
        (text "x while foo", "1v1_5k1_3v", 4);
        (text "# comment", "9c", 4);
        (text "", "", 4);
        (text "x = # comment", "1v1_1o1_9c", 4);
        (text "until foo", "5k1_3v", 6);
        (text "x = case foo", "1v1_1o1_4k1_3v", 8);
        (text "x = begin", "1v1_1o1_5k", 10);
        (text "x = then", "1v1_1o1_4k", 12);
        (text "abstract def X", "8k1_3k1_0d1t", 12);
        (text "abstract? def Y", "9k1_3k1_0d1t", 14);
      ] );
    ( "exact previous token",
      [
        (text "def . property", "3k1_0d1o1_8p", 2);
        (text "end", "3k", 0);
        (text "\"", "1s", 0);
        (text "abstract", "8s", 0);
        (text "#{def name}", "0s2m3k1_4d1m", 2);
        (text "\"", "1s", 2);
        (text "\\", "1m", 2);
        (text "{% name %}", "1_1o1_4v1_2s", 4);
        (text "#{", "0s2m", 6);
        (text "end", "3k", 4);
      ] );
    ( "exact keywords for declaration exceptions",
      [
        (text "class _name", "5k1_5d", 2);
        (text "abstract def! utf16", "8k1_4k1_5v", 4);
        (text "abstract defΩ f", "8k1_4k1_1v", 6);
        (text "lib C", "3k1_1d", 8);
        (text "fun! f", "4k1_1v", 10);
        (text "funΩ f", "4k1_1v", 12);
        (text "end", "3k", 10);
        (text "end", "3k", 8);
        (text "end", "3k", 6);
        (text "fun f", "3k1_1d", 8);
      ] );
  ]

let copy_state () =
  let state = mode.start_state 2 in
  check_lines "copy setup" state
    [ (text "lib C", "3k1_1d", 2); (text "fun", "3k", 2) ];
  let pending = mode.copy_state state in
  check_lines "enter macro and interpolation" state
    [ (text "name", "4d", 2); (text "\"#{", "1s2m", 4); (text "{%", "2m", 6) ];
  let branch = mode.copy_state state in
  check_lines "close all contexts" state
    [ (text "%} }\"", "2m1_1m1s", 2); (text "end", "3k", 0) ];
  check_lines "continue nested contexts" branch
    [
      (text "fun f", "3k1_1d", 6);
      (text "%}", "2m", 4);
      (text "} tail\"", "1m6s", 2);
      (text "fun g", "3k1_1d", 2);
      (text "end", "3k", 0);
      (text "fun h", "3k1_1d", 2);
    ];
  check_lines "continue pending definition" pending
    [ (text "[]?", "3d", 2); (text "fun f", "3k1_1d", 2) ]

let rec find_data : type a. a Key.t -> Mode.metadata -> a option =
 fun key -> function
  | [] -> None
  | Data.Value (stored, value) :: rest -> (
      match Key.equal key stored with
      | Some Key.Refl -> Some value
      | None -> find_data key rest)

let metadata_and_indent () =
  assert (mode.name = "crystal" && mode.merge_tokens);
  let data = Option.get mode.language_data in
  assert (
    find_data Mode.comment_tokens data = Some { line = Some "#"; block = None });
  assert (find_data Mode.electric_input data = None);
  let indent_on_input = Option.get (find_data Mode.indent_on_input data) in
  let state = mode.start_state 3 in
  List.iter
    (fun (input, indent, electric) ->
      let after = text input in
      if mode.indent state after ~unit_width:3 <> Some indent then
        failwith ("Incorrect indent: " ^ input);
      if indent_on_input after <> electric then
        failwith ("Incorrect indentOnInput: " ^ input))
    [
      ("end", -3, true);
      ("end!", -3, false);
      ("endif", 0, false);
      ("weekend", 0, true);
      ("elsif_", 0, false);
      ("endΩ", -3, false);
      ("\t{% end %} ", -3, false);
      (" {% end! %}\u{a0}", -3, false);
      ("  {%}", -3, true);
      ("  {%%}", 0, true);
      ("  )%} ", -3, false);
      ("  ) x  ", 0, false);
      ("", 0, false);
      ("end\n", -3, false);
      ("x) ", 0, false);
      ("x)", 0, true);
      ("else", -3, true);
      ("rescue", -3, true);
      ("ensure", -3, true);
      ("elsif", -3, true);
      ("]", -3, true);
      ("}", -3, true);
    ]

let () =
  List.iter
    (fun (name, lines) -> check_lines name (mode.start_state 2) lines)
    oracle_cases;
  copy_state ();
  metadata_and_indent ();
  Printf.printf "Crystal: %d oracle groups, copy and metadata passed\n"
    (List.length oracle_cases)
