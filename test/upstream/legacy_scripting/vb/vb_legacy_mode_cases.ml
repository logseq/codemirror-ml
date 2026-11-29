(* Supplemental cases from the pinned vb.js and StringStream, described in README.md. *)

module Legacy = Codemirror_ml_legacy_modes
module Mode = Legacy.Mode
module Stream = Mode.Stream
module Text = Mode.Text
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let vb = Legacy.Vb.vb

let equal case expected actual =
  if actual <> expected then
    failwith (Printf.sprintf "%s: expected %S, got %S" case expected actual)

let label = function
  | Some "keyword" -> "k"
  | Some "variable" -> "v"
  | Some "operator" -> "o"
  | Some "error" -> "e"
  | Some "number" -> "n"
  | Some "string" -> "s"
  | Some "comment" -> "c"
  | None -> "-"
  | Some style -> failwith ("Unexpected VB style: " ^ style)

let step stream state =
  let start = Stream.pos stream in
  Stream.set_start stream start;
  let style = vb.token stream state in
  let width = Stream.pos stream - start in
  if width <= 0 then failwith "VB token did not consume input";
  label style ^ string_of_int width

let tokens_from stream state =
  let rec loop acc =
    if Stream.eol stream then String.concat " " (List.rev acc)
    else loop (step stream state :: acc)
  in
  loop []

let tokenize state text =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 text in
  if Stream.eol stream then vb.blank_line state 2;
  tokens_from stream state

let indent state text width =
  match vb.indent state (Mode.text text) ~unit_width:width with
  | Some indent -> indent
  | None -> failwith "VB should always return a defined indentation"

let check_indent name state text width expected =
  let actual = indent state text width in
  if actual <> expected then
    failwith
      (Printf.sprintf "%s: indent for %S: expected %d, got %d" name text
         expected actual)

(* The final fields are oracle results at width 3 for ordinary input and
   for a middle or closing keyword. *)
let cases =
  [
    ( "ASCII word boundaries and operators",
      [
        ( "Dim value_2 As InTeGeR = foo.Bar ANDALSO isnot Like nothing",
          "k3 -1 v7 -1 k2 -1 k7 -1 -1 -1 v3 v4 -1 o7 -1 o5 -1 o4 -1 k7",
          0,
          -3 );
        ( "andalso and AndAlSo42 isnot is is_not orelse OR Or_",
          "o7 -1 o3 -1 v9 -1 o5 -1 o2 -1 v6 -1 o6 -1 o2 -1 v3",
          0,
          -3 );
        ( "#If #if9 #Region #region_ #end #endless #const #nope",
          "k3 -1 e1 v3 -1 k7 -1 e1 v7 -1 k4 -1 e1 v7 -1 k6 -1 e1 v4",
          0,
          -3 );
        ( "IFé THENſ if_ ifK Kelvin λ𝄞",
          "k2 e1 -1 k4 e1 -1 v3 -1 k2 e1 -1 e1 v5 -1 e1 e1 e1",
          6,
          3 );
        ("\t ﻿' comment \"[()] 😀", "-3 c18", 6, 3);
      ] );
    ( "numeric ordering and suffixes",
      [
        ( "1 1f 1FjL 4jl 0 0x 0X 0L 0j 012 00l 000",
          "n1 -1 n1 v1 -1 n4 -1 n3 -1 n1 -1 e1 v1 -1 e1 v1 -1 n2 -1 n1 v1 -1 \
           e1 n2 -1 e1 n2 -1 e1 e1 n1",
          0,
          -3 );
        ( ".5fJ 12.5fJ 12.FJ 12.fJ 12.J 01.2 00. 4.1L 1e4",
          "n4 -1 n6 -1 n5 -1 n3 v2 -1 n4 -1 n4 -1 n3 -1 n3 v1 -1 n1 v2",
          0,
          -3 );
        ( "&HfFl &o701l &O78 &hG &O9 &H1z &oX &H &O",
          "n5 -1 n6 -1 n3 n1 -1 o1 v2 -1 o1 v2 -1 n3 v1 -1 o1 v2 -1 o1 v1 -1 \
           o1 v1",
          0,
          -3 );
        ( "123..5 1...2 0.. .f ... .0J .2Fj 3.4Jj",
          "n4 n2 -1 n2 e3 -1 n2 e2 v2 -1 e2 e2 n3 -1 n4 -1 n4 v1",
          0,
          -3 );
      ] );
    ( "operator and delimiter precedence",
      [
        ( "//= >>= <<= **= += -= *= %= /= &= |= ^=",
          "-3 -1 -3 -1 -3 -1 -3 -1 -2 -1 -2 -1 -2 -1 -2 -1 -2 -1 -2 -1 -2 -1 -2",
          0,
          -3 );
        ( "== <> <= >= << >> // ** + - * / % & \\ | ^ ~ < > !",
          "o2 -1 o2 -1 o2 -1 o2 -1 o2 -1 o2 -1 o2 -1 o2 -1 o1 -1 o1 -1 o1 -1 \
           o1 -1 o1 -1 o1 -1 o1 -1 o1 -1 o1 -1 o1 -1 o1 -1 o1 -1 o1",
          0,
          -3 );
        ( "= @ , : ` ; [({}]) ? $",
          "-1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 e1 -1 e1",
          0,
          -3 );
        ( "<<== &&= => != := ~= .+ .? .",
          "-3 -1 -1 o1 -2 -1 -1 o1 -1 o1 -1 -1 -1 -1 -1 o1 -1 -1 e2 -1 e2 -1 e1",
          0,
          -3 );
      ] );
    ( "period token grouping and state",
      [
        ( "foo.bar.Baz .Dim .bar . .9 .123 ._ .[ .) .@",
          "v3 v4 v4 -1 e4 -1 v4 -1 e2 n2 -1 n4 -1 v2 -1 e2 -1 e2 -1 e2",
          0,
          -3 );
        ("o.End .Do .If x", "v1 e4 -1 e3 -1 e3 -1 v1", 0, -6);
        ("foo.\tbar .' comment \"", "v3 e2 v3 -1 e12", 0, -6);
      ] );
    ( "ordinary strings and continuations",
      [
        ( "\"one'two\" \"a\"\"b\" \"\" \"😀\" \"unterminated",
          "s9 -1 s3 s3 -1 s2 -1 s4 -1 s13",
          0,
          -3 );
        ("end \"same line\"", "k3 -1 s11", 0, -9);
        ("x.\"open\" (If)", "v1 e12", 0, -9);
        ("", "", 0, -9);
        ("still string even .\" and ' quotes", "s33", 0, -9);
        ("﻿end", "s4", 0, -9);
      ] );
    ( "indentation transitions and blank lines",
      [
        ("Class C", "k5 -1 v1", 3, 0);
        ("  Sub f()", "-2 k3 -1 v1 -1 -1", 6, 3);
        ("\tDo While ready", "-1 k2 -1 k5 -1 v5", 9, 6);
        ("\tDo While ready If next", "-1 k2 -1 k5 -1 v5 -1 k2 -1 k4", 12, 9);
        ("", "", 12, 9);
        ("   ", "-3", 12, 9);
        ("Else Case Catch Finally", "k4 -1 k4 -1 k5 -1 k7", 12, 9);
        ("Loop Next", "k4 -1 k4", 6, 3);
        ("[{(", "-1 -1 -1", 15, 12);
        ("])}", "-1 -1 -1", 6, 3);
        ("End Sub", "k3 -1 k3", 3, 0);
        ("End Class", "k3 -1 k5", 0, -3);
        ("End End", "k3 -1 k3", 0, -15);
        ("For i = 1 To 2", "k3 -1 v1 -1 -1 -1 n1 -1 k2 -1 n1", 0, -15);
        ("NEXT", "k4", 0, -18);
        ("Do", "k2", 0, -15);
        ("If True Then", "k2 -1 k4 -1 k4", 0, -12);
      ] );
  ]

let check_lines () =
  List.iter
    (fun (name, lines) ->
      let state = vb.start_state 2 in
      List.iter
        (fun (source, tokens, ordinary, middle_or_closing) ->
          let case = Printf.sprintf "%s with %S" name source in
          equal case tokens (tokenize state (Mode.text source));
          List.iter
            (fun input -> check_indent case state input 3 ordinary)
            [ ""; "Case_"; "end2"; "Next_"; "\226\128\139End" ];
          List.iter
            (fun input -> check_indent case state input 3 middle_or_closing)
            [ " ﻿eLsEiF \t"; "EnD Class"; " LoOp"; "Next"; "Case!"; "Catché" ])
        lines)
    cases

let completion =
  String.split_on_char ' '
    (String.concat " "
       [
         "class module sub enum select while if function get set property try";
         "structure synclock using with else elseif case catch finally next \
          loop";
         "and andalso or orelse xor in not is isnot like #const #else #elseif";
         "#end #if #region addhandler addressof alias as byref byval cbool \
          cbyte";
         "cchar cdate cdbl cdec cint clng cobj compare const continue csbyte";
         "cshort csng cstr cuint culng cushort declare default delegate dim";
         "directcast each erase error event exit explicit false for friend";
         "gettype goto handles implements imports infer inherits interface";
         "isfalse istrue lib me mod mustinherit mustoverride my mybase myclass";
         "namespace narrowing new nothing notinheritable notoverridable of off";
         "on operator option optional out overloads overridable overrides";
         "paramarray partial private protected public raiseevent readonly redim";
         "removehandler resume return shadows shared static step stop strict";
         "then throw to true trycast typeof until until when widening \
          withevents";
         "writeonly object boolean char string byte sbyte short ushort int16";
         "uint16 integer uinteger int32 uint32 long ulong int64 uint64 decimal";
         "single double float date datetime intptr uintptr";
       ])

let find_data : type a. a Key.t -> Mode.metadata -> a option =
 fun key data ->
  List.find_map
    (fun (Data.Value (candidate, value)) : a option ->
      match Key.equal key candidate with
      | Some Key.Refl -> Some value
      | None -> None)
    data

let check_metadata_and_vocabulary () =
  equal "mode name" "vb" vb.name;
  let data = Option.get vb.language_data in
  let comment : Mode.comment_tokens = { line = Some "'"; block = None } in
  assert (find_data Mode.comment_tokens data = Some comment);
  assert (find_data Mode.close_brackets data = Some [ "("; "["; "{"; "\"" ]);
  assert (find_data Mode.autocomplete data = Some completion);
  assert (find_data Mode.electric_input data = None);
  assert (find_data Mode.indent_on_input data = None);
  assert (find_data Data.word_chars data = None);
  assert (List.length data = 3);
  List.iteri
    (fun index word ->
      List.iter
        (fun spelling ->
          let state = vb.start_state 8 in
          let style = if index >= 23 && index <= 32 then "o" else "k" in
          equal word
            (style ^ string_of_int (String.length spelling))
            (tokenize state (Mode.text spelling));
          let level =
            if index < 16 then 1
            else if index < 21 then 0
            else if index <= 22 then -1
            else 0
          in
          check_indent word state "End" 5 ((level - 1) * 5))
        [ word; String.uppercase_ascii word ])
    completion

let check_state_copies () =
  let line = Mode.text "Do While If" in
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 line in
  let state = vb.start_state 2 in
  equal "Do sets a pending opener" "k2" (step stream state);
  let branch = vb.copy_state state in
  equal "While consumes the pending opener" "-1" (step stream state);
  equal "While consumes the pending opener" "k5" (step stream state);
  check_indent "original after While" state "" 2 2;
  let branch_stream = Stream.create ~tab_size:4 ~indent_unit:2 line in
  Stream.set_pos branch_stream 2;
  equal "copied state resumes at the same position" "-1 k5 -1 k2"
    (tokens_from branch_stream branch);
  check_indent "branch after If" branch "" 2 4;
  check_indent "original after branch advances" state "" 2 2;
  equal "original enters continued string" "e3"
    (tokenize state (Mode.text ".\"x"));
  let continued = vb.copy_state state in
  equal "original keeps continued string" "s3"
    (tokenize state (Mode.text "End"));
  equal "copy keeps continued string" "s3"
    (tokenize continued (Mode.text "End"));
  equal "independent branch stays in code" "k3"
    (tokenize branch (Mode.text "End"));
  check_indent "original after branch exits the block" state "" 2 2

let check_utf16_and_long_lookahead () =
  let state = vb.start_state 2 in
  let units = [| 0xd800; 0x20; 0x22; 0xdc00; 0x22; 0x20; 0x2e; 0xdfff |] in
  let text = Result.get_ok (Text.of_code_units units) in
  equal "unpaired surrogates" "e1 -1 s3 -1 e2" (tokenize state text);
  (* An initial run of zeros without a decimal point consumes one code unit per
     call. A pass over each remaining suffix would be quadratic. *)
  let line = Mode.text (String.make 20_000 '0') in
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 line in
  for _ = 1 to 19_999 do
    equal "leading zero" "e1" (step stream state)
  done;
  equal "last zero" "n1" (step stream state);
  assert (Stream.eol stream)

let () =
  check_lines ();
  check_metadata_and_vocabulary ();
  check_state_copies ();
  check_utf16_and_long_lookahead ()
