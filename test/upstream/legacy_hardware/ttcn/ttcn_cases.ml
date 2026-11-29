(* Supplemental cases derived from @codemirror/legacy-modes 6.5.5, TTCN
   at cee55a6909d5497a48960d19ed7d53ce8e5d59a7, using the published
   @codemirror/streamparser 6.0.0 StringStream.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Mode = Codemirror_ml_legacy_modes.Mode
module Stream = Mode.Stream
module Text = Mode.Text
module State = Codemirror_ml_state
module Editor = State.Editor_state

let ttcn = Codemirror_ml_legacy_modes.Ttcn.ttcn
let check name expected actual = if actual <> expected then failwith name

let render_spans spans =
  spans
  |> List.map (fun (from, to_, style) ->
      Printf.sprintf "%d-%d %s" from to_ (Option.value ~default:"<none>" style))
  |> String.concat ", "

let check_line state text expected_ends =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 text in
  let rec tokenize rev =
    if Stream.eol stream then List.rev rev
    else
      let from = Stream.pos stream in
      Stream.set_start stream from;
      let style = ttcn.token stream state in
      let to_ = Stream.pos stream in
      if to_ <= from then failwith "TTCN tokenizer did not advance";
      tokenize ((from, to_, style) :: rev)
  in
  let _, expected =
    List.fold_left
      (fun (from, rev) (to_, style) ->
        let style = if style = "" then None else Some style in
        (to_, (from, to_, style) :: rev))
      (0, []) expected_ends
  in
  let expected = List.rev expected in
  let actual = tokenize [] in
  if actual <> expected then
    failwith
      (Printf.sprintf "Expected [%s], got [%s]" (render_spans expected)
         (render_spans actual))

let check_lines state lines =
  List.iter
    (fun (line, expected) ->
      if line = "" then ttcn.blank_line state 2;
      check_line state (Mode.text line) expected)
    lines

let token_boundaries () =
  List.iter
    (fun lines -> check_lines (ttcn.start_state 2) lines)
    [
      [
        ( "module M { var integer x := 12foo.34; }",
          [
            (6, "keyword");
            (7, "");
            (8, "variable");
            (9, "");
            (10, "punctuation");
            (11, "");
            (14, "keyword");
            (15, "");
            (22, "typeName.standard");
            (23, "");
            (24, "variable");
            (25, "");
            (26, "punctuation");
            (27, "operator");
            (28, "");
            (36, "number");
            (37, "punctuation");
            (38, "");
            (39, "punctuation");
          ] );
      ];
      [
        ( "@tryagain @catch @lazy @TRY @@lazy /+&&=>! ^name |next ~z",
          [
            (4, "keyword");
            (9, "variable");
            (10, "");
            (16, "keyword");
            (17, "");
            (22, "keyword");
            (23, "");
            (24, "operator");
            (27, "variable");
            (28, "");
            (30, "operator");
            (34, "variable");
            (35, "");
            (42, "operator");
            (43, "");
            (48, "variable");
            (49, "");
            (54, "variable");
            (55, "");
            (57, "variable");
          ] );
      ];
      [
        ( "%abc_09 %é %9 %😀id % #pragma 😀 blanks",
          [
            (7, "atom");
            (8, "");
            (9, "atom");
            (10, "variable");
            (11, "");
            (13, "atom");
            (14, "");
            (15, "atom");
            (19, "variable");
            (20, "");
            (21, "atom");
            (22, "");
            (39, "atom");
          ] );
      ];
      [
        ( "[]{}(),;\\:?. :; /*/ foo",
          [
            (1, "punctuation");
            (2, "punctuation");
            (3, "punctuation");
            (4, "punctuation");
            (5, "punctuation");
            (6, "punctuation");
            (7, "punctuation");
            (8, "punctuation");
            (9, "punctuation");
            (10, "punctuation");
            (11, "punctuation");
            (12, "punctuation");
            (13, "");
            (14, "punctuation");
            (15, "punctuation");
            (16, "");
            (23, "comment");
          ] );
        ("  *", [ (2, ""); (3, "comment") ]);
        ( "/ is still comment */ // eol 😀",
          [ (21, "comment"); (22, ""); (31, "comment") ] );
        ( "start / end",
          [ (5, "def"); (6, ""); (7, "operator"); (8, ""); (11, "variable") ] );
      ];
      [
        ( "'01'b 'abc'H '0'O \"a\"b 'c'X \"d\"h \"e\"Z",
          [
            (5, "string");
            (6, "");
            (12, "string");
            (13, "");
            (17, "string");
            (18, "");
            (22, "string");
            (23, "");
            (26, "string");
            (27, "variable");
            (28, "");
            (32, "string");
            (33, "");
            (36, "string");
            (37, "variable");
          ] );
      ];
      [
        ( "'a\\'b' \"c\\\\\"d \"unclosed\\",
          [
            (6, "string");
            (7, "");
            (12, "string");
            (13, "variable");
            (14, "");
            (24, "string");
          ] );
        ("  ", [ (2, "") ]);
        ("", []);
        ("\t\"o if", [ (1, ""); (3, "string"); (4, ""); (6, "keyword") ]);
      ];
      [
        ( "\tfoo😀 café é¡ \u{00a0}\u{feff}!",
          [
            (1, "");
            (6, "variable");
            (7, "");
            (11, "variable");
            (12, "");
            (14, "variable");
            (17, "");
            (18, "operator");
          ] );
        ( "\u{2028}x\u{1680}y x\u{2000}y x\u{0085}y",
          [
            (1, "");
            (4, "variable");
            (5, "");
            (8, "variable");
            (9, "");
            (10, "variable");
            (12, "variable");
          ] );
      ];
      [
        ( "constructor toString valueOf hasOwnProperty __proto__ \
           propertyIsEnumerable",
          [
            (11, "variable");
            (12, "");
            (20, "variable");
            (21, "");
            (28, "variable");
            (29, "");
            (43, "variable");
            (44, "");
            (53, "variable");
            (54, "");
            (74, "variable");
          ] );
      ];
    ];
  let unpaired =
    Text.of_code_units [| 0xd800; 0x78; 0x20; 0xdc00; 0x20; 0x23; 0xd800 |]
    |> Result.get_ok
  in
  check_line (ttcn.start_state 2) unpaired
    [ (2, "variable"); (3, ""); (4, "variable"); (5, ""); (7, "atom") ]

let copy_continuations () =
  let check_copy style seed finish response =
    let original = ttcn.start_state 3 in
    check_lines original [ (seed, [ (String.length seed, style) ]) ];
    let left = ttcn.copy_state original in
    let right = ttcn.copy_state original in
    check_lines left [ finish; ("alt", [ (3, "keyword") ]) ];
    check_lines right [ ("x alt", [ (5, style) ]); response ];
    check_lines original [ ("z module", [ (8, style) ]) ]
  in
  check_copy "string" "'open"
    ("x'B if", [ (3, "string"); (4, ""); (6, "keyword") ])
    ("'H var", [ (2, "string"); (3, ""); (6, "keyword") ]);
  check_copy "comment" "/* open"
    ("x */ if", [ (4, "comment"); (5, ""); (7, "keyword") ])
    ("*/ var", [ (2, "comment"); (3, ""); (6, "keyword") ])

let completion_words =
  [
    ( "keyword",
      "activate address alive all alt altstep and and4b any break case \
       component const continue control deactivate display do else encode \
       enumerated except exception execute extends extension external for from \
       function goto group if import in infinity inout interleave label \
       language length log match message mixed mod modifies module modulepar \
       mtc noblock not not4b nowait of on optional or or4b out override param \
       pattern port procedure record recursive rem repeat return runs select \
       self sender set signature system template testcase to type union value \
       valueof var variant while with xor xor4b" );
    ( "builtin",
      "bit2hex bit2int bit2oct bit2str char2int char2oct encvalue decomp \
       decvalue float2int float2str hex2bit hex2int hex2oct hex2str int2bit \
       int2char int2float int2hex int2oct int2str int2unichar isbound ischosen \
       ispresent isvalue lengthof log2str oct2bit oct2char oct2hex oct2int \
       oct2str regexp replace rnd sizeof str2bit str2float str2hex str2int \
       str2oct substr unichar2int unichar2char enum2int" );
    ("def", "read running start stop timeout");
    ( "def",
      "call catch check clear getcall getreply halt raise receive reply send \
       trigger" );
  ]

let additional_words =
  [
    ( "typeName.standard",
      "anytype bitstring boolean char charstring default float hexstring \
       integer objid octetstring universal verdicttype timer" );
    ( "def",
      "create connect disconnect done kill killed map unmap getverdict \
       setverdict action apply derefers refers" );
    ("string", "error fail inconc none pass true false null NULL omit");
    ("modifier", "private public friend");
    ("atom", "complement ifpresent subset superset permutation");
  ]

let words_and_language_data () =
  check "mode name" "ttcn" ttcn.name;
  let state = ttcn.start_state 4 in
  List.iter
    (fun (style, words) ->
      String.split_on_char ' ' words
      |> List.iter (fun word ->
          check_lines state [ (word, [ (String.length word, style) ]) ]))
    (completion_words @ additional_words);
  check_lines state
    [ ("f({", [ (1, "variable"); (2, "punctuation"); (3, "punctuation") ]) ];
  let metadata =
    match ttcn.language_data with
    | Some metadata -> metadata
    | None -> failwith "missing TTCN language data"
  in
  let extensions =
    State.Facet.of_ Editor.language_data (fun _ _ _ -> [ metadata ])
  in
  let editor = Editor.create ~extensions () in
  let data key = Editor.language_data_at editor key 0 in
  check "comment tokens"
    [
      ({ line = Some "//"; block = Some { open_ = "/*"; close = "*/" } }
        : Mode.comment_tokens);
    ]
    (data Mode.comment_tokens);
  check "completion words and source order"
    [
      List.concat_map
        (fun (_, words) -> String.split_on_char ' ' words)
        completion_words;
    ]
    (data Mode.autocomplete);
  check "no electric-input pattern" [] (data Mode.electric_input);
  check "no close-brackets override" [] (data Mode.close_brackets);
  check "no word-character override" [] (data Editor.Language_data.word_chars);
  let indent_on_input =
    match data Mode.indent_on_input with
    | [ matches ] -> matches
    | _ -> failwith "expected one indent-on-input value"
  in
  List.iter
    (fun (line, expected) ->
      check
        ("indent on input " ^ line)
        expected
        (indent_on_input (Mode.text line));
      check
        ("default stream indentation " ^ line)
        None
        (ttcn.indent state (Mode.text line) ~unit_width:4))
    [
      ("{", true);
      ("}", true);
      ("\t \u{00a0}\u{feff}}", true);
      ("\r\n{", true);
      ("{\n", false);
      (" } ", false);
      ("{{", false);
      ("a{", false);
      ("", false);
      ("\u{0085}}", false);
      ("\u{2028}{", true);
      ("}\u{2029}", false);
      ("\u{200b}}", false);
    ]

let () =
  token_boundaries ();
  copy_continuations ();
  words_and_language_data ()
