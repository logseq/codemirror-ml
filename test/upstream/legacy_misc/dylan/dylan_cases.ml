(* Expected callbacks were captured from @codemirror/legacy-modes 6.5.5,
   mode/dylan.js at cee55a6909d5497a48960d19ed7d53ce8e5d59a7, with
   @codemirror/streamparser 6.0.0. *)

open Codemirror_ml_legacy_modes
module Stream = Mode.Stream
module Text = Mode.Text
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let parser = Dylan.dylan
let text = Mode.text
let check condition message = if not condition then failwith message

let expect_spans state input expected =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 input in
  let show_style = Option.value ~default:"<none>" in
  let rec loop = function
    | [] -> check (Stream.eol stream) "additional tokens"
    | (expected_stop, expected_style) :: rest ->
        check (not (Stream.eol stream)) "missing token";
        let start = Stream.pos stream in
        Stream.set_start stream start;
        let style = parser.token stream state in
        let stop = Stream.pos stream in
        if stop <> expected_stop || style <> expected_style then
          failwith
            (Printf.sprintf
               "At %d expected %s ending at %d, got %s ending at %d" start
               (show_style expected_style)
               expected_stop (show_style style) stop);
        loop rest
  in
  loop expected

let expect_line state pieces =
  let input = String.concat "" (List.map fst pieces) |> text in
  let _, expected =
    List.fold_left_map
      (fun start (value, style) ->
        let stop = start + Text.length (text value) in
        (stop, (stop, style)))
      0 pieces
  in
  expect_spans state input expected

let styled value style = (value, Some style)
let unstyled value = (value, None)
let space = unstyled " "
let keyword value = styled value "keyword"
let def value = styled value "def"
let builtin value = styled value "builtin"
let var value = styled value "variable"
let standard value = styled value "variableName.standard"
let atom value = styled value "atom"
let tag value = styled value "tag"
let constant value = styled value "variableName.constant"
let op value = styled value "operator"
let punctuation value = styled value "punctuation"
let bracket value = styled value "bracket"
let number value = styled value "number"
let error value = styled value "error"
let comment value = styled value "comment"
let quoted value = styled value "string"

let base_tokens () =
  let state = parser.start_state 2 in
  expect_line state
    [
      def "define";
      space;
      def "method";
      space;
      keyword "end";
      op "-";
      keyword "if";
      space;
      keyword "end";
      var "less";
      space;
      def "define";
      var "Thing";
      space;
      var "METHOD";
      space;
      unstyled "with-lock";
      space;
      unstyled "without-io";
      space;
      var "with-";
      space;
      var "with-5";
    ];
  expect_line state
    [
      def "class";
      space;
      def "C-struct";
      space;
      def "C-address";
      space;
      def "generic";
      space;
      def "variable";
      space;
      def "constant";
      space;
      def "table";
      space;
      keyword "slot";
      space;
      keyword "virtual";
      space;
      keyword "else";
      space;
      builtin "break";
      space;
      builtin "error";
      space;
      builtin "signal";
    ];
  expect_line state
    [
      atom "?:";
      space;
      tag "<foo>";
      space;
      standard "*bar*";
      space;
      constant "$baz";
      space;
      tag "<a>b>";
      space;
      standard "*x*y*";
      space;
      atom "$one:";
      space;
      atom "<x>:";
      space;
      atom "*y*:";
      space;
      atom "with-io:";
    ];
  expect_line state
    [
      standard "!";
      var "alpha";
      space;
      standard "?";
      var "foo";
      space;
      standard "@";
      var "bar";
      space;
      standard "%";
      var "qux";
      space;
      op "<";
      var "x";
      space;
      op "*";
      var "foo";
      space;
      standard "$";
      space;
      standard ": ";
      standard ":word;";
      space;
      op ":=";
      space;
      punctuation "::";
      space;
      tag ":<foo>";
      space;
      atom ":name:";
      space;
      atom "foo:";
      op ":<";
      op "<";
      space;
      op ":/";
    ];
  expect_line state
    [
      number "0";
      space;
      number "-7";
      space;
      number "+8";
      space;
      number ".";
      space;
      number "-.";
      space;
      number "+.";
      space;
      number "1.";
      space;
      number ".5";
      space;
      number "12";
      var "es";
      space;
      number "12s-9";
      space;
      number "3.4X+5";
      space;
      number "6D2";
      space;
      number "1";
      var "ee5";
      space;
      number "2";
      var "e-";
      space;
      op "+";
      space;
      op "-";
      space;
      op "/";
    ];
  expect_line state
    [
      number "#b10";
      number "2";
      space;
      number "#xFe8";
      var "Z";
      space;
      number "#o7";
      number "8";
      space;
      number "#b";
      space;
      number "#x";
      space;
      number "#o";
      space;
      error "#B";
      number "10";
      space;
      error "#XAB";
      space;
      error "#O";
      number "7";
      space;
      atom "#t";
      var "ale";
      space;
      atom "#F";
      space;
      atom "#ALL-KEYS";
      space;
      atom "#include";
      space;
      atom "#key";
      space;
      atom "#next";
      space;
      atom "#rest";
      space;
      error "#abc";
      space;
      atom "#f";
      var "oo";
      space;
      error "#zrest";
      space;
      error "#";
    ];
  expect_line state
    [
      punctuation "##";
      space;
      bracket "#[";
      bracket "]";
      space;
      bracket "#(";
      bracket ")";
      space;
      bracket "[";
      bracket "]";
      bracket "(";
      bracket ")";
      bracket "{";
      bracket "}";
      space;
      punctuation ",";
      space;
      op "~";
      space;
      op "~=";
      space;
      op "~==";
      space;
      op "~==";
      op "=";
      space;
      op "+";
      space;
      op "-";
      space;
      op "*";
      space;
      op "/";
      space;
      op "^";
      space;
      op "=";
      space;
      op "<";
      space;
      op ">";
      space;
      op "&";
      space;
      op "|";
      space;
      standard "!";
      op "=";
    ];
  expect_line state
    [
      op "/";
      space;
      comment "/* body /* nested */ other */";
      space;
      op "+";
      space;
      comment "// ignore";
    ];
  expect_line state
    [
      quoted "#\"symbol\"";
      space;
      quoted "\"escaped\\\"quote\"";
      space;
      quoted "'single'";
    ]

let utf16_tokens () =
  let state = parser.start_state 2 in
  let input =
    Text.concat
      [
        text "\t\u{00a0}\u{1f642} é ";
        Result.get_ok (Text.of_code_units [| 0xd800 |]);
        text "z A9 abc-4 1a hasOwnProperty constructor toString";
      ]
  in
  expect_spans state input
    [
      (2, None);
      (3, Some "variableName.standard");
      (4, Some "variableName.standard");
      (5, None);
      (6, Some "variableName.standard");
      (7, None);
      (8, Some "variableName.standard");
      (9, Some "variable");
      (10, None);
      (12, Some "variable");
      (13, None);
      (18, Some "variable");
      (19, None);
      (20, Some "number");
      (21, Some "variable");
      (22, None);
      (36, Some "variable");
      (37, None);
      (48, Some "variable");
      (49, None);
      (57, Some "variable");
    ]

let continuation () =
  let state = parser.start_state 2 in
  expect_line state [ comment "/* outer /* nested" ];
  parser.blank_line state 2;
  let copy = parser.copy_state state in
  (* Nested depth and delimiter lookbehind reset between callbacks. *)
  expect_line state
    [ unstyled "  "; comment "*/"; space; keyword "let"; space; var "x" ];
  expect_line copy [ comment "still in comment" ];
  expect_line copy [ comment "*/"; space; var "x" ];
  expect_line state [ comment "/* ending*" ];
  expect_line state [ comment "/still in comment */"; space; keyword "let" ];
  expect_line state [ comment "/*/" ];
  expect_line state [ comment "still comment */"; space; var "x" ];
  expect_line state [ comment "/* /*/ still-comment */"; space; def "variable" ];
  expect_line state [ quoted "\"open\\" ];
  let copy = parser.copy_state state in
  parser.blank_line state 2;
  expect_line state [ unstyled "  "; quoted "continued\""; space; keyword "if" ];
  expect_line copy [ quoted "continued\""; space; keyword "if" ];
  expect_line state [ quoted "'open" ];
  expect_line state [ var "after" ];
  expect_line state [ quoted "'backslash\\\\" ];
  expect_line state [ var "after" ];
  expect_line state [ quoted "'single\\" ];
  let copy = parser.copy_state state in
  expect_line state [ quoted "continued'"; space; keyword "if" ];
  expect_line copy [ quoted "continued'"; space; keyword "if" ]

let configuration () =
  let state = parser.start_state 2 in
  let language_data = Option.get parser.language_data in
  let get (type a) (key : a Key.t) : a option =
    let unpack : Data.value -> a option =
     fun (Data.Value (value_key, value)) ->
      match Key.equal value_key key with
      | Some Refl -> Some value
      | None -> None
    in
    List.find_map unpack language_data
  in
  check
    (parser.name = "dylan" && parser.merge_tokens)
    "mode name and merge default";
  check
    (get Mode.comment_tokens
    = Some { line = None; block = Some { open_ = "/*"; close = "*/" } })
    "block comment metadata";
  check
    (List.length language_data = 1)
    "language data contains only comment tokens";
  check (get Mode.electric_input = None) "no electric metadata";
  check (get Mode.indent_on_input = None) "no indent-on-input metadata";
  check
    (parser.indent state (text "end method") ~unit_width:2 = None)
    "default indent";
  expect_line state [ comment "/* open" ];
  check
    (parser.indent state (text "  */") ~unit_width:4 = None)
    "default indent in comment";
  expect_line state [ unstyled "  "; comment "*/" ]

let () =
  List.iter
    (fun (name, test) ->
      try test () with Failure why -> failwith (name ^ ": " ^ why))
    [
      ("base tokenizer", base_tokens);
      ("UTF-16 offsets", utf16_tokens);
      ("multiline state and copies", continuation);
      ("mode configuration", configuration);
    ];
  print_endline "Dylan: 4 upstream-derived case groups passed"
