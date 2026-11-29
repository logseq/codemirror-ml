open Codemirror_ml_legacy_modes
open Mode

(* Expectations recorded from @codemirror/legacy-modes@6.5.5 using the
   @codemirror/language@6.13.1 StringStream. Each entry records the exclusive
   UTF-16 end offset and the exact callback style. *)
let scan parser state line =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 line in
  let rec loop acc =
    if Stream.eol stream then List.rev acc
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = parser.Parser.token stream state in
      let stop = Stream.pos stream in
      if stop <= start || stop > Text.length line then
        failwith
          (Printf.sprintf "%s: invalid token [%d, %d)" parser.name start stop);
      loop ((stop, style) :: acc)
  in
  loop []

let style_code = function
  | None -> '_'
  | Some "keyword" -> 'k'
  | Some "atom" -> 'a'
  | Some "def" -> 'd'
  | Some "bracket" -> 'b'
  | Some "comment" -> 'c'
  | Some "string" -> 's'
  | Some "number" -> 'n'
  | Some "operator" -> 'o'
  | Some "attribute" -> 'r'
  | Some "quote" -> 'q'
  | Some "variable" -> 'v'
  | Some "variableName.function.standard" -> 'f'
  | Some "variableName.function" -> 'g'
  | Some "variableName.special" -> 'p'
  | Some "error" -> 'e'
  | Some "tag" -> 't'
  | Some "controlKeyword" -> 'K'
  | Some "builtin" -> 'B'
  | Some "string.special" -> 'S'
  | Some style -> failwith ("Unexpected token style " ^ style)

let check_line parser state (line, expected) =
  if line = "" then parser.Parser.blank_line state 2;
  let actual =
    scan parser state (text line)
    |> List.map (fun (stop, style) ->
        Printf.sprintf "%d%c" stop (style_code style))
    |> String.concat " "
  in
  if actual <> expected then
    failwith
      (Printf.sprintf "%s, %S\nexpected %s\nactual   %s" parser.name line
         expected actual)

let check parser name documents =
  assert (parser.Parser.name = name);
  assert parser.merge_tokens;
  assert (parser.language_data = None);
  List.iter
    (fun lines ->
      let state = parser.start_state 2 in
      List.iter (check_line parser state) lines;
      assert (parser.indent state (text "  x") ~unit_width:2 = None))
    documents

let brainfuck_copy () =
  let parser = Brainfuck.brainfuck in
  let state = parser.start_state 2 in
  check_line parser state ("x ", "1c 2_");
  let snapshot = parser.copy_state state in
  check_line parser state ("+", "1k");
  check_line parser snapshot ("  +", "2_ 3c");
  check_line parser state ("  +", "2_ 3k")

let brainfuck () =
  check Brainfuck.brainfuck "brainfuck"
    [
      [
        ( "++[>--<.,] # +[]",
          "1k 2k 3b 4a 5k 6k 7a 8d 9d 10b 11_ 12c 13_ 14c 15c 16c" );
        ("  +", "2_ 3k");
        ("+", "1k");
        ("😀-", "1c 2c 3c");
        (" ", "1_");
        ("é ", "1c 2_");
        ("  []", "2_ 3c 4c");
        ("+", "1k");
      ];
      [
        ("x ", "1c 2_");
        ("", "");
        ("\t>.,[]+-", "1_ 2c 3c 4c 5c 6c 7c 8c");
        ("+", "1k");
      ];
    ]

let apl () =
  check Apl.apl "apl"
    [
      [
        ( "A←⍳5 ⍬ + − × ÷ ⌈ ⌊ ∣ ? ⋆ ⍟ ○ ! ⌹ < ≤ = > ≥ ≠ ≡ ≢ ∈ ⍷ ∪ ∩ ∼ ∨ ∧ ⍱ ⍲ \
           ⍴ , ⍪ ⌽ ⊖ ⍉ ↑ ↓ ⊂ ⊃ ⌷ ⍋ ⍒ ⊤ ⊥ ⍕ ⍎ ⊣ ⊢",
          "1k 2o 3f 4n 5_ 6a 7_ 8f 9_ 10f 11_ 12f 13_ 14f 15_ 16f 17_ 18f 19_ \
           20f 21_ 22f 23_ 24f 25_ 26f 27_ 28f 29_ 30f 31_ 32f 33_ 34f 35_ 36f \
           37_ 38f 39_ 40f 41_ 42f 43_ 44f 45_ 46f 47_ 48f 49_ 50f 51_ 52f 53_ \
           54f 55_ 56f 57_ 58f 59_ 60f 61_ 62f 63_ 64f 65_ 66f 67_ 68f 69_ 70f \
           71_ 72f 73_ 74f 75_ 76f 77_ 78f 79_ 80f 81_ 82f 83_ 84f 85_ 86f 87_ \
           88f 89_ 90f 91_ 92f 93_ 94f 95_ 96f 97_ 98f 99_ 100f 101_ 102f 103_ \
           104f" );
        ("./⌿⍀¨⍣ ∘. ∘Z ⍝ +", "1o 2o 3o 4o 5o 6o 7_ 9g 10_ 12k 13_ 16c");
      ];
      [
        ( "([1.2foo] ¯4 {[foo_$9]})",
          "1_ 2_ 8n 9_ 10_ 12n 13_ 14_ 15_ 21k 22_ 23_ 24_" );
        ("'a\\'b' \"unfinished", "4s 5k 18s");
        ("next #tail", "4k 5_ 10c");
        ("😀value X", "1k 7k 8_ 9k");
      ];
    ]

let troff () =
  check Troff.troff "troff"
    [
      [
        (".B a-test", "3r 9_");
        (".I bold", "3r 7_");
        (".R text", "3r 7_");
        (".TH HEADER", "10q");
        (".SH Section", "11q");
        (".SS Sub", "7q");
        (".HP tail", "8q");
        (".AB rest", "3r 4_ 8_");
        (".aa rest", "3r 4_ 8_");
        (".Aab", "4r");
        (".Ab", "3_");
        (" .B indented", "1_ 3_ 4_ 12_");
        (".\"not a comment", "1_ 5_ 6_ 7_ 8_ 15_");
      ];
      [
        (".\\\" c", "5c");
        ("'\\\" c", "5c");
        (".\\q", "3_");
        ( "\\fBbold\\fR \\fI \\u \\d \\% \\&",
          "3s 7_ 10s 11_ 14s 15_ 17s 18_ 20s 21_ 23s 24_ 26s" );
        ("\\m[color]a \\m[missing", "9s 10_ 11_ 15s 21_");
        ("\\m[a \\m[b \\m[", "4s 5_ 9s 10_ 13s");
        ( "\\s+12-3 \\s-2 \\(abc-def \\*(xy \\escape",
          "7s 8_ 12s 13_ 22s 23_ 28s 29_ 30s 36_" );
        ("😀-text", "1_ 7_");
      ];
    ]

let () =
  brainfuck ();
  brainfuck_copy ();
  apl ();
  troff ()
