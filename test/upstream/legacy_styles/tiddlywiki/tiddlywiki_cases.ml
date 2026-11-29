(* Expected callback results from @codemirror/legacy-modes 6.5.5.
   See spec.md for the oracle and token boundary convention. *)
open Codemirror_ml_legacy_modes
module Stream = Mode.Stream

let mode = Tiddlywiki.tiddly_wiki
let text = Mode.text

let units code_units =
  match Stream.Text.of_code_units code_units with
  | Ok text -> text
  | Error _ -> invalid_arg "Invalid UTF-16 test fixture"

let brace = Some "brace"
let comment = Some "comment"
let deleted = Some "deleted"
let emphasis = Some "emphasis"
let header = Some "header"
let keyword = Some "keyword"
let link = Some "link"
let meta = Some "meta"
let number = Some "number"
let quote = Some "quote"
let separator = Some "contentSeparator"
let string = Some "string"
let strong = Some "strong"

let cases =
  [
    ( "blank, ASCII and Unicode whitespace",
      [
        (text "", []);
        (text "\t   ﻿   ", [ (8, None) ]);
        (text "\t  !no heading", [ (3, None); (6, None); (7, None); (14, None) ]);
        (text "abc Z", [ (3, None); (4, None); (5, None) ]);
      ] );
    ( "headings, lists, quotes and tables",
      [
        (text "! title **", [ (10, header) ]);
        (text "!!header", [ (8, header) ]);
        (text "*one", [ (1, comment); (4, None) ]);
        (text "*** x", [ (3, comment); (4, None); (5, None) ]);
        (text "##two", [ (2, comment); (5, None) ]);
        (text ";;;term", [ (3, comment); (7, None) ]);
        (text "::definition", [ (2, comment); (12, None) ]);
        (text ">>> quote", [ (3, quote); (4, None); (9, None) ]);
        (text "|header|body", [ (1, header); (7, None); (12, None) ]);
        (text "|!", [ (1, header); (2, None) ]);
      ] );
    ( "list markers away from the start",
      [
        ( text "a *x ##y ;t :d >q |b !h",
          [
            (1, None);
            (2, None);
            (4, None);
            (5, None);
            (6, None);
            (8, None);
            (9, None);
            (11, None);
            (12, None);
            (14, None);
            (15, None);
            (17, None);
            (18, None);
            (20, None);
            (21, None);
            (23, None);
          ] );
        (text "  >x", [ (2, None); (4, None) ]);
        (text " x !title", [ (1, None); (2, None); (3, None); (9, None) ]);
      ] );
    ( "exact block-shaped markers",
      [
        (text "<<<", [ (3, quote) ]);
        (text "/***", [ (4, comment) ]);
        (text "after", [ (5, None) ]);
        (text "***/", [ (4, comment) ]);
        (text "//{{{", [ (5, comment) ]);
        (text "' '", [ (1, None); (2, None); (3, None) ]);
        (text "//}}}", [ (5, comment) ]);
        (text "<!--{{{-->", [ (10, comment) ]);
        (text "<!--}}}-->", [ (10, comment) ]);
        (text "----", [ (4, separator) ]);
        (text "------", [ (6, separator) ]);
        (text "}", [ (1, None) ]);
      ] );
    ( "near-match quote and rule markers",
      [
        (text "<<< ", [ (2, meta); (3, None); (4, None) ]);
        (text ">>", [ (2, meta) ]);
        (text "a", [ (1, None) ]);
        (text "---", [ (3, deleted) ]);
        (text "x--tail", [ (3, deleted); (7, None) ]);
        (text "---- x", [ (4, deleted); (5, None); (6, None) ]);
        (text " ---- y", [ (1, None); (5, deleted); (6, None); (7, None) ]);
        (text "----- ", [ (4, deleted); (5, None); (6, None) ]);
        (text "tail", [ (4, None) ]);
      ] );
    ( "near-match comment markers",
      [
        ( text "/*** x",
          [ (1, None); (2, None); (3, None); (4, None); (5, None); (6, None) ]
        );
        (text "***/ ", [ (3, comment); (4, None); (5, None) ]);
        (text "//{{{ ", [ (6, emphasis) ]);
        (text "this //tail", [ (7, emphasis); (11, None) ]);
        (text " //}}}//x", [ (1, None); (8, emphasis); (9, None) ]);
        ( text "<!--{{{--> ",
          [ (1, None); (2, None); (9, deleted); (10, None); (11, None) ] );
        (text "<!--}}}-->x", [ (1, None); (2, None); (9, deleted); (11, None) ]);
      ] );
    ( "base literals and word tail",
      [
        ( text
            "\"hello world\" ~~ [[]] [a] @foo-BAR_19 @@ @é 123abc 0_9 9.5 \
             text$ x$1 $ab $ constructor propertyIsEnumerable toString",
          [
            (1, string);
            (6, None);
            (7, None);
            (12, None);
            (13, string);
            (14, None);
            (15, brace);
            (16, brace);
            (17, None);
            (19, brace);
            (21, brace);
            (22, None);
            (24, None);
            (25, None);
            (26, None);
            (37, link);
            (38, None);
            (39, link);
            (40, link);
            (41, None);
            (42, link);
            (43, None);
            (44, None);
            (47, number);
            (50, None);
            (51, None);
            (52, number);
            (54, None);
            (55, None);
            (56, number);
            (58, None);
            (59, None);
            (64, None);
            (65, None);
            (68, None);
            (69, None);
            (72, None);
            (73, None);
            (74, None);
            (75, None);
            (86, None);
            (87, None);
            (107, None);
            (108, None);
            (116, None);
          ] );
      ] );
    ( "ASCII boundaries and astral offsets",
      [
        ( text "éfoo ١٢ ９​5 😀bar [💡] @名 @@x",
          [
            (4, None);
            (5, None);
            (6, None);
            (7, None);
            (8, None);
            (9, None);
            (11, None);
            (12, None);
            (13, None);
            (17, None);
            (18, None);
            (19, None);
            (20, None);
            (21, None);
            (22, None);
            (23, None);
            (24, link);
            (25, None);
            (26, None);
            (27, link);
            (29, link);
          ] );
        (text "Ǎ123 _A2", [ (4, None); (5, None); (8, None) ]);
      ] );
    ( "all URL prefixes from either initial",
      [
        ( text
            "http://a https://B ftp://x file://a htp://Z hile://Q fttp://k \
             fttps://J HtTp://a FILE://b",
          [
            (8, link);
            (9, None);
            (18, link);
            (19, None);
            (26, link);
            (27, None);
            (35, link);
            (36, None);
            (43, link);
            (44, None);
            (52, link);
            (53, None);
            (61, link);
            (62, None);
            (71, link);
            (72, None);
            (80, link);
            (81, None);
            (89, link);
          ] );
      ] );
    ( "greedy URL terminal and ordinary punctuation",
      [
        ( text
            "http://x!?:,.;- https://x!?:,.;-Y http://+&@#/%=~_|$ http://A(BC) \
             http://a-b http://a?x=b&y=c,",
          [
            (8, link);
            (9, None);
            (10, None);
            (11, None);
            (12, None);
            (13, None);
            (14, None);
            (15, None);
            (16, None);
            (33, link);
            (34, None);
            (52, link);
            (53, None);
            (61, link);
            (64, None);
            (65, None);
            (66, None);
            (76, link);
            (77, None);
            (93, link);
            (94, None);
          ] );
      ] );
    ( "malformed URLs and ASCII case folding",
      [
        ( text
            "http:/x hxxp://b htps://b http:// http://!?,. filet://z hﬁle://p \
             httpſ://p hΤtp://a",
          [
            (4, None);
            (5, None);
            (7, None);
            (8, None);
            (12, None);
            (13, None);
            (24, emphasis);
            (25, None);
            (26, None);
            (30, None);
            (31, None);
            (41, emphasis);
            (42, None);
            (43, None);
            (44, None);
            (45, None);
            (46, None);
            (51, None);
            (52, None);
            (63, emphasis);
            (64, None);
            (65, None);
            (69, None);
            (70, None);
            (71, None);
            (82, emphasis);
            (83, None);
          ] );
        ( text "xhttp://a http://K //end",
          [
            (5, None);
            (6, None);
            (17, emphasis);
            (18, None);
            (19, None);
            (24, emphasis);
          ] );
      ] );
    ( "single markers fall through",
      [
        ( text "{one /one _one -one 'one <one [[n] ]]n [ [ ] ]",
          [
            (4, None);
            (5, None);
            (9, None);
            (10, None);
            (14, None);
            (15, None);
            (19, None);
            (20, None);
            (24, None);
            (25, None);
            (29, None);
            (30, None);
            (32, brace);
            (33, None);
            (34, None);
            (35, None);
            (37, brace);
            (38, None);
            (39, None);
            (40, None);
            (41, None);
            (42, None);
            (43, None);
            (44, None);
            (45, None);
            (46, None);
          ] );
      ] );
    ( "runs and same-line delimiter pairs",
      [
        ( text "/%%/tail ''s''//em//__u__--d--end",
          [
            (4, comment);
            (8, None);
            (9, None);
            (14, strong);
            (20, emphasis);
            (25, link);
            (30, deleted);
            (33, None);
          ] );
        ( text "''''x ////x ____x --x--x",
          [
            (4, strong);
            (5, None);
            (6, None);
            (10, emphasis);
            (11, None);
            (12, None);
            (16, link);
            (17, None);
            (18, None);
            (23, deleted);
            (24, None);
          ] );
        ( text "/%x%xx%%/post '''x'' ___x__ ---x--",
          [
            (9, comment);
            (13, None);
            (14, None);
            (20, strong);
            (21, None);
            (27, link);
            (28, None);
            (34, deleted);
          ] );
      ] );
    ( "invisible comment across blank and indented lines",
      [
        (text "/% first %", [ (10, comment) ]);
        (text "", []);
        (text "  \t", [ (3, None) ]);
        (text "/still", [ (6, comment) ]);
        (text "\t%/ tail", [ (1, None); (3, comment); (4, None); (8, None) ]);
        (text "after", [ (5, None) ]);
      ] );
    ( "strong across lines, half delimiter resets",
      [
        (text "''first'", [ (8, strong) ]);
        (text "", []);
        (text "'remaining", [ (10, strong) ]);
        (text " '' ends", [ (1, None); (3, strong); (4, None); (8, None) ]);
      ] );
    ( "emphasis across lines and slash runs",
      [
        (text "//italic/", [ (9, emphasis) ]);
        (text "/no", [ (3, emphasis) ]);
        (text "  //after", [ (2, None); (4, emphasis); (9, None) ]);
        (text "after", [ (5, None) ]);
      ] );
    ( "underline across lines",
      [
        (text "__under_", [ (8, link) ]);
        (text "", []);
        (text "_notclosed", [ (10, link) ]);
        (text " __plain", [ (1, None); (3, link); (8, None) ]);
      ] );
    ( "strike starts at EOL or before a tab, not a space",
      [
        (text "-- spaces", [ (2, brace); (3, None); (9, None) ]);
        (text "--\ttext-", [ (8, deleted) ]);
        (text "-no", [ (3, deleted) ]);
        (text " --x", [ (1, None); (3, deleted); (4, None) ]);
        (text "--", [ (2, deleted) ]);
        (text "tail--plain", [ (6, deleted); (11, None) ]);
      ] );
    ( "block code keeps one-unit tokens and needs exact close",
      [
        (text "{{{", [ (3, comment) ]);
        ( text "x😀y 12",
          [
            (1, comment);
            (2, comment);
            (3, comment);
            (4, comment);
            (5, None);
            (6, comment);
            (7, comment);
          ] );
        (text "  }}}", [ (2, None); (3, comment); (4, comment); (5, comment) ]);
        (text "}}} ", [ (1, comment); (2, comment); (3, comment); (4, None) ]);
        (text "", []);
        (text "}}}", [ (3, comment) ]);
        (text "after", [ (5, None) ]);
      ] );
    ( "block code does not treat nested markers specially",
      [
        (text "{{{", [ (3, comment) ]);
        (text "{{{", [ (1, comment); (2, comment); (3, comment) ]);
        (text "<<<", [ (1, comment); (2, comment); (3, comment) ]);
        (text "!--", [ (1, comment); (2, comment); (3, comment) ]);
        (text "\t\t", [ (2, None) ]);
        (text "}}}", [ (3, comment) ]);
        (text "!!!! heading", [ (12, header) ]);
      ] );
    ( "inline code stops at its first closer",
      [
        ( text "{{{x}}}{{{}}}} end",
          [ (7, comment); (13, comment); (14, None); (15, None); (18, None) ] );
        ( text "a {{{b}}}}post {{{ }}},",
          [
            (1, None);
            (2, None);
            (9, comment);
            (14, None);
            (15, None);
            (22, comment);
            (23, None);
          ] );
        ( text "a {{{\t}}} 10",
          [ (1, None); (2, None); (9, comment); (10, None); (12, number) ] );
      ] );
    ( "inline code opener without closer",
      [
        ( text "b {{{abc",
          [ (1, None); (2, None); (6, comment); (7, comment); (8, comment) ] );
        (text "", []);
        ( text " \tx😀}",
          [ (2, None); (3, comment); (4, comment); (5, comment); (6, comment) ]
        );
        ( text "}} continuation",
          [
            (1, comment);
            (2, comment);
            (3, None);
            (4, comment);
            (5, comment);
            (6, comment);
            (7, comment);
            (8, comment);
            (9, comment);
            (10, comment);
            (11, comment);
            (12, comment);
            (13, comment);
            (14, comment);
            (15, comment);
          ] );
        (text "\targ}}}tail", [ (1, None); (7, comment); (11, None) ]);
      ] );
    ( "inline code searches after raw embedded line terminators",
      [
        ( text "a {{{a\nb}}}z",
          [
            (1, None);
            (2, None);
            (6, comment);
            (7, None);
            (11, comment);
            (12, None);
          ] );
        ( text "b {{{a\rb}}} z",
          [
            (1, None);
            (2, None);
            (6, comment);
            (7, None);
            (11, comment);
            (12, None);
            (13, None);
          ] );
        ( text "c {{{a b}}}z",
          [
            (1, None);
            (2, None);
            (6, comment);
            (7, None);
            (11, comment);
            (12, None);
          ] );
        ( text "d {{{a b}}}z",
          [
            (1, None);
            (2, None);
            (6, comment);
            (7, None);
            (11, comment);
            (12, None);
          ] );
        ( text "e {{{a\000b}}}z",
          [ (1, None); (2, None); (11, comment); (12, None) ] );
      ] );
    ( "line markers require the actual end of the raw stream",
      [
        (text "<<<\n", [ (2, meta); (3, None); (4, None) ]);
        (text ">>", [ (2, meta) ]);
        (text "----\r", [ (4, deleted); (5, None) ]);
        (text "-- tail", [ (2, brace); (3, None); (7, None) ]);
        (text "{{{ ", [ (4, comment) ]);
        (text "}}}", [ (3, comment) ]);
        (text "/*** ", [ (1, None); (2, None); (3, None); (4, None); (5, None) ]);
        ( text " <!--{{{-->",
          [ (1, None); (2, None); (3, None); (10, deleted); (11, None) ] );
      ] );
    ( "all built-in macro names",
      [
        ( text
            "<<allTags closeAll list newJournal newTiddler permaview \
             saveChanges search slider tabs tag tagging tags tiddler timeline \
             today version option with filter>>",
          [
            (2, meta);
            (9, keyword);
            (10, None);
            (18, keyword);
            (19, None);
            (23, keyword);
            (24, None);
            (34, keyword);
            (35, None);
            (45, keyword);
            (46, None);
            (55, keyword);
            (56, None);
            (67, keyword);
            (68, None);
            (74, keyword);
            (75, None);
            (81, keyword);
            (82, None);
            (86, keyword);
            (87, None);
            (90, keyword);
            (91, None);
            (98, keyword);
            (99, None);
            (103, keyword);
            (104, None);
            (111, keyword);
            (112, None);
            (120, keyword);
            (121, None);
            (126, keyword);
            (127, None);
            (134, keyword);
            (135, None);
            (141, keyword);
            (142, None);
            (146, keyword);
            (147, None);
            (153, keyword);
            (155, meta);
          ] );
      ] );
    ( "macro rejects case changes, word extensions and inherited keys",
      [
        ( text
            "<<AllTags alltags filter$ filter1 filter_ _filter $filter \
             constructor __proto__ propertyIsEnumerable hasOwnProperty \
             toString >>",
          [
            (2, meta);
            (9, None);
            (10, None);
            (17, None);
            (18, None);
            (25, None);
            (26, None);
            (33, None);
            (34, None);
            (41, None);
            (42, None);
            (49, None);
            (50, None);
            (57, None);
            (58, None);
            (69, None);
            (70, None);
            (79, None);
            (80, None);
            (100, None);
            (101, None);
            (115, None);
            (116, None);
            (124, None);
            (125, None);
            (127, meta);
          ] );
      ] );
    ( "macro punctuation, nesting and multiline close",
      [
        ( text "<<list >list .list << search >",
          [
            (2, meta);
            (6, keyword);
            (7, None);
            (12, None);
            (13, None);
            (18, None);
            (19, None);
            (20, None);
            (21, None);
            (22, None);
            (28, keyword);
            (29, None);
            (30, None);
          ] );
        (text "", []);
        ( text "\t>tiddler \">>plain",
          [
            (1, None); (9, None); (10, None); (11, None); (13, meta); (18, None);
          ] );
        (text "after", [ (5, None) ]);
      ] );
    ( "macro opener immediately closed",
      [
        ( text "<<>><<>> <<>>end",
          [
            (2, meta);
            (4, meta);
            (6, meta);
            (8, meta);
            (9, None);
            (11, meta);
            (13, meta);
            (16, None);
          ] );
      ] );
    ( "continued macros with opener at end of line",
      [
        (text "<<", [ (2, meta) ]);
        (text "today", [ (5, keyword) ]);
        (text "\t>>done", [ (1, None); (3, meta); (7, None) ]);
        (text "version", [ (7, None) ]);
      ] );
    ( "lone UTF-16 surrogates",
      [
        ( units
            [|
              0xd800;
              0x61;
              0x62;
              0x63;
              0x20;
              0xdc00;
              0x78;
              0x20;
              0xd83d;
              0xde00;
              0x20;
              0x5f;
              0x5f;
              0xd800;
              0x5f;
              0x5f;
              0x20;
              0x31;
              0xdc00;
            |],
          [
            (4, None);
            (5, None);
            (7, None);
            (8, None);
            (9, None);
            (10, None);
            (11, None);
            (16, link);
            (17, None);
            (18, number);
            (19, None);
          ] );
        (text "{{{", [ (3, comment) ]);
        ( units [| 0xd800; 0xdc00; 0xd800; 0xdc00; 0xdc00 |],
          [
            (1, comment); (2, comment); (3, comment); (4, comment); (5, comment);
          ] );
        (text "}}}", [ (3, comment) ]);
      ] );
  ]

let create_stream = Stream.create ~tab_size:4 ~indent_unit:2

let style_name = function
  | None -> "null"
  | Some style -> Printf.sprintf "%S" style

let assert_token label state stream (expected_stop, expected_style) =
  let start = Stream.pos stream in
  Stream.set_start stream start;
  let style = mode.token stream state in
  let stop = Stream.pos stream in
  if stop <> expected_stop || style <> expected_style then
    failwith
      (Printf.sprintf "%s at offset %d: expected (%d, %s), got (%d, %s)" label
         start expected_stop
         (style_name expected_style)
         stop (style_name style))

let assert_line label state (line, expected) =
  if Stream.Text.length line = 0 then mode.blank_line state 2;
  let stream = create_stream line in
  List.iter
    (fun expectation ->
      if Stream.eol stream then
        failwith (label ^ ": reached EOL before expected");
      assert_token label state stream expectation)
    expected;
  if not (Stream.eol stream) then
    failwith
      (Printf.sprintf "%s: untested input at offset %d" label
         (Stream.pos stream))

let test_lines () =
  List.iter
    (fun (label, lines) ->
      let state = mode.start_state 2 in
      List.iteri
        (fun i line ->
          assert_line (Printf.sprintf "%s, line %d" label (i + 1)) state line)
        lines)
    cases

let test_copies () =
  let delimited opener close style =
    ( (opener, [ (2, style) ]),
      (close, [ (2, style); (6, None) ]),
      ("body", [ (4, style) ]) )
  in
  let forks =
    [
      delimited "/%" "%/next" comment;
      delimited "''" "''next" strong;
      delimited "//" "//next" emphasis;
      delimited "__" "__next" link;
      delimited "--" "--next" deleted;
      ( ("{{{", [ (3, comment) ]),
        ("}}}", [ (3, comment) ]),
        ("tag", [ (1, comment); (2, comment); (3, comment) ]) );
      ( ( "x {{{rest",
          [
            (1, None);
            (2, None);
            (6, comment);
            (7, comment);
            (8, comment);
            (9, comment);
          ] ),
        ("rest}}}next", [ (7, comment); (11, None) ]),
        ("tag", [ (1, comment); (2, comment); (3, comment) ]) );
      ( ("<<", [ (2, meta) ]),
        (">>next", [ (2, meta); (6, None) ]),
        ("tag", [ (3, keyword) ]) );
    ]
  in
  List.iter
    (fun ((opener, open_tokens), (closer, close_tokens), (body, body_tokens)) ->
      let state = mode.start_state 2 in
      let check label state line expected =
        assert_line (opener ^ " " ^ label) state (text line, expected)
      in
      check "open" state opener open_tokens;
      let copy = mode.copy_state state in
      check "original close" state closer close_tokens;
      check "copy continuation" copy body body_tokens;
      check "copy close" copy closer close_tokens;
      check "original restored" state "tag" [ (3, None) ];
      check "copy restored" copy "tag" [ (3, None) ])
    forks

let test_inline_probe () =
  let label = "inline probe on replacement and rewind" in
  let enter () =
    let state = mode.start_state 2 in
    let stream = create_stream (text "a}}}{{{abc") in
    List.iter
      (assert_token label state stream)
      [ (1, None); (2, None); (3, None); (4, None); (8, comment) ];
    (state, stream)
  in
  let state, stream = enter () in
  Stream.set_pos stream 0;
  assert_token label state stream (4, comment);
  let state, stream = enter () in
  Stream.set_string stream (text "prefix__}}}end");
  assert_token label state stream (11, comment);
  assert_token label state stream (14, None)

let test_defaults_and_empty_calls () =
  let state = mode.start_state 2 in
  assert (mode.name = "tiddlywiki");
  assert mode.merge_tokens;
  assert (mode.language_data = None);
  assert (mode.indent state (text "anything") ~unit_width:2 = None);
  let empty = create_stream Stream.Text.empty in
  assert_token "empty base callback" state empty (0, None);
  assert_line "macro before empty callback" state (text "<<", [ (2, meta) ]);
  assert_token "empty macro resets state" state empty (0, None);
  assert_line "base after empty macro" state (text "tag", [ (3, None) ]);
  assert_line "strong before empty callback" state (text "''", [ (2, strong) ]);
  assert_token "empty strong callback" state empty (0, strong);
  assert_line "strong after empty callback" state
    (text "body''", [ (6, strong) ])

let () =
  test_lines ();
  test_copies ();
  test_inline_probe ();
  test_defaults_and_empty_calls ()
