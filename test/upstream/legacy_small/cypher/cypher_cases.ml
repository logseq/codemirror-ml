module Legacy = Codemirror_ml_legacy_modes
module Stream = Legacy.Mode.Stream
module Text = Stream.Text

let mode = Legacy.Cypher.cypher
let text = Legacy.Mode.text

let scan ?override_indent ~tab_size ~unit_width state line =
  let stream =
    Stream.create ?override_indent ~tab_size ~indent_unit:unit_width line
  in
  let rec next tokens =
    if Stream.eol stream then List.rev tokens
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = mode.token stream state in
      let width = Stream.pos stream - start in
      if width <= 0 then failwith "Cypher did not advance";
      next ((width, style) :: tokens)
  in
  next []

let unstyled n = (n, None)
let variable n = (n, Some "variable")
let keyword n = (n, Some "keyword")
let builtin n = (n, Some "builtin")
let predicate n = (n, Some "def")
let atom n = (n, Some "atom")
let quoted n = (n, Some "string")
let punct = (1, Some "punctuation")

let token_fixtures =
  [
    ( "query",
      text
        "CALL db.labels() YIELD label MATCH (n:Foo-Bar) WHERE COUNT(n) and n \
         IS NULL",
      [
        keyword 4;
        unstyled 1;
        variable 2;
        punct;
        builtin 6;
        punct;
        punct;
        unstyled 1;
        keyword 5;
        unstyled 1;
        keyword 5;
        unstyled 1;
        keyword 5;
        unstyled 1;
        punct;
        atom 9;
        punct;
        unstyled 1;
        keyword 5;
        unstyled 1;
        builtin 5;
        punct;
        variable 1;
        punct;
        unstyled 1;
        predicate 3;
        unstyled 1;
        variable 1;
        unstyled 1;
        keyword 2;
        unstyled 1;
        keyword 4;
      ] );
    ( "operators, numbers, atoms, and line comments",
      text "12.3 := ::b label: !x _root 8:9-z / /*x*/ ===&|+~-^% // tail",
      [
        variable 2;
        punct;
        variable 1;
        unstyled 1;
        variable 1;
        unstyled 1;
        unstyled 1;
        atom 3;
        unstyled 1;
        atom 6;
        unstyled 1;
        variable 2;
        unstyled 1;
        variable 5;
        unstyled 1;
        atom 5;
        unstyled 1;
        variable 1;
        unstyled 1;
        variable 1;
        unstyled 1;
        variable 1;
        unstyled 1;
        variable 1;
        unstyled 1;
        unstyled 10;
        unstyled 1;
        (7, Some "comment");
      ] );
    ( "non-escaping quotes",
      text "x \"a\\\"b\" c 'a\\'b' done",
      [
        variable 1;
        unstyled 1;
        quoted 4;
        variable 1;
        quoted 1;
        unstyled 1;
        variable 1;
        unstyled 1;
        quoted 4;
        variable 1;
        quoted 1;
        unstyled 1;
        variable 4;
      ] );
    ( "unterminated quotes",
      text "\"ab\rcd\" 'ab\u{2028}cd' \"ab\u{2029}cd\" 'ab\ncd' \"ab\011cd\"",
      List.concat
        (List.init 4 (fun _ ->
             [
               quoted 1;
               variable 2;
               unstyled 1;
               variable 2;
               quoted 1;
               unstyled 1;
             ]))
      @ [ quoted 7 ] );
    ( "UTF-16 code units",
      (match
         Text.of_code_units
           [|
             0xa0;
             0x212a;
             32;
             0x17f;
             32;
             0xd83d;
             0xde00;
             0xe9;
             120;
             58;
             104;
             97;
             116;
             32;
             0xd800;
             120;
             32;
             0xdc00;
             32;
             85;
             78;
             87;
             73;
             78;
             68;
           |]
       with
      | Ok line -> line
      | Error _ -> failwith "Invalid Cypher UTF-16 fixture"),
      [
        unstyled 1;
        variable 1;
        unstyled 1;
        variable 1;
        unstyled 1;
        variable 1;
        variable 1;
        atom 6;
        unstyled 1;
        variable 2;
        unstyled 1;
        variable 1;
        unstyled 1;
        keyword 6;
      ] );
    ( "classification priority and punctuation",
      text
        "MaTcH ACOS all rel EXISTS starts REPLACE AsCiI asc access [x, y];{z}",
      [
        keyword 5;
        unstyled 1;
        builtin 4;
        unstyled 1;
        predicate 3;
        unstyled 1;
        builtin 3;
        unstyled 1;
        predicate 6;
        unstyled 1;
        keyword 6;
        unstyled 1;
        builtin 7;
        unstyled 1;
        variable 5;
        unstyled 1;
        keyword 3;
        unstyled 1;
        keyword 6;
        unstyled 1;
        punct;
        variable 1;
        punct;
        unstyled 1;
        variable 1;
        punct;
        punct;
        punct;
        variable 1;
        punct;
      ] );
    ( "non-ASCII case folding, backticks, and comments containing a line break",
      text
        "ſtarts Keys MATCH_ `match` 'closed' \"\" // delimiter\nnot a new line",
      [
        variable 6;
        unstyled 1;
        variable 4;
        unstyled 1;
        variable 6;
        unstyled 1;
        variable 6;
        variable 1;
        unstyled 1;
        quoted 8;
        unstyled 1;
        quoted 2;
        unstyled 1;
        (27, Some "comment");
      ] );
  ]

(* Grouped by the style returned for each distinct pinned upstream word. *)
let word_fixtures =
  [
    ( builtin,
      "abs acos allshortestpaths asin atan atan2 avg ceil coalesce collect cos \
       cot count degrees e endnode exp extract filter floor haversin head id \
       keys labels last left length log log10 lower ltrim max min node nodes \
       percentilecont percentiledisc pi radians rand range reduce rel \
       relationship relationships replace reverse right round rtrim \
       shortestpath sign sin size split sqrt startnode stdev stdevp str \
       substring sum tail tan timestamp tofloat toint tostring trim type upper"
    );
    (predicate, "all and any contains exists has in none not or single xor");
    ( keyword,
      "access active alter as asc ascending assert assign by call case catalog \
       change commit constraint constraints copy create csv current cypher \
       database databases dbms default delete deny desc descending detach \
       distinct drop element elements else end ends explain false \
       fieldterminator foreach from grant graph graphs headers if index \
       indexes is join label limit load management match merge name names new \
       null of on optional order password periodic populated privileges \
       profile property read remove required return revoke role roles scan set \
       show skip start starts status stop suspended then to traverse true \
       types union unique unwind user users using when where with write yield"
    );
  ]

let indent_fixtures =
  [
    ( 4,
      2,
      [
        ("  x = [ // pending", [ 4; 2; 4; 4; 4; 4 ]);
        ("  \trow", [ 6; 2; 4; 6; 6; 6 ]);
        ("      next", [ 7; 2; 4; 7; 7; 7 ]);
        ("    )", [ 4; 2; 4; 4; 4; 4 ]);
        ("  ]", [ 0; 0; 0; 0; 0; 0 ]);
      ] );
    ( 8,
      3,
      [
        (" \t{[foo.", [ 10; 9; 10; 10; 10; 10 ]);
        ("  bar}", [ 10; 9; 10; 10; 10; 10 ]);
        ("    ]", [ 9; 9; 8; 9; 9; 9 ]);
        (" }", [ 0; 0; 0; 0; 0; 0 ]);
      ] );
    (4, 2, [ ("   (", [ 5; 5; 5; 3; 5; 5 ]); ("  )", [ 0; 0; 0; 0; 0; 0 ]) ]);
    ( 8,
      3,
      [
        ("  \t[foo", [ 11; 8; 9; 11; 11; 11 ]);
        ("   .", [ 9; 8; 9; 9; 9; 9 ]);
        ("  ]", [ 0; 0; 0; 0; 0; 0 ]);
      ] );
  ]

let check what actual expected =
  if actual <> expected then failwith ("Cypher parity: " ^ what)

let () =
  check "mode name" mode.name "cypher";
  check "mode metadata" mode.language_data None;
  check "merge tokens" mode.merge_tokens true;
  List.iter
    (fun (name, line, expected) ->
      check name
        (scan ~tab_size:4 ~unit_width:2 (mode.start_state 2) line)
        expected)
    token_fixtures;
  List.iter
    (fun (style, words) ->
      List.iter
        (fun word ->
          List.iter
            (fun spelling ->
              check ("word " ^ spelling)
                (scan ~tab_size:4 ~unit_width:2 (mode.start_state 2)
                   (text spelling))
                [ style (String.length spelling) ])
            [ word; String.uppercase_ascii word ])
        (String.split_on_char ' ' words))
    word_fixtures;
  let next = List.map text [ "next"; "]"; "}"; ")"; " ]"; "" ] in
  List.iter
    (fun (tab_size, unit_width, lines) ->
      let state = mode.start_state unit_width in
      List.iter
        (fun (line, expected) ->
          ignore (scan ~tab_size ~unit_width state (text line));
          let indent after = mode.indent state after ~unit_width in
          let expected = List.map (fun col -> Some col) expected in
          check ("indent after " ^ line) (List.map indent next) expected)
        lines)
    indent_fixtures;
  let original = mode.start_state 2 in
  let scan_line state line =
    ignore (scan ~tab_size:4 ~unit_width:2 state (text line))
  in
  let indent state after = mode.indent state (text after) ~unit_width:2 in
  let override = mode.start_state 2 in
  ignore
    (scan ~override_indent:13 ~tab_size:4 ~unit_width:2 override (text "("));
  check "override indent"
    (indent override "next", indent override ")")
    (Some 15, Some 13);
  List.iter (scan_line original) [ "{"; "    item" ];
  let branch = mode.copy_state original in
  check "original indent before branch advances" (indent original "next")
    (Some 6);
  mode.blank_line branch 2;
  check "blank line preserves context" (indent branch "next") (Some 6);
  scan_line branch " next";
  check "new indent in copy" (indent branch "next") (Some 2);
  check "new indent shared with original" (indent original "next") (Some 2);
  scan_line branch "}";
  check "popping contexts only changes the copy" (indent branch "next") (Some 0);
  check "original still has pattern" (indent original "next") (Some 2)
