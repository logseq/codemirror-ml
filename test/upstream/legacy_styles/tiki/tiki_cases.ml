(* Expected callback results from @codemirror/legacy-modes 6.5.5 and
   @codemirror/streamparser 6.0.0. See spec.md for the upstream revision. *)

module Mode = Codemirror_ml_legacy_modes.Mode
module Stream = Mode.Stream
module Text = Stream.Text

let parser = Codemirror_ml_legacy_modes.Tiki.tiki
let text = Mode.text

let units input =
  match Text.of_code_units input with
  | Ok value -> value
  | Error _ -> failwith "invalid UTF-16 fixture"

let create_stream = Stream.create ~tab_size:4 ~indent_unit:2
let plain = None
let header = Some "header string"
let list_item = Some "tw-listitem bracket"
let strong = Some "strong"
let em = Some "em"
let link = Some "link"
let url = Some "url"
let deleted = Some "error tw-deleted"
let underline = Some "tw-underline"
let comment = Some "comment"
let box = Some "tw-box"
let meta = Some "meta"
let tag = Some "tag"
let bracket = Some "bracket"
let keyword = Some "keyword"
let operator = Some "operator"
let string = Some "string"

let token label state stream end_pos expected_style =
  let start = Stream.pos stream in
  Stream.set_start stream start;
  let actual_style = parser.token stream state in
  let show = function
    | None -> "null"
    | Some style -> Printf.sprintf "%S" style
  in
  let actual_end = Stream.pos stream in
  if actual_end <> end_pos || actual_style <> expected_style then
    failwith
      (Printf.sprintf "%s at %d: expected end %d style %s, got end %d style %s"
         label start end_pos (show expected_style) actual_end
         (show actual_style))

let check_indent label state =
  List.iter
    (fun (after, unit_width) ->
      if parser.indent state (text after) ~unit_width <> Some 0 then
        failwith (label ^ ": expected zero indentation"))
    [ ("", 2); ("{/close}", 4); (" {/close}", 8); ("}", 0) ]

let check_line label state input expected =
  let stream = create_stream input in
  if Stream.eol stream then parser.blank_line state 2;
  List.iter
    (fun (end_pos, style) ->
      if Stream.eol stream || end_pos <= Stream.pos stream then
        failwith (label ^ ": inconsistent fixture offsets");
      token label state stream end_pos style;
      check_indent label state)
    expected;
  if not (Stream.eol stream) then failwith (label ^ ": unconsumed input");
  check_indent label state

let check_lines name lines =
  let state = parser.start_state 2 in
  List.iteri
    (fun i (input, expected) ->
      check_line
        (Printf.sprintf "%s, line %d" name (i + 1))
        state input expected)
    lines

let advance state input =
  let stream = create_stream (text input) in
  while not (Stream.eol stream) do
    let pos = Stream.pos stream in
    Stream.set_start stream pos;
    ignore (parser.token stream state);
    if Stream.pos stream <= pos then
      failwith
        (Printf.sprintf "setup token did not advance at %d in %S" pos input)
  done

let check_eol () =
  List.iter
    (fun (prefix, style) ->
      let state = parser.start_state 2 in
      advance state prefix;
      let label = "end of line after " ^ prefix in
      token label state (create_stream Text.empty) 0 style;
      check_indent label state)
    [
      ("", plain);
      ("^", box);
      ("||", comment);
      ("::", comment);
      ("~np~", meta);
      ("{P", keyword);
      ("{P key=", string);
      ("{P key=\"", string);
    ]

let check_copies () =
  List.iter
    (fun ( prefix,
           (fork, fork_tokens),
           (original, original_tokens),
           (close, close_tokens) ) ->
      let state = parser.start_state 2 in
      advance state prefix;
      let copied = parser.copy_state state in
      check_line "copy" copied (text fork) fork_tokens;
      check_line "original" state (text original) original_tokens;
      check_line "original completion" state (text close) close_tokens;
      check_line "copy remains independent" copied (text "x") [ (1, plain) ])
    [
      ( "^a",
        ("^x", [ (1, box); (2, plain) ]),
        ("b", [ (1, box) ]),
        ("^z", [ (1, box); (2, plain) ]) );
      ( "{P",
        ("}x", [ (1, tag); (2, plain) ]),
        ("(", [ (1, bracket) ]),
        (") }z", [ (1, bracket); (2, plain); (3, tag); (4, plain) ]) );
      ( "{P key=",
        ("a}x", [ (1, string); (2, tag); (3, plain) ]),
        ("a", [ (1, string) ]),
        ("b}z", [ (1, string); (2, tag); (3, plain) ]) );
      ( "{P key='a",
        ("' }x", [ (1, string); (2, plain); (3, tag); (4, plain) ]),
        ("  b", [ (2, plain); (3, string) ]),
        ("c' }z", [ (2, string); (3, plain); (4, tag); (5, plain) ]) );
    ]

let check_long_lines () =
  let state = parser.start_state 2 in
  let body = String.init 120_000 (fun i -> "~/npX".[i mod 5]) in
  check_line "many partial terminators" state
    (text ("~np~" ^ body))
    [ (120_004, meta) ];
  check_line "close on next line" state (text "   ~/np~!")
    [ (3, plain); (8, meta); (9, plain) ];
  let stream = create_stream (text ("~np~~/np~" ^ String.make 120_000 'z')) in
  token "early terminator on long line" state stream 9 meta;
  token "text after early terminator" state stream 10 plain

let () =
  assert (parser.name = "tiki");
  assert (parser.language_data = None);
  assert parser.merge_tokens;
  check_eol ();
  check_copies ();
  check_long_lines ();
  check_lines "line prefixes"
    [
      (text "!header", [ (7, header) ]);
      (text "!!header", [ (8, header) ]);
      (text "!!!header", [ (9, header) ]);
      (text "!!!!header", [ (10, header) ]);
      (text "!!!!!header", [ (11, header) ]);
      (text "!!!!!!header", [ (12, header) ]);
      (text "* item __x__", [ (12, list_item) ]);
      (text "# ordered", [ (9, list_item) ]);
      (text "+ ordered", [ (9, list_item) ]);
      ( text "\t!not",
        [ (1, plain); (2, plain); (3, plain); (4, plain); (5, plain) ] );
      ( text " *# +",
        [ (1, plain); (2, plain); (3, plain); (4, plain); (5, plain) ] );
      (text "a!#", [ (1, plain); (2, plain); (3, plain) ]);
    ];
  check_lines "inline spans"
    [
      (text "__bold__x", [ (8, strong); (9, plain) ]);
      (text "''ital''x", [ (8, em); (9, plain) ]);
      (text "((wiki))x", [ (8, link); (9, plain) ]);
      (text "[url]x", [ (5, url); (6, plain) ]);
      (text "-=title=-x", [ (9, header); (10, plain) ]);
      (text "--del--x", [ (7, deleted); (8, plain) ]);
      (text "===u===x", [ (7, underline); (8, plain) ]);
      (text "____x", [ (4, strong); (5, plain) ]);
      (text "''''x", [ (4, em); (5, plain) ]);
      (text "(())x", [ (4, link); (5, plain) ]);
      (text "[]x", [ (2, url); (3, plain) ]);
      (text "-==-x", [ (4, header); (5, plain) ]);
      (text "----x", [ (4, deleted); (5, plain) ]);
      (text "======x", [ (6, underline); (7, plain) ]);
      ( text "_a'b(c|d-e==f:g~n",
        [
          (1, plain);
          (2, plain);
          (3, plain);
          (4, plain);
          (5, plain);
          (6, plain);
          (7, plain);
          (8, plain);
          (9, plain);
          (10, plain);
          (11, plain);
          (12, plain);
          (13, plain);
          (14, plain);
          (15, plain);
          (16, plain);
          (17, plain);
        ] );
      (text "__not closed", [ (12, strong) ]);
      (text "x", [ (1, plain) ]);
      (text "''not closed", [ (12, em) ]);
      (text "x", [ (1, plain) ]);
      (text "((not closed", [ (12, link) ]);
      (text "x", [ (1, plain) ]);
      (text "[not closed", [ (11, url) ]);
      (text "x", [ (1, plain) ]);
      (text "-=not closed", [ (12, header) ]);
      (text "x", [ (1, plain) ]);
      (text "--not closed", [ (12, deleted) ]);
      (text "x", [ (1, plain) ]);
      (text "===not closed", [ (13, underline) ]);
      (text "x", [ (1, plain) ]);
    ];
  check_lines "persistent blocks"
    [
      (text "||table", [ (7, comment) ]);
      (text "", []);
      (text "\t ", [ (2, plain) ]);
      (text "  | partial", [ (2, plain); (11, comment) ]);
      (text "  ||z", [ (2, plain); (4, comment); (5, plain) ]);
      (text "||||x", [ (4, comment); (5, plain) ]);
      (text "::center", [ (8, comment) ]);
      (text " ::z", [ (1, plain); (3, comment); (4, plain) ]);
      (text "::::z", [ (4, comment); (5, plain) ]);
      (text "^box", [ (4, box) ]);
      (text "  ^x", [ (2, plain); (3, box); (4, plain) ]);
      (text "^^x", [ (2, box); (3, plain) ]);
      (text "~np~raw", [ (7, meta) ]);
      (text "~/np", [ (4, meta) ]);
      (text "~~/np~z", [ (6, meta); (7, plain) ]);
      (text "~np~~/np~x", [ (9, meta); (10, plain) ]);
      (text "||^::", [ (5, comment) ]);
      (text "||x", [ (2, comment); (3, plain) ]);
      (text "::^||", [ (5, comment) ]);
      (text "::x", [ (2, comment); (3, plain) ]);
    ];
  check_lines "plugin dispatch and boundaries"
    [
      ( text "{/ name?( ) / }x",
        [
          (7, tag);
          (9, keyword);
          (10, plain);
          (11, bracket);
          (12, plain);
          (13, keyword);
          (14, plain);
          (15, tag);
          (16, plain);
        ] );
      ( text "{ NAME \"dq\" 'sq' }x",
        [
          (6, tag);
          (7, plain);
          (11, string);
          (12, plain);
          (16, string);
          (17, plain);
          (18, tag);
          (19, plain);
        ] );
      (text "{/}", [ (2, tag); (3, tag) ]);
      (text "{(}", [ (1, tag); (2, bracket); (3, tag) ]);
      (text "{a{x }", [ (4, tag); (5, plain); (6, tag) ]);
      (text "{P param)}", [ (2, tag); (3, plain); (10, keyword) ]);
      (text "x }y", [ (1, keyword); (2, plain); (3, tag); (4, plain) ]);
      ( text "{P a(b)c /x ?key }z",
        [
          (2, tag);
          (3, plain);
          (8, keyword);
          (9, plain);
          (11, keyword);
          (12, plain);
          (16, keyword);
          (17, plain);
          (18, tag);
          (19, plain);
        ] );
      ( text "{P token= \"q\" }z",
        [
          (2, tag);
          (3, plain);
          (8, keyword);
          (9, operator);
          (10, plain);
          (13, string);
          (14, plain);
          (15, tag);
          (16, plain);
        ] );
      (text "{a}x", [ (2, tag); (3, tag); (4, plain) ]);
      (text "{a?}x", [ (2, tag); (5, keyword) ]);
      (text "}z", [ (1, tag); (2, plain) ]);
      ( text "{a/b }x",
        [ (2, tag); (4, keyword); (5, plain); (6, tag); (7, plain) ] );
      ( text "{a'b' }x",
        [ (2, tag); (5, string); (6, plain); (7, tag); (8, plain) ] );
      ( text "{a\"b\" }x",
        [ (2, tag); (5, string); (6, plain); (7, tag); (8, plain) ] );
    ];
  check_lines "attribute state"
    [
      ( text "{P key=>\"a\\\"b }x",
        [
          (2, tag);
          (3, plain);
          (6, keyword);
          (8, operator);
          (12, string);
          (13, keyword);
          (14, plain);
          (15, tag);
          (16, plain);
        ] );
      ( text "{P key=>'a\"b",
        [ (2, tag); (3, plain); (6, keyword); (8, operator); (12, string) ] );
      (text "", []);
      ( text " \t c' () }x",
        [
          (3, plain);
          (5, string);
          (6, plain);
          (7, bracket);
          (8, bracket);
          (9, plain);
          (10, tag);
          (11, plain);
        ] );
      ( text "{P key=\"",
        [ (2, tag); (3, plain); (6, keyword); (7, operator); (8, string) ] );
      ( text " \", }x",
        [
          (1, plain); (2, string); (3, keyword); (4, plain); (5, tag); (6, plain);
        ] );
      ( text "{P key=42,next ) }x",
        [
          (2, tag);
          (3, plain);
          (6, keyword);
          (7, operator);
          (10, string);
          (14, keyword);
          (15, plain);
          (16, bracket);
          (17, plain);
          (18, tag);
          (19, plain);
        ] );
      ( text "{P key=xy  }x",
        [
          (2, tag);
          (3, plain);
          (6, keyword);
          (7, operator);
          (9, string);
          (11, plain);
          (12, tag);
          (13, plain);
        ] );
      ( text "{P key=}",
        [ (2, tag); (3, plain); (6, keyword); (7, operator); (8, string) ] );
      (text "w}x", [ (1, string); (2, tag); (3, plain) ]);
      (text "{P key=>", [ (2, tag); (3, plain); (6, keyword); (8, operator) ]);
      (text "", []);
      (text " \t abc}", [ (3, plain); (6, string); (7, tag) ]);
      ( text "{P key=)",
        [ (2, tag); (3, plain); (6, keyword); (7, operator); (8, string) ] );
      ( text "a)b }x",
        [
          (1, string);
          (2, bracket);
          (3, keyword);
          (4, plain);
          (5, tag);
          (6, plain);
        ] );
      ( text "{P key= a,b) }x",
        [
          (2, tag);
          (3, plain);
          (6, keyword);
          (7, operator);
          (8, plain);
          (10, string);
          (12, keyword);
          (13, plain);
          (14, tag);
          (15, plain);
        ] );
      ( text "{P key=a \t}x",
        [
          (2, tag);
          (3, plain);
          (6, keyword);
          (7, operator);
          (8, string);
          (10, plain);
          (11, tag);
          (12, plain);
        ] );
      ( text "{P key=a\tb}x",
        [
          (2, tag);
          (3, plain);
          (6, keyword);
          (7, operator);
          (10, string);
          (11, tag);
          (12, plain);
        ] );
      ( units
          [|
            0x7b;
            0x50;
            0x20;
            0x6b;
            0x65;
            0x79;
            0x3d;
            0x61;
            0xa0;
            0x62;
            0x7d;
            0x78;
          |],
        [
          (2, tag);
          (3, plain);
          (6, keyword);
          (7, operator);
          (10, string);
          (11, tag);
          (12, plain);
        ] );
      ( text "{P key==x}y",
        [
          (2, tag);
          (3, plain);
          (6, keyword);
          (7, operator);
          (9, string);
          (10, tag);
          (11, plain);
        ] );
      ( text "{P key=>>x}y",
        [
          (2, tag);
          (3, plain);
          (6, keyword);
          (8, operator);
          (10, string);
          (11, tag);
          (12, plain);
        ] );
    ];
  check_lines "Unicode code units and whitespace"
    [
      ( units [| 0x78; 0x0; 0xd800; 0xdc00; 0xdc00; 0xd800; 0x79 |],
        [
          (1, plain);
          (2, plain);
          (3, plain);
          (4, plain);
          (5, plain);
          (6, plain);
          (7, plain);
        ] );
      ( units
          [|
            0x5f;
            0x5f;
            0xd800;
            0xd83d;
            0xde00;
            0xdc00;
            0x5f;
            0x5f;
            0xd83d;
            0xde00;
          |],
        [ (8, strong); (9, plain); (10, plain) ] );
      ( units
          [|
            0x7b;
            0xa0;
            0x50;
            0xd83d;
            0xde00;
            0x2003;
            0xdc00;
            0x20;
            0xd800;
            0x3d;
            0xdc00;
            0x7d;
            0x78;
          |],
        [
          (5, tag);
          (6, plain);
          (7, keyword);
          (8, plain);
          (9, keyword);
          (10, operator);
          (11, string);
          (12, tag);
          (13, plain);
        ] );
      ( units [| 0xfeff; 0x2028; 0x21; 0xd83d; 0xde00 |],
        [ (2, plain); (3, plain); (4, plain); (5, plain) ] );
      ( units
          [|
            0x7b;
            0x50;
            0x20;
            0x6b;
            0x65;
            0x79;
            0x3d;
            0x61;
            0x2028;
            0x62;
            0x7d;
            0x78;
          |],
        [
          (2, tag);
          (3, plain);
          (6, keyword);
          (7, operator);
          (10, string);
          (11, tag);
          (12, plain);
        ] );
      ( units [| 0x85; 0x180e; 0x200b; 0x20; 0x21 |],
        [ (1, plain); (2, plain); (3, plain); (4, plain); (5, plain) ] );
    ];
  ()
