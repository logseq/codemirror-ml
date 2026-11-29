open Codemirror_ml_streamparser
module Stream = String_stream
module Text = Stream.Text

let text input = Result.get_ok (Text.of_utf8 input)
let units input = Result.get_ok (Text.of_code_units input)
let stream input = Stream.create ~tab_size:4 ~indent_unit:2 input

let check condition message = if not condition then failwith message

let check_text expected value message =
  check (Option.fold ~none:false ~some:(Text.equal expected) value) message

let utf16_cursor () =
  let s = stream (text "\u{1f603}z") in
  check (Stream.sol s && not (Stream.eol s)) "initial cursor";
  check_text (units [| 0xd83d |]) (Stream.peek s) "peek high surrogate";
  check (Stream.pos s = 0) "peek does not advance";
  check_text (units [| 0xd83d |]) (Stream.next s) "read high surrogate";
  check (Stream.pos s = 1) "advance one code unit";
  Stream.set_start s 1;
  check_text (units [| 0xde03 |]) (Stream.next s) "read low surrogate";
  check (Text.equal (Stream.current s) (units [| 0xde03 |]))
    "token can contain a lone surrogate";
  Stream.back_up s 1;
  check (Stream.skip_to s (text "z") && Stream.pos s = 2) "skip to z";
  Stream.skip_to_end s;
  check (Stream.eol s && Stream.peek s = None && Stream.next s = None)
    "end of line"

let cursor_bounds () =
  let s = stream (text "abc") in
  Stream.back_up s 2;
  check (Stream.pos s = -2 && Stream.peek s = None) "negative cursor";
  check_text (text "") (Stream.next s) "negative next returns empty text";
  check (Stream.pos s = -1) "negative next advances";
  check
    (Stream.match_string ~consume:false s (text "c"))
    "negative string-match position is relative to the end";
  check (Stream.skip_to s (text "ab") && Stream.pos s = 0)
    "indexOf clamps a negative start to zero";
  check (not (Stream.skip_to s (text "missing")) && Stream.pos s = 0)
    "failed skip leaves cursor alone";
  Stream.set_start s (-2);
  Stream.set_pos s 100;
  check (Text.equal (Stream.current s) (text "bc")) "current uses slice";
  check (Stream.skip_to s (text "") && Stream.pos s = 3)
    "skip to empty string clamps at end";
  Stream.set_start s 4;
  check (Text.equal (Stream.current s) (text "")) "empty backwards slice";
  Stream.set_string s (text "wxyz");
  Stream.set_indent_unit s 3;
  check (Stream.indent_unit s = 3) "indent unit field can be changed";
  check_text (text "z") (Stream.peek s) "changing the line preserves the cursor"

let substring_search () =
  let s = stream (text "ababababaca😃z") in
  check (Stream.skip_to s (text "ababaca") && Stream.pos s = 4)
    "find the first overlapping multi-unit pattern";
  check (not (Stream.skip_to s (text "abababa")) && Stream.pos s = 4)
    "repeated prefix miss leaves cursor alone";
  check (Stream.skip_to s (units [| 0xde03; 122 |]) && Stream.pos s = 12)
    "matches can start inside a surrogate pair";
  Stream.set_pos s 5;
  check (not (Stream.skip_to s (text "ababaca")) && Stream.pos s = 5)
    "search begins at the cursor"

let eat_matchers () =
  let s = stream (text "aaX") in
  check (Stream.eat s (Stream.String (text "aa")) = None)
    "eat matches a single code unit";
  check_text (text "a") (Stream.eat s (Stream.String (text "a"))) "literal eat";
  check
    (Stream.eat_while s (Stream.Predicate (Text.equal (text "a")))
    && Stream.pos s = 2)
    "eat_while stops before the first unmatched code unit";
  let test_calls = ref 0 in
  let test =
    Stream.Regexp_test
      (fun input ->
        incr test_calls;
        Text.equal input (text "X"))
  in
  check_text (text "X") (Stream.eat s test) "regexp eat";
  check (Stream.eat s test = None && !test_calls = 1)
    "regexp is not invoked for empty input";
  check (Stream.eat_while s (Stream.String (text "")) && Stream.pos s = 4)
    "eat empty advances once and the empty string ends eat_while"

let whitespace () =
  let s = stream (text "\t\r\n\u{00a0}\u{1680}\u{200a}\u{2028}\u{feff}\u{0085}") in
  check (Stream.eat_space s && Stream.pos s = 8)
    "consume ECMAScript whitespace and line terminators";
  check (not (Stream.eat_space s) && Stream.pos s = 8)
    "U+0085 is outside ECMAScript whitespace";
  let s = stream (text "\u{180e} ") in
  check (not (Stream.eat_space s) && Stream.indentation s = 0)
    "U+180E is outside ECMAScript whitespace"

let visual_columns () =
  let s = stream (text " \t\u{00a0}\u{1f603}q") in
  check (Stream.indent_unit s = 2) "preserve configured indent unit";
  check (Text.equal (Stream.string s) (text " \t\u{00a0}\u{1f603}q"))
    "preserve input";
  check (Stream.indentation s = 5) "indentation expands tabs";
  Stream.set_pos s 6;
  check (Stream.column s = 0) "column uses start";
  Stream.set_start s 3;
  check (Stream.column s = 5) "column expands a tab";
  Stream.set_start s 5;
  check (Stream.column s = 7) "supplementary character spans two columns";
  Stream.set_start s 1;
  check (Stream.column s = 7) "column cache only moves forward";
  check (Stream.indentation s = 5) "indentation ignores cursor and token start";
  Stream.set_string s (text "  w");
  check (Stream.indentation s = 2) "changing the line invalidates indentation";
  check (Stream.column s = 7) "changing the line preserves the token-column cache";
  let s = Stream.create ~override_indent:0 ~tab_size:4 ~indent_unit:2 (text "\t") in
  check (Stream.indentation s = 0) "explicit zero overrides indentation"

let literal_matching () =
  let s = stream (text "İB\u{1f603}") in
  check (not (Stream.match_string s (text "i")) && Stream.pos s = 0)
    "exact match is case-sensitive";
  let lowercase input =
    if Text.equal input (text "İB") || Text.equal input (text "İb") then
      text "i\u{0307}b"
    else input
  in
  check (Stream.match_string ~consume:false ~lowercase s (text "İb"))
    "literal lookahead with the caller's Unicode lowercase";
  check (Stream.pos s = 0) "lookahead keeps the cursor";
  check
    (Stream.match_string ~lowercase s (text "İb") && Stream.pos s = 2)
    "length-changing lowercase consumes the original pattern length";
  check
    (Stream.match_string s (text "\u{1f603}") && Stream.pos s = 4)
    "literal match consumes two code units for a supplementary character";
  check (Stream.match_string s (text "") && Stream.pos s = 4) "empty literal"

let regexp_matching () =
  let s = stream (text "xaby") in
  Stream.set_pos s 1;
  let regexp index first =
    fun input ->
      check (Text.equal input (text "aby")) "regexp receives the suffix";
      Some Stream.{ index; first = text first; result = [ Some "b"; None ] }
  in
  let captures = Some [ Some "b"; None ] in
  check (Stream.match_regexp s (regexp (Some 1) "b") = None)
    "reject a nonzero match index";
  check (Stream.pos s = 1) "rejected regexp does not consume";
  check (Stream.match_regexp ~consume:false s (regexp None "b") = captures)
    "global matches without an index retain the result";
  check (Stream.pos s = 1) "regexp lookahead does not consume";
  check (Stream.match_regexp s (regexp (Some 0) "") = captures)
    "zero-length regexp accepts its result";
  check (Stream.pos s = 1) "zero-length regexp does not consume";
  check
    (Stream.match_regexp s (regexp None "b") = captures && Stream.pos s = 2)
    "a global result consumes the length of its first match"

let () =
  let cases =
    [
      ("UTF-16 cursor", utf16_cursor);
      ("cursor bounds", cursor_bounds);
      ("substring search", substring_search);
      ("eat matchers", eat_matchers);
      ("whitespace", whitespace);
      ("visual columns", visual_columns);
      ("literal matching", literal_matching);
      ("regexp matching", regexp_matching);
    ]
  in
  List.iter
    (fun (name, run) ->
      try run () with Failure message -> failwith (name ^ ": " ^ message))
    cases;
  Printf.printf "Streamparser: %d cases passed\n" (List.length cases)
