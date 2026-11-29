(* Token styles and widths derived in Node from @codemirror/legacy-modes
   6.5.5 with @codemirror/streamparser 6.0.0 and @codemirror/language 6.13.1. *)

open Codemirror_ml_legacy_modes
module Stream = Mode.Stream
module Text = Mode.Text
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let mode = Eiffel.eiffel
let stream = Stream.create ~tab_size:4 ~indent_unit:2
let check condition message = if not condition then failwith message
let kw = Some "keyword"
let tag = Some "tag"
let var = Some "variable"
let num = Some "number"
let str = Some "string"
let op = Some "operator"
let comment = Some "comment"

let check_tokens state text expected =
  let stream = stream text in
  List.iter
    (fun (width, style) ->
      let start = Stream.pos stream in
      check (not (Stream.eol stream)) "unexpected end of input";
      Stream.set_start stream start;
      let actual = mode.token stream state in
      let stop = Stream.pos stream in
      check
        (stop = start + width && actual = style)
        (Printf.sprintf "expected %s at %d-%d, got %s at %d-%d"
           (Option.value style ~default:"null")
           start (start + width)
           (Option.value actual ~default:"null")
           start stop))
    expected;
  check (Stream.eol stream) "unexpected remaining input"

let check_line state line expected =
  let expected =
    List.map
      (fun (lexeme, style) -> (Text.length (Mode.text lexeme), style))
      expected
  in
  try check_tokens state (Mode.text line) expected
  with Failure message -> failwith (Printf.sprintf "%S: %s" line message)

let check_fresh line expected = check_line (mode.start_state 2) line expected

let words () =
  let keywords =
    "note across when variant until unique undefine then strip select retry \
     rescue require rename reference redefine prefix once old obsolete loop \
     local like is inspect infix include if frozen from external export ensure \
     end elseif else do creation create check alias agent separate invariant \
     inherit indexing feature expanded deferred class Void True Result \
     Precursor False Current attached detachable as and implies not or"
  in
  String.split_on_char ' ' keywords
  |> List.iter (fun word -> check_fresh word [ (word, kw) ]);
  List.iter
    (fun (word, style) -> check_fresh word [ (word, style) ])
    [
      ("AND", tag);
      ("and!", var);
      ("Class", var);
      ("CLASS", tag);
      ("CURRENT", tag);
      ("void", var);
      ("_X", var);
      ("X0", tag);
      ("ABC_1", tag);
      ("ABC?", var);
      ("__proto__", var);
      ("constructor", var);
      ("toString", var);
      ("propertyIsEnumerable", var);
      ("hasOwnProperty", var);
    ];
  check_fresh "and then or"
    [ ("and", kw); (" ", None); ("then", kw); (" ", None); ("or", kw) ];
  check_fresh "abc1!?" [ ("abc1!", var); ("?", None) ];
  check_fresh "123ABC" [ ("123", num); ("ABC", tag) ]

let numbers () =
  List.iter
    (fun (word, style) -> check_fresh word [ (word, style) ])
    [
      ("0", num);
      ("001", num);
      ("123?", var);
      ("0b101", num);
      ("0B0", num);
      ("0b12", var);
      ("0B", var);
      ("0c7", num);
      ("0C01", num);
      ("0c8", var);
      ("0c", var);
      ("0x12Bc", num);
      ("0XCC", num);
      ("0x", var);
      ("1.", num);
      ("1.2x", num);
      ("12..3", num);
      ("0x.8", num);
      ("1B.2", num);
      ("0C.2!", var);
      ("1.2!", num);
      ("1B.", var);
      ("2x.3", num);
      ("3x.4?", var);
      ("2b.", var);
      ("3.4.", num);
      ("4.5c.7", num);
      ("5.x", num);
      ("6x", var);
    ];
  check_fresh "0xA" [ ("0x", var); ("A", tag) ];
  check_fresh "0xABCD" [ ("0x", var); ("ABCD", tag) ];
  check_fresh "0x1f" [ ("0x1", num); ("f", var) ];
  check_fresh ".7" [ (".", None); ("7", num) ]

let operators_and_utf16 () =
  check_fresh "a:=:== +--= << >> =+-/*^%<>~ :: -- rest 😃"
    [
      ("a", var);
      (":=", op);
      (":=", op);
      ("=", op);
      (" ", None);
      ("+--=", op);
      (" ", None);
      ("<<", op);
      (" ", None);
      (">>", op);
      (" ", None);
      ("=+-/*^%<>~", op);
      (" ", None);
      (":", None);
      (":", None);
      (" ", None);
      ("-- rest 😃", comment);
    ];
  check_fresh "%--" [ ("%--", op) ];
  let whitespace = " \t\u{00a0}\u{2028}\u{feff}" in
  check_tokens (mode.start_state 2)
    (Mode.text (whitespace ^ "\u{0085}é😃+x"))
    [ (5, None); (1, None); (1, None); (1, None); (1, None); (1, op); (1, var) ];
  check_tokens (mode.start_state 2)
    (Result.get_ok (Text.of_code_units [| 0xd800; 0x58; 0xdc00 |]))
    [ (1, None); (1, tag); (1, None) ]

let quotes_and_copies () =
  check_fresh {|"" '' "%"b" '"' "'" "%%"end '%'b' '%%'end|}
    [
      ({|""|}, str);
      (" ", None);
      ("''", str);
      (" ", None);
      ({|"%"b"|}, str);
      (" ", None);
      ({|'"'|}, str);
      (" ", None);
      ({|"'"|}, str);
      (" ", None);
      ({|"%%"|}, str);
      ("end", kw);
      (" ", None);
      ({|'%'b'|}, str);
      (" ", None);
      ("'%%'", str);
      ("end", kw);
    ];
  let double = mode.start_state 2 in
  check_line double {|"open%|} [ ({|"open%|}, str) ];
  mode.blank_line double 2;
  check
    (mode.indent double (Mode.text "end") ~unit_width:2 = None)
    "indent while in a string";
  let double_copy = mode.copy_state double in
  check_line double_copy {|"class|} [ ({|"|}, str); ("class", kw) ];
  check_line double "still 'quoted' --" [ ("still 'quoted' --", str) ];
  check_line double {|stop"and|} [ ({|stop"|}, str); ("and", kw) ];
  check_line double_copy "and --" [ ("and", kw); (" ", None); ("--", comment) ];
  let single = mode.start_state 2 in
  check_line single "'left%" [ ("'left%", str) ];
  let single_copy = mode.copy_state single in
  check_line single "'end" [ ("'", str); ("end", kw) ];
  check_line single_copy {|body"%'|} [ ({|body"%'|}, str) ];
  check_line single_copy "'Current" [ ("'", str); ("Current", kw) ]

let callback_defaults () =
  let state = mode.start_state 2 in
  check (mode.name = "eiffel" && mode.merge_tokens) "mode name and merging";
  check
    (mode.indent state (Mode.text "end") ~unit_width:2 = None)
    "default mode indentation";
  let comment_data =
    match mode.language_data with
    | Some [ Data.Value (key, value) ] -> (
        match Key.equal Mode.comment_tokens key with
        | Some Key.Refl -> value = Mode.{ line = Some "--"; block = None }
        | None -> false)
    | _ -> false
  in
  check comment_data "the only language metadata is the line comment marker";
  let empty = stream Text.empty in
  check
    (mode.token empty state = var && Stream.pos empty = 0)
    "direct base callback at end of line";
  let shifted = stream (Mode.text "0x.8") in
  Stream.set_pos shifted 3;
  check
    (mode.token shifted state = num && Stream.pos shifted = 4)
    "classification uses the entire current token"

let () =
  words ();
  numbers ();
  operators_and_utf16 ();
  quotes_and_copies ();
  callback_defaults ();
  print_endline "Eiffel legacy mode: 5 parity groups passed"
