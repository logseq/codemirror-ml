(* Token traces sampled from @codemirror/legacy-modes 6.5.5, mode/solr, and
   @codemirror/language 6.13.1 StringStream. See SPEC.md. *)

open Codemirror_ml_legacy_modes
module Stream = Mode.Stream
module Text = Mode.Text

let mode = Solr.solr
let text = Mode.text
let stream = Stream.create ~tab_size:8 ~indent_unit:4
let start () = mode.start_state 4
let operator = Some "operator"
let string = Some "string"
let property = Some "propertyName"
let number = Some "number"
let check condition message = if not condition then failwith message

let expect label state input tokens =
  let cursor = stream input in
  List.iter
    (fun (width, expected_style) ->
      let offset = Stream.pos cursor in
      Stream.set_start cursor offset;
      let actual_style = mode.token cursor state in
      let stop = Stream.pos cursor in
      if stop <> offset + width || actual_style <> expected_style then
        failwith
          (Printf.sprintf "%s at %d: expected width %d (%s), got %d (%s)" label
             offset width
             (Option.value ~default:"null" expected_style)
             (stop - offset)
             (Option.value ~default:"null" actual_style)))
    tokens;
  check (Stream.pos cursor = Text.length input) (label ^ ": omitted input")

let line label state input tokens = expect label state (text input) tokens

let lexical_traces () =
  let state = start () in
  line "operators" state "OR: AND NOT TO or: or| ||| &&& !+-*?~^"
    ([
       (2, operator);
       (1, None);
       (1, None);
       (3, operator);
       (1, None);
       (3, operator);
       (1, None);
       (2, operator);
       (1, None);
       (2, property);
       (1, None);
       (1, None);
       (2, string);
       (1, operator);
       (1, None);
       (2, operator);
       (1, operator);
       (1, None);
       (2, operator);
       (1, operator);
       (1, None);
     ]
    @ List.init 7 (fun _ -> (1, operator)));
  line "punctuation" state "a\u{0085}\u{180e}\u{200b}\000:()[]{}\\,a/b'c:"
    ([ (5, property) ]
    @ List.init 8 (fun _ -> (1, None))
    @ [ (6, property); (1, None) ]);
  line "ECMAScript whitespace" state
    "\t \n\
     \011\012\r\u{00a0}\u{1680}\u{2000}\u{200a}\u{2028}\u{2029}\u{202f}\u{205f}\u{3000}\u{feff}a"
    [ (16, None); (1, string) ];
  let surrogate_units =
    [| 0xd83d; 0xde42; 0x3a; 0xd800; 0xdc00; 0x20; 0xd800; 0x3a; 0xdc00 |]
  in
  expect "surrogate pairs and lone surrogates" state
    (Result.get_ok (Text.of_code_units surrogate_units))
    [
      (2, property);
      (1, None);
      (2, string);
      (1, None);
      (1, property);
      (1, None);
      (1, string);
    ];
  line "signs split exponential spellings" state "-1 +0 1e+21 1e-7 1e6 1E6"
    [
      (1, operator);
      (1, number);
      (1, None);
      (1, operator);
      (1, number);
      (1, None);
      (2, string);
      (1, operator);
      (2, number);
      (1, None);
      (2, string);
      (1, operator);
      (1, number);
      (1, None);
      (3, string);
      (1, None);
      (3, string);
    ]

let number_traces () =
  let classify style words =
    List.iter
      (fun word ->
        line word (start ()) (word ^ ":")
          [ (String.length word, style); (1, None) ])
      words
  in
  classify number
    [
      "0";
      "2.5";
      "Infinity";
      "NaN";
      "1000000";
      "0.000001";
      "0.0000010000000000000002";
      "0.0000012345678901234567";
      "999999999999999900000";
      "100000000000000000000";
      "100000000000000020000";
      "100000000000000030000";
      "1.0000000000000002";
      "1.0000000000000004";
      "1.2345678901234567";
      "2.2250738585072014";
      "100000000000000.12";
      "100000000000000.38";
      "9007199254740991";
      "9007199254740992";
      "9007199254740994";
      "18014398509481984";
    ];
  classify property
    [
      "0.0";
      "01";
      "00.1";
      "1.";
      ".5";
      "1.20";
      "1,2";
      "1_000";
      "0x10";
      "123a";
      "infinity";
      "nan";
      "InfinitY";
      "1e6";
      "0.0000009999999999999999";
      "0.0000001";
      "999999999999999990000";
      "1000000000000000000000";
      "100000000000000010000";
      "100000000000000016384";
      "1.0000000000000001";
      "1.0000000000000003";
      "1.2345678901234568";
      "1.9999999999999999";
      "100000000000000.13";
      "100000000000000.125";
      "100000000000000.37";
      "9007199254740993";
      "18014398509481983";
      "18014398509481985";
      "0.0000010000000000000001";
      "0.0000010000000000000003";
      "0.000000000000000000000000000000000001";
    ]

let quote_traces () =
  let state = start () in
  line "escaped quotes" state "\"a\\\"b\": \"he said \\\"hi\\\"\":"
    [ (6, string); (1, None); (1, None); (16, string); (1, None) ];
  line "unterminated quote" state "\"unterminated" [ (13, string) ];
  line "base after unterminated quote" state "f:" [ (1, property); (1, None) ];
  line "even terminal backslashes" state
    ("\"even" ^ String.make 2 '\\')
    [ (7, string) ];
  line "base after an even run" state "g:" [ (1, property); (1, None) ];
  line "odd terminal backslashes" state
    ("\"odd" ^ String.make 3 '\\')
    [ (7, string) ];
  mode.blank_line state 16;
  line "continuation eats leading whitespace" state "\t\u{00a0}rest\"f:"
    [ (2, None); (5, string); (1, property); (1, None) ];
  line "escaped final quote" state "\"tail\\\"" [ (7, string) ];
  line "escaped final quote is not a terminal backslash" state "field:"
    [ (5, property); (1, None) ]

let callback_traces () =
  check (mode.name = "solr") "name";
  check (Option.is_none mode.language_data) "no typed metadata";
  check mode.merge_tokens "default token merging";
  let state = start () in
  let base_copy = mode.copy_state state in
  line "enter continuation" state "\"starts\\" [ (8, string) ];
  let copy = mode.copy_state state in
  check
    (mode.indent state (text "]") ~unit_width:8 = None)
    "default indent is unhandled";
  check
    (mode.indent base_copy (text "plain") ~unit_width:2 = None)
    "base indent is unhandled";
  line "base copy is isolated from entering continuation" base_copy "field:"
    [ (5, property); (1, None) ];
  line "whitespace-only continuation" state "  " [ (2, None) ];
  line "continuation survives another backslash" state "continues\\"
    [ (10, string) ];
  line "original closes independently" state "closes\" k:"
    [ (7, string); (1, None); (1, property); (1, None) ];
  line "copy retained continuation" copy "left\" end:"
    [ (5, string); (1, None); (3, property); (1, None) ];
  line "original stayed in base" state "next:" [ (4, property); (1, None) ];
  let eol = stream Text.empty in
  let state = mode.start_state 0 in
  line "enter continuation before direct EOL" state "\"open\\" [ (6, string) ];
  check
    (mode.token eol state = string && Stream.pos eol = 0)
    "direct end-of-line call in continuation";
  line "direct EOL clears continuation" state "field:"
    [ (5, property); (1, None) ];
  check
    (mode.token eol state = string && Stream.pos eol = 0)
    "direct end-of-line call in base"

let () =
  lexical_traces ();
  number_traces ();
  quote_traces ();
  callback_traces ()
