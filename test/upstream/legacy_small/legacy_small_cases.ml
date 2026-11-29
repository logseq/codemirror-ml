open Codemirror_ml_legacy_modes
open Mode

(* Expectations recorded from @codemirror/legacy-modes@6.5.5 using the
   @codemirror/language@6.13.1 StringStream. Each entry records the exclusive
   UTF-16 end offset and the exact callback style. *)
let scan ?(from = 0) parser state line =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 line in
  Stream.set_pos stream from;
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

let check_copy parser ~setup ~replace ~resume ~from ~original ~snapshot =
  let state = parser.Parser.start_state 2 in
  ignore (scan parser state (text setup));
  let copied = parser.copy_state state in
  ignore (scan parser state (text replace));
  assert (scan ~from parser state (text resume) = original);
  assert (scan ~from parser copied (text resume) = snapshot)

let z80 () =
  check Z80.z80 "z80"
    [
      [
        ("label ld hl,2", "5_ 6_ 8_ 9_ 11_ 12_ 13_");
        ("ld 8", "2_ 3_ 4_");
        ("nop", "3_");
        ("\tLD A,0FFH", "1_ 3k 4_ 5v 6_ 10n");
        ( "\tld hl,101b 77o 30d 123 hlx ixh slia sll",
          "1_ 3k 4_ 6v 7_ 11n 12_ 15n 16_ 19n 20_ 23n 24_ 27_ 28_ 31e 32_ 36e \
           37_ 40e" );
        ("  CALL nz,done", "2_ 6k 7_ 9p 10_ 14_");
        ("  JP po,pe", "2_ 4k 5_ 7p 8_ 10_");
        ("  ret nz z", "2_ 5k 6_ 8p 9_ 10_");
      ];
      [
        ("#include \"a\\\"b\" ;note", "8d 9_ 15s 16_ 21c");
        (" .org $ABCD %101", "1_ 5d 6_ 11n 12_ 16n");
        (" $X %X", "1_ 2_ 3_ 4_ 5_ 6_");
        (" '\\n' 'A' 'x", "1_ 5n 6_ 9n 10_ 11_ 12_");
        (".word", "5d");
        ("  rst 10", "2_ 5k 6_ 8_");
        ( "  INDR LEA RST.L STMix RSMIX",
          "2_ 6k 7_ 10_ 11_ 14k 16d 17_ 22_ 23_ 28_" );
      ];
    ]

let ez80 () =
  check Z80.ez80 "z80"
    [
      [
        ("  lea ix,128", "2_ 5k 6_ 8v 9_ 12n");
        ("  pea.sis hl", "2_ 9k 10_ 12v");
        ("  RST.L nz,7", "2_ 7k 8_ 10p 11_ 12n");
        ("  jr.sil z,x", "2_ 8k 9_ 10p 11_ 12_");
        ("  in2r otirx outd2r tstio slp", "2_ 6k 7_ 12k 13_ 19k 20_ 25k 26_ 29k");
        ("  LD.unknown A.x,9d.more", "2_ 12k 13_ 16v 17_ 24n");
        ("  STMix m,17", "2_ 7k 8_ 9p 10_ 12n");
      ];
      [
        ("  ret po", "2_ 5k 6_ 8p");
        ("  ld af", "2_ 4k 5_ 7v");
        ("  stmix c", "2_ 7k 8_ 9p");
        ("  exx d", "2_ 5k 6_ 7v");
        ("label nop", "5_ 6_ 9_");
      ];
    ]

let mumps () =
  check Mumps.mumps "mumps"
    [
      [
        ("TAG(x) SET x=12", "3t 4b 5v 6b 7e 10K 11e 12v 13o 15n");
        ("  SET X=-12.5E+3_+2", "1e 2e 5K 6e 7v 8o 16n 17o 19n");
        ("TAG;label comment", "3t 17t");
        (";start", "6t");
        ("  ;comment", "1e 2e 10c");
        ("SET Y=1", "3t 4e 5v 6o 7n");
        (" SET:OK X=1 W X", "1e 4K 5_ 7v 8e 9v 10o 11n 12e 13K 14e 15v");
        (" SET  X  W X", "1e 4K 5e 6e 7K 8e 9e 10K 11e 12v");
        (" . . SET X=2", "1e 2_ 3e 4_ 5e 8K 9e 10v 11o 12n");
        ("\tWRITE X", "1e 6K 7e 8v");
      ];
      [
        (" S X=\"str\"\"twice\"", "1e 2K 3e 4v 5o 6s 9v 10s 11s 16v 17s");
        (" S X=\"unfinished", "1e 2K 3e 4v 5o 6s 16v");
        ( " S X=$ASCII(\"x\")+$A(\"c\")+$QSUBSCRIPT(Y,1)+$Other+^GVN+@IND",
          "1e 2K 3e 4v 5o 11B 12b 13s 14v 15s 16b 17o 19B 20b 21s 22v 23s 24b \
           25o 36B 37b 38v 39_ 40n 41b 42o 43B 48v 49o 50B 53v 54o 55S 58v" );
        ( " S X'=1 X<=2 X>=3 X'>4 X'<5 Y[[Z]]",
          "1e 2K 3e 4v 6o 7n 8e 9K 11o 12n 13e 14v 16o 17n 18e 19K 21o 22n 23e \
           24v 26o 27n 28e 29v 30o 31o 32v 33o 34o" );
        ( " S Y=1e+ X=1. Y=.3 Z=+9",
          "1e 2K 3e 4v 5o 6n 7v 8o 9e 10K 11o 12n 13_ 14e 15v 16o 17_ 18n 19e \
           20v 21o 23n" );
        ( "  SETX %var _hello! α 😀",
          "1e 2e 6v 7e 11v 12e 13o 18v 19o 20e 21e 22e 23e 24e" );
      ];
    ]

let check_end_of_line () =
  let token_at_end parser line =
    let stream = Stream.create ~tab_size:4 ~indent_unit:2 (text line) in
    Stream.skip_to_end stream;
    Stream.set_start stream (Stream.pos stream);
    parser.Parser.token stream (parser.start_state 2)
  in
  assert (token_at_end Apl.apl "" = Some "keyword");
  assert (token_at_end Apl.apl "a" = Some "keyword");
  assert (token_at_end Troff.troff "" = None);
  assert (token_at_end Z80.z80 "" = None);
  assert (token_at_end Z80.ez80 "" = None);
  assert (token_at_end Mumps.mumps "" = Some "tag");
  assert (token_at_end Mumps.mumps "a" = Some "operator");
  match token_at_end Brainfuck.brainfuck "" with
  | exception Invalid_argument _ -> ()
  | _ -> failwith "Brainfuck upstream rejects tokenization at end of line"

let () =
  check_end_of_line ();
  brainfuck ();
  brainfuck_copy ();
  apl ();
  troff ();
  z80 ();
  ez80 ();
  mumps ();
  check_copy Z80.z80 ~setup:"  ld" ~replace:"  jp" ~resume:"  a" ~from:2
    ~original:[ (3, None) ]
    ~snapshot:[ (3, Some "variable") ];
  check_copy Mumps.mumps ~setup:" S" ~replace:"TAG()" ~resume:"  write" ~from:2
    ~original:[ (7, Some "variable") ]
    ~snapshot:[ (7, Some "controlKeyword") ];
  check_line Mumps.mumps
    (Mumps.mumps.start_state 2)
    (" A[]A (] )] |] []Z", "1e 2v 4o 5v 6e 8o 9e 11o 12e 14o 15e 17o 18v")
