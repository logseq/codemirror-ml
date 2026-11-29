module Legacy = Codemirror_ml_legacy_modes
module Mode = Legacy.Mode
module Stream = Mode.Stream
module Text = Mode.Text
module Vbscript = Legacy.Vbscript

(* Exact token stops in UTF-16, followed by a one-character style label.
   Each fixture also checks indentation after the line has been tokenized.
   Expected values come from the pinned VBScript mode and StringStream. *)
let tokens =
  [
    ( "  dIm x_9 = Abs(-12.5), TRUE ' comment",
      "next",
      -3,
      "2- 5k 6- 9v 10- 11o 12- 15b 16p 17o 21n 22p 23- 24- 28a 29- 38c" );
    ("ReM trailing comment", "", 0, "20c");
    ("remember rem_ rem2 REM! more", "", 0, "8v 9- 13v 14- 18v 19- 28c");
    ( "foo.bar foo.Length foo.length foo.End foo.end foo.abs foo.Dim",
      "",
      0,
      "3v 7v 8- 11v 18m 19- 22v 29k 30- 33v 37v 38- 41v 45k 46- 49v 53v 54- \
       57v 61v" );
    ( "foo.true foo. foo., foo. x .5 .5a . .< .REM comment",
      "",
      0,
      "3v 8e 9- 12v 14e 17v 19e 20- 23v 25e 26v 27- 29n 30- 32e 33v 34- 36e \
       38e 39- 51e" );
    ( "<> <= >= + - * / & \\ ^ < > = ( ) , .",
      "",
      0,
      "2o 3- 5o 6- 8o 9- 10o 11- 12o 13- 14o 15- 16o 17- 18o 19- 20o 21- 22o \
       23- 24o 25- 26o 27- 28o 29- 30p 31- 32p 33- 34- 35- 36e" );
    ( "And Or Not XOR Is Mod Eqv Imp True False Nothing Empty Null",
      "",
      0,
      "3o 4- 6o 7- 10o 11- 14o 15- 17o 18- 21o 22- 25o 26- 29o 30- 34a 35- 40a \
       41- 48a 49- 54a 55- 59a" );
    ( "wScript RegExp err debug VbCrLf VBYES ! : _ É 😀\u{a0}\u{2028}",
      "",
      0,
      "7b 8- 14b 15- 18b 19- 24b 25- 31b 32- 37b 38- 39e 40- 41e 42- 43e 44- \
       45e 46- 47e 48e 50-" );
    ( "0 007 10. .5 05.7 1.2.3 &H10 &H1F &hFF &O17 &o78 &O8 &H0F1",
      "",
      0,
      "1n 2- 3e 4e 5n 6- 9n 10- 12n 13- 17n 18- 21n 23n 24- 28n 29- 30o 33v \
       34- 35o 38v 39- 43n 44- 47n 48n 49- 50o 52v 53- 54o 58v" );
    ( "1e2 1F 2J 9L 1._ 2._a 0x10 0X10 1.a 7_name 12.34x .2J",
      "",
      0,
      "1e 3v 4- 5e 6v 7- 8e 9v 10- 11e 12v 13- 14e 16e 17- 18e 20e 21v 22- 23e \
       26v 27- 28e 31v 32- 33e 35v 36- 37e 38e 42v 43- 44e 45e 47e 48e 49v 50- \
       52e 53v" );
    ( "\"one'two\" \"a\"\"b\" \"\\n\" \"unterminated",
      "",
      0,
      "9s 10- 13s 16s 17- 21s 22- 35s" );
    ("Dim next_line", "", 0, "3k 4- 13v");
    ("foo.\"unterminated", "", 0, "3v 17e");
    ("End If ' \"comment\" .\"", "end", -15, "21s");
  ]

let indentation =
  [
    ("If True Then", "CaseElse", 3, "2k 3- 7a 8- 12k");
    ("\tElseIf x Then", "\tElse\u{feff}", 0, "1- 7k 8- 9v 10- 14k");
    ("  Select Case x", "  caSE 1", 3, "2- 8k 9- 13k 14- 15v");
    ("Case 1", "End Select", 3, "4k 5- 6n");
    ("End Select", "End If", 0, "3k 4- 10k");
    ("End If", "nExT", -3, "3k 4- 6k");
    ("Loop", "ordinary", 0, "4k");
    ("Wend", "  eNd", -9, "4k");
    ("Class C", "\u{a0}\t", 0, "5k 6- 7v");
    ("Property Get Foo", "End Property", -3, "8k 9- 12k 13- 16v");
    ("With obj", "End With", 0, "4k 5- 8v");
    ("While ready", "Wend", 3, "5k 6- 11v");
    ("Do While True", "  Loop", 6, "2k 3- 8k 9- 13a");
    ( "Exit Function If x Then",
      "else_if",
      12,
      "4k 5- 13k 14- 16k 17- 18v 19- 23k" );
    ("On ErRoR ReSuMe NeXt For x", "  Next", 9, "20k 21- 24k 25- 26v");
    ("On Error GoTo 0", "  Next_", 12, "15k");
    ("Option Explicit", "\u{2003}ordinary", 12, "15k");
    ("For Each x In items", "   nExT", 12, "3k 4- 8v 9- 10v 11- 13k 14- 19v");
    ("Next", "ordinary", 12, "4k");
    ("Do", "ordinary", 15, "2k");
    ("Loop Until finished", "ordinary", 12, "4k 5- 10k 11- 19v");
    ("For x", "ordinary", 15, "3k 4- 5v");
    ("Do Next While x", "ordinary", 21, "2k 3- 7k 8- 13k 14- 15v");
    ("Exit", "ordinary", 21, "4k");
    ("", "ordinary", 21, "");
    ("Sub F", "ordinary", 24, "3k 4- 5v");
    ("End Sub", "ordinary", 21, "3k 4- 7k");
    ("x.If", "ordinary", 24, "1v 4v");
  ]

let plain_members =
  [
    ( "Server Response Request Session Application",
      "",
      0,
      "6v 7- 15v 16- 23v 24- 31v 32- 43v" );
    ( "obj.AddHeader obj.addheader obj.buffer obj.QueryString obj.Flush \
       WriteLine count",
      "",
      0,
      "3v 13v 14- 17v 27v 28- 31v 38v 39- 42v 54v 55- 58v 64v 65- 74m 75- 80m"
    );
  ]

let asp_members =
  [
    ( "Server Response Request Session Application",
      "",
      0,
      "6b 7- 15b 16- 23b 24- 31b 32- 43b" );
    ( "obj.AddHeader obj.addheader obj.buffer obj.QueryString obj.Flush \
       WriteLine count",
      "",
      0,
      "3v 13m 14- 17v 27k 28- 31v 38k 39- 42v 54m 55- 58v 64m 65- 74m 75- 80m"
    );
  ]

let style_tag = function
  | None -> '-'
  | Some "keyword" -> 'k'
  | Some "variable" -> 'v'
  | Some "variableName.special" -> 'm'
  | Some "operator" -> 'o'
  | Some "builtin" -> 'b'
  | Some "bracket" -> 'p'
  | Some "number" -> 'n'
  | Some "atom" -> 'a'
  | Some "comment" -> 'c'
  | Some "error" -> 'e'
  | Some "string" -> 's'
  | Some style -> failwith ("Unexpected token style " ^ style)

let check_tokens (parser : _ Mode.t) state ~label text expected =
  let stream = Stream.create ~tab_size:8 ~indent_unit:3 text in
  let actual = Buffer.create 32 in
  while not (Stream.eol stream) do
    let start = Stream.pos stream in
    Stream.set_start stream start;
    let style = parser.token stream state in
    let stop = Stream.pos stream in
    if stop <= start then failwith (label ^ " failed to advance");
    if start <> 0 then Buffer.add_char actual ' ';
    Buffer.add_string actual (string_of_int stop);
    Buffer.add_char actual (style_tag style)
  done;
  let actual = Buffer.contents actual in
  if not (String.equal actual expected) then
    failwith
      (Printf.sprintf "%s expected tokens %S, got %S" label expected actual)

let check_indent (parser : _ Mode.t) state ~label next_text expected =
  if parser.indent state (Mode.text next_text) ~unit_width:3 <> Some expected
  then
    failwith
      (Printf.sprintf "%s expected indent %d before %S" label expected next_text)

let check_lines (parser : _ Mode.t) fixtures =
  let state = parser.start_state 3 in
  List.iter
    (fun (line, next_text, expected_indent, expected_tokens) ->
      let label = Printf.sprintf "%s on %S" parser.name line in
      if String.equal line "" then parser.blank_line state 3;
      check_tokens parser state ~label (Mode.text line) expected_tokens;
      check_indent parser state ~label next_text expected_indent)
    fixtures

let check_copy (parser : _ Mode.t) =
  let state = parser.start_state 6 in
  let token state line =
    check_tokens parser state ~label:line (Mode.text line)
  in
  token state "If x Then" "2k 3- 4v 5- 9k";
  let base_copy = parser.copy_state state in
  token state "obj.\"hang" "3v 9e";
  let string_copy = parser.copy_state state in
  token state "End If" "6s";
  token base_copy "End If" "3k 4- 6k";
  token string_copy "Next" "4s";
  check_indent parser state ~label:"original state" "" 3;
  check_indent parser base_copy ~label:"copied base state" "" 0;
  check_indent parser string_copy ~label:"copied string state" "" 3

let check_mode (parser : _ Mode.t) members =
  if
    parser.name <> "vbscript"
    || Option.is_some parser.language_data
    || not parser.merge_tokens
  then failwith "Unexpected VBScript stream parser metadata";
  check_lines parser tokens;
  check_lines parser indentation;
  check_lines parser members;
  check_copy parser;
  let text =
    match Text.of_code_units [| 0xd800; 0x3a; 0xdc00 |] with
    | Ok text -> text
    | Error _ -> failwith "Invalid code unit fixture"
  in
  check_tokens parser (parser.start_state 3) ~label:"lone surrogates" text
    "1e 2e 3e"

let () =
  check_mode Vbscript.vb_script plain_members;
  check_mode Vbscript.vb_script_asp asp_members
