(* Fixtures captured from @codemirror/legacy-modes 6.5.5 at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7 with @codemirror/language 6.13.1. *)
open Codemirror_ml_legacy_modes
module Editor = Codemirror_ml_state.Editor_state
module Key = Codemirror_ml_state.Typed_key
open Mode

let token_line mode state input =
  let stream = Stream.create ~tab_size:4 ~indent_unit:3 input in
  let rec tokens acc =
    if Stream.eol stream then List.rev acc
    else
      let from = Stream.pos stream in
      Stream.set_start stream from;
      let style = mode.Parser.token stream state in
      let stop = Stream.pos stream in
      if stop <= from then failwith "SQL tokenizer did not advance";
      tokens ((stop, style) :: acc)
  in
  tokens []

let check name mode lines =
  let state = mode.Parser.start_state 3 in
  List.iter
    (fun (line, expected_indent, expected_tokens) ->
      let input = text line in
      let trimmed = Stream.create ~tab_size:4 ~indent_unit:3 input in
      ignore (Stream.eat_space trimmed);
      let start = Stream.pos trimmed in
      let after = Text.sub input start (Text.length input - start) in
      if mode.indent state after ~unit_width:3 <> expected_indent then
        failwith (name ^ " indentation: " ^ line);
      let actual = token_line mode state input in
      if actual <> expected_tokens then
        let show tokens =
          List.map
            (fun (stop, style) ->
              Printf.sprintf "%d:%s" stop (Option.value ~default:"null" style))
            tokens
          |> String.concat " "
        in
        failwith
          (Printf.sprintf "%s tokens: %s\nexpected %s\nactual   %s" name line
             (show expected_tokens) (show actual)))
    lines

let find (type a) (key : a Key.t) (data : metadata) =
  let rec loop : metadata -> a option = function
    | [] -> None
    | Editor.Language_data.Value (other, value) :: rest -> (
        match Key.equal key other with
        | Some Key.Refl -> Some value
        | None -> loop rest)
  in
  loop data

let check_metadata expected_line mode =
  let data = Option.get mode.Parser.language_data in
  assert (mode.name = "sql");
  assert mode.merge_tokens;
  assert (
    find comment_tokens data
    = Some
        {
          line = Some expected_line;
          block = Some { open_ = "/*"; close = "*/" };
        });
  assert (find close_brackets data = Some [ "("; "["; "{"; "'"; "\""; "\x60" ]);
  assert (find electric_input data = None);
  assert (find indent_on_input data = None)

let custom =
  let eat_ascii stream =
    Stream.eat_while stream
      (Stream.Predicate
         (fun text ->
           let unit = Text.get text 0 in
           unit >= 97 && unit <= 122))
  in
  Sql.sql ~client:[ "cli" ] ~atoms:[ "yes"; "Key"; "key" ] ~builtin:[ "data" ]
    ~keywords:[ "foo" ] ~date_sql:[ "day" ]
    ~support:[ Sql.Comment_slash_slash; Sql.Comment_hash ]
    ~brackets:(fun c -> List.mem c [ 123; 40; 41; 125 ])
    ~operator_chars:(fun c -> c = 37 || c = 61)
    ~punctuation:(( = ) 126)
    ~hooks:
      [
        ( 37,
          fun stream _ ->
            ignore (Stream.eat stream (Stream.String (text "!")));
            Sql.Decline );
        ( 33,
          fun stream _ ->
            ignore (eat_ascii stream);
            Sql.Style None );
        ( 94,
          fun stream _ ->
            ignore (eat_ascii stream);
            Sql.Style (Some "special") );
      ]
    ()

let check_pending_alignment_copy () =
  let mode = Sql.sql () in
  let original = mode.Parser.start_state 3 in
  let stream = Stream.create ~tab_size:4 ~indent_unit:3 (text "select (next") in
  let next state =
    Stream.set_start stream (Stream.pos stream);
    mode.token stream state
  in
  assert (next original = Some "keyword");
  assert (next original = None);
  assert (next original = Some "bracket");
  assert (mode.indent original (text "x") ~unit_width:3 = Some 3);
  let copy = mode.copy_state original in
  ignore (next copy);
  (* CodeMirror's default stream copy shares existing context nodes. *)
  assert (mode.indent original (text "x") ~unit_width:3 = Some 8)

let () =
  check_pending_alignment_copy ();
  let open Sql in
  List.iter (check_metadata "--")
    [
      sql ();
      standard_sql;
      ms_sql;
      sqlite;
      pl_sql;
      hive;
      pg_sql;
      gql;
      gp_sql;
      spark_sql;
      esper;
    ];
  List.iter (check_metadata "#") [ my_sql; maria_db ];
  List.iter (check_metadata "//") [ cassandra; custom ];
  let mode = my_sql in
  let original = mode.start_state 3 in
  ignore (token_line mode original (text "/* outer"));
  let copy = mode.copy_state original in
  assert (
    token_line mode copy (text "*/ select")
    = [ (2, Some "comment"); (3, None); (9, Some "keyword") ]);
  assert (token_line mode original (text "select") = [ (6, Some "comment") ]);
  let lone_surrogate = Text.from_code_point 0xd800 in
  assert (
    token_line standard_sql (standard_sql.start_state 3) lone_surrogate
    = [ (1, None) ]);
  check "sql" (Sql.sql ())
    [
      ( "sElEcT false true NULL unknown integer a FROM tbl;",
        None,
        [
          (6, Some "keyword");
          (7, None);
          (12, Some "atom");
          (13, None);
          (17, Some "atom");
          (18, None);
          (22, Some "atom");
          (23, None);
          (30, None);
          (31, None);
          (38, Some "type");
          (39, None);
          (40, None);
          (41, None);
          (45, Some "keyword");
          (46, None);
          (49, None);
          (50, Some "punctuation");
        ] );
      ( "DATE 'x' time \"y\" TIMESTAMP 'z'",
        None,
        [
          (8, Some "number");
          (9, None);
          (17, Some "number");
          (18, None);
          (31, Some "number");
        ] );
      ( "SELECT (same",
        None,
        [ (6, Some "keyword"); (7, None); (8, Some "bracket"); (12, None) ] );
      ( "     inner [",
        Some 8,
        [ (5, None); (10, None); (11, None); (12, Some "bracket") ] );
      ("\tclosed]", Some 8, [ (1, None); (7, None); (8, Some "bracket") ]);
      (")", Some 7, [ (1, Some "bracket") ]);
      ( "🪶_x -- trailing",
        None,
        [ (1, None); (4, None); (5, None); (16, Some "comment") ] );
      ( "1e+ 1. 1..2 .3 x'AB' 0xff ? ;",
        None,
        [
          (1, Some "number");
          (2, None);
          (3, Some "operator");
          (4, None);
          (5, Some "number");
          (6, None);
          (7, None);
          (8, Some "number");
          (10, None);
          (11, Some "number");
          (12, None);
          (13, None);
          (14, Some "number");
          (15, None);
          (16, None);
          (20, Some "string");
          (21, None);
          (22, Some "number");
          (25, None);
          (26, None);
          (28, Some "macroName");
          (29, Some "punctuation");
        ] );
      ( "select 'unfinished",
        None,
        [ (6, Some "keyword"); (7, None); (18, Some "string") ] );
      ( "  still \\' same' + ``",
        None,
        [
          (16, Some "string");
          (17, None);
          (18, Some "operator");
          (19, None);
          (20, None);
          (21, None);
        ] );
      ( "/* outer /* nested",
        None,
        [ (11, Some "comment"); (18, Some "comment") ] );
      ( " x */ outer */ SELECT",
        None,
        [
          (5, Some "comment");
          (14, Some "comment");
          (15, None);
          (21, Some "keyword");
        ] );
      ("/* first */", None, [ (11, Some "comment") ]);
      ( "after */ ]",
        None,
        [ (8, Some "comment"); (9, None); (10, Some "bracket") ] );
    ];
  check "standard_sql" Sql.standard_sql
    [
      ( "BEGIN 0XAB 0b B'0101' 1. .2 .table ...",
        None,
        [
          (5, Some "keyword");
          (6, None);
          (10, Some "number");
          (11, None);
          (13, Some "number");
          (14, None);
          (21, Some "number");
          (22, None);
          (23, Some "number");
          (24, None);
          (25, None);
          (27, Some "type");
          (28, None);
          (34, Some "type");
          (35, None);
          (38, None);
        ] );
      ("SELECT [", None, [ (6, Some "keyword"); (7, None); (8, Some "bracket") ]);
      ("\tclose]", Some 3, [ (1, None); (6, None); (7, Some "bracket") ]);
      ( "\"one\\\\\\\"two\" UNKNOWN",
        None,
        [ (12, Some "string"); (13, None); (20, Some "atom") ] );
      ( "{d '1999-01-01'} @n N's' # hash",
        None,
        [
          (1, Some "bracket");
          (2, None);
          (3, None);
          (15, Some "string");
          (16, Some "bracket");
          (17, None);
          (19, None);
          (20, None);
          (21, None);
          (24, Some "string");
          (25, None);
          (26, None);
          (27, None);
          (31, None);
        ] );
      ( "SELECT ([)",
        None,
        [
          (6, Some "keyword");
          (7, None);
          (8, Some "bracket");
          (9, Some "bracket");
          (10, Some "bracket");
        ] );
      ( "  ] )",
        Some 8,
        [ (2, None); (3, Some "bracket"); (4, None); (5, Some "bracket") ] );
    ];
  check "ms_sql" Sql.ms_sql
    [
      ( "[identifier] @@session.var @'left' mid 'last' datetime2 'abc' / \
         dbo.proc UNPIVOT",
        None,
        [
          (11, None);
          (12, None);
          (13, None);
          (26, Some "string.special");
          (27, None);
          (61, Some "string.special");
          (62, None);
          (63, Some "operator");
          (64, None);
          (67, None);
          (68, None);
          (72, Some "keyword");
          (73, None);
          (80, Some "atom");
        ] );
      ( "{TS '2001'} { d \"x\" } { ts 'x' }",
        None,
        [
          (1, Some "bracket");
          (3, None);
          (4, None);
          (10, Some "string");
          (11, Some "bracket");
          (12, None);
          (13, Some "bracket");
          (14, None);
          (15, None);
          (16, None);
          (18, None);
          (19, None);
          (20, None);
          (21, Some "bracket");
          (22, None);
          (23, Some "bracket");
          (24, None);
          (26, None);
          (27, None);
          (30, Some "string");
          (31, None);
          (32, Some "bracket");
        ] );
      ( "select 'no \\''",
        None,
        [
          (6, Some "keyword");
          (7, None);
          (13, Some "string");
          (14, Some "string");
        ] );
      ("x ?; ? next ?", None, [ (13, Some "string") ]);
    ];
  check "my_sql" Sql.my_sql
    [
      ( "select 0xA 0b 0B1 .42e-5 42. _utf8'x' n\"y\" .db",
        None,
        [
          (6, Some "keyword");
          (7, None);
          (10, Some "number");
          (11, None);
          (13, Some "number");
          (14, None);
          (15, Some "number");
          (17, None);
          (18, None);
          (24, Some "number");
          (25, None);
          (28, Some "number");
          (29, None);
          (34, Some "keyword");
          (37, Some "string");
          (38, None);
          (39, Some "keyword");
          (42, Some "string");
          (43, None);
          (46, Some "type");
        ] );
      ( "`a``b` `unterminated",
        None,
        [ (6, Some "string.special"); (7, None); (20, Some "string.special") ]
      );
      ( "@@local.var @`name` \\\\N \\N \\g # comment",
        None,
        [
          (11, Some "string.special");
          (12, None);
          (19, Some "string.special");
          (20, None);
          (21, None);
          (23, Some "atom");
          (24, None);
          (26, Some "atom");
          (27, None);
          (29, Some "string.special");
          (30, None);
          (39, Some "comment");
        ] );
      ( "--no space",
        None,
        [ (2, Some "operator"); (4, Some "keyword"); (5, None); (10, None) ] );
      ("-- space", None, [ (8, Some "comment") ]);
      ("# tail", None, [ (6, Some "comment") ]);
      ( "1... x'' b'' B'0' .5e- .A$",
        None,
        [
          (1, Some "number");
          (4, None);
          (5, None);
          (8, Some "number");
          (9, None);
          (10, None);
          (12, Some "string");
          (13, None);
          (17, Some "number");
          (18, None);
          (20, Some "number");
          (21, None);
          (22, Some "operator");
          (23, None);
          (26, Some "type");
        ] );
      ( "select /* x /* y */ z */ from",
        None,
        [
          (6, Some "keyword");
          (7, None);
          (14, Some "comment");
          (19, Some "comment");
          (24, Some "comment");
          (25, None);
          (29, Some "keyword");
        ] );
    ];
  check "maria_db" Sql.maria_db
    [
      ( "always returning accessible current_timestamp _utf8withoutquote --no",
        None,
        [
          (6, Some "keyword");
          (7, None);
          (16, None);
          (17, None);
          (27, Some "keyword");
          (28, None);
          (45, Some "keyword");
          (46, None);
          (63, None);
          (64, None);
          (66, Some "operator");
          (68, Some "keyword");
        ] );
      ( "a.-5 N'standard' `abc`",
        None,
        [
          (1, None);
          (2, None);
          (3, Some "operator");
          (4, Some "number");
          (5, None);
          (6, Some "keyword");
          (16, Some "string");
          (17, None);
          (22, Some "string.special");
        ] );
      ("-- yes", None, [ (6, Some "comment") ]);
    ];
  check "sqlite" Sql.sqlite
    [
      ( "SELECT :ident @x ?23 $3 \"quoted\" \"bad",
        None,
        [
          (6, Some "keyword");
          (7, None);
          (13, Some "string.special");
          (14, None);
          (16, Some "string.special");
          (17, None);
          (20, Some "string.special");
          (21, None);
          (23, Some "string.special");
          (24, None);
          (32, Some "string.special");
          (33, None);
          (37, Some "string.special");
        ] );
      ( "`back` ?; attach real true current_date datetime \"abc\"",
        None,
        [
          (6, Some "string.special");
          (7, None);
          (8, None);
          (9, Some "punctuation");
          (10, None);
          (16, Some "keyword");
          (17, None);
          (21, Some "type");
          (22, None);
          (26, None);
          (27, None);
          (39, Some "atom");
          (40, None);
          (54, Some "number");
        ] );
      ( "1. .1 0xff [] -- comment",
        None,
        [
          (2, Some "number");
          (3, None);
          (5, Some "number");
          (6, None);
          (7, Some "number");
          (10, None);
          (11, None);
          (12, Some "bracket");
          (13, Some "bracket");
          (14, None);
          (24, Some "comment");
        ] );
    ];
  check "cassandra" Sql.cassandra
    [
      ( "select infinity NaN TRUE ascii frozen // comment",
        None,
        [
          (6, Some "keyword");
          (7, None);
          (15, Some "atom");
          (16, None);
          (19, Some "keyword");
          (20, None);
          (24, Some "atom");
          (25, None);
          (30, Some "type");
          (31, None);
          (37, Some "type");
          (38, None);
          (48, Some "comment");
        ] );
      ( "a + - >= <> 2. .2 0xA $$",
        None,
        [
          (1, None);
          (2, None);
          (3, None);
          (4, None);
          (5, None);
          (6, None);
          (8, Some "operator");
          (9, None);
          (11, Some "operator");
          (12, None);
          (14, Some "number");
          (15, None);
          (16, None);
          (17, Some "number");
          (18, None);
          (19, Some "number");
          (21, None);
          (22, None);
          (23, None);
          (24, None);
        ] );
      ( "date 'no' BEGIN",
        None,
        [
          (4, None);
          (5, None);
          (9, Some "string");
          (10, None);
          (15, Some "keyword");
        ] );
    ];
  check "pl_sql" Sql.pl_sql
    [
      ( "prompt ACCEPT NVL SYS_REFCURSOR bool N'x' true null .5 42. \"x\"",
        None,
        [
          (6, None);
          (7, None);
          (13, Some "keyword");
          (14, None);
          (17, Some "type");
          (18, None);
          (31, None);
          (32, None);
          (36, None);
          (37, None);
          (38, Some "keyword");
          (41, Some "string");
          (42, None);
          (46, Some "atom");
          (47, None);
          (51, Some "atom");
          (52, None);
          (54, Some "number");
          (55, None);
          (57, Some "number");
          (58, None);
          (59, None);
          (62, Some "string");
        ] );
      ( "SELECT /* ! */ TIMESTAMP  'now';",
        None,
        [
          (6, Some "keyword");
          (7, None);
          (14, Some "comment");
          (15, None);
          (31, Some "number");
          (32, Some "punctuation");
        ] );
    ];
  check "hive" Sql.hive
    [
      ( "DESCRIBE parquet schema key_type uniontype .hidden DATE 'yes' time \
         'no' 0b010",
        None,
        [
          (8, Some "keyword");
          (9, None);
          (16, None);
          (17, None);
          (23, Some "keyword");
          (24, None);
          (32, Some "type");
          (33, None);
          (42, Some "type");
          (43, None);
          (50, Some "type");
          (51, None);
          (61, Some "number");
          (62, None);
          (66, None);
          (67, None);
          (71, Some "string");
          (72, None);
          (77, Some "number");
        ] );
      ( "$elem$ array true \"enclosed\" .2",
        None,
        [
          (5, None);
          (6, None);
          (7, None);
          (12, Some "type");
          (13, None);
          (17, Some "atom");
          (18, None);
          (28, Some "string");
          (29, None);
          (31, Some "type");
        ] );
    ];
  check "pg_sql" Sql.pg_sql
    [
      ( "SELECT e'esc\\'aped' e\"not constant\" 'no \\' quote'",
        None,
        [
          (6, Some "keyword");
          (7, None);
          (8, Some "keyword");
          (19, Some "string");
          (20, None);
          (21, None);
          (25, None);
          (26, None);
          (34, Some "keyword");
          (35, None);
          (36, None);
          (42, Some "string");
          (43, None);
          (48, Some "keyword");
          (49, Some "string");
        ] );
      ( "plain' <> # @ ? next _UTF8'str' .db double varying unknown",
        None,
        [
          (6, Some "string");
          (7, None);
          (9, Some "operator");
          (10, None);
          (11, Some "operator");
          (12, None);
          (13, Some "operator");
          (14, None);
          (16, Some "macroName");
          (20, Some "keyword");
          (21, None);
          (26, Some "keyword");
          (31, Some "string");
          (32, None);
          (35, Some "type");
          (36, None);
          (42, Some "type");
          (43, None);
          (50, Some "type");
          (51, None);
          (58, Some "atom");
        ] );
      ("E'line", None, [ (1, Some "keyword"); (6, Some "string") ]);
      ( "second' COPY table foo",
        None,
        [
          (7, Some "string");
          (8, None);
          (12, Some "keyword");
          (13, None);
          (18, Some "keyword");
          (19, None);
          (22, None);
        ] );
    ];
  check "gql" Sql.gql
    [
      ( "ANCESTOR DESCENDANT CONTAINS key __key__ NULL true # boolean order",
        None,
        [
          (8, Some "keyword");
          (9, None);
          (19, Some "keyword");
          (20, None);
          (28, Some "keyword");
          (29, None);
          (32, Some "type");
          (33, None);
          (40, Some "type");
          (41, None);
          (45, Some "type");
          (46, None);
          (50, Some "atom");
          (51, None);
          (52, None);
          (53, None);
          (60, Some "type");
          (61, None);
          (66, Some "keyword");
        ] );
      ( "TIMESTAMP 'abc' 0xff 0b .1 \"a\"",
        None,
        [
          (15, Some "number");
          (16, None);
          (17, Some "number");
          (20, None);
          (21, None);
          (22, Some "number");
          (23, None);
          (24, None);
          (25, None);
          (26, Some "number");
          (27, None);
          (29, None);
          (30, None);
        ] );
    ];
  check "gp_sql" Sql.gp_sql
    [
      ( "abort DISTRIBUTED varchar unknown e'no escape constant' n'prefix' .db \
         42.",
        None,
        [
          (5, Some "keyword");
          (6, None);
          (17, Some "keyword");
          (18, None);
          (25, Some "type");
          (26, None);
          (33, Some "atom");
          (34, None);
          (35, None);
          (55, Some "string");
          (56, None);
          (57, Some "keyword");
          (65, Some "string");
          (66, None);
          (69, Some "type");
          (70, None);
          (73, Some "number");
        ] );
      ( "select SOURCE 0xff -- gp",
        None,
        [
          (6, Some "keyword");
          (7, None);
          (13, Some "builtin");
          (14, None);
          (18, Some "number");
          (19, None);
          (24, Some "comment");
        ] );
    ];
  check "spark_sql" Sql.spark_sql
    [
      ( "OPTIMIZE CACHE array rcfile .schema .2 0xff 5. \"string\" TRUE",
        None,
        [
          (8, Some "keyword");
          (9, None);
          (14, Some "keyword");
          (15, None);
          (20, Some "type");
          (21, None);
          (27, Some "type");
          (28, None);
          (35, Some "type");
          (36, None);
          (38, Some "number");
          (39, None);
          (40, Some "number");
          (43, None);
          (44, None);
          (45, Some "number");
          (46, None);
          (47, None);
          (55, Some "string");
          (56, None);
          (60, Some "atom");
        ] );
      ( "select /* trap */ col from t",
        None,
        [
          (6, Some "keyword");
          (7, None);
          (17, Some "comment");
          (18, None);
          (21, None);
          (22, None);
          (26, Some "keyword");
          (27, None);
          (28, None);
        ] );
    ];
  check "esper" Sql.esper
    [
      ( "SELECT source where time 'now' date 'not a literal' varchar 0xff .1 ??",
        None,
        [
          (6, Some "keyword");
          (7, None);
          (13, Some "builtin");
          (14, None);
          (19, Some "keyword");
          (20, None);
          (30, Some "number");
          (31, None);
          (35, None);
          (36, None);
          (51, Some "string");
          (52, None);
          (59, None);
          (60, None);
          (64, Some "number");
          (65, None);
          (67, Some "number");
          (68, None);
          (70, Some "operator");
        ] );
      ( "# // -- comments",
        None,
        [
          (1, Some "operator");
          (2, None);
          (4, Some "operator");
          (5, None);
          (16, Some "comment");
        ] );
    ];
  check "custom" custom
    [
      ( "foo FOO data yes KEY cli DATE 'x' day 'x' true",
        None,
        [
          (3, Some "keyword");
          (4, None);
          (7, Some "keyword");
          (8, None);
          (12, Some "type");
          (13, None);
          (16, Some "atom");
          (17, None);
          (20, Some "atom");
          (21, None);
          (24, Some "builtin");
          (25, None);
          (29, None);
          (30, None);
          (33, Some "string");
          (34, None);
          (41, Some "number");
          (42, None);
          (46, None);
        ] );
      ( "[{TS 'x'}] !foo ^bar %!%= ~~ // end",
        None,
        [
          (1, None);
          (2, Some "bracket");
          (4, None);
          (5, None);
          (8, Some "string");
          (9, Some "bracket");
          (10, None);
          (11, None);
          (15, None);
          (16, None);
          (20, Some "special");
          (21, None);
          (25, Some "operator");
          (26, None);
          (28, Some "punctuation");
          (29, None);
          (35, Some "comment");
        ] );
      ( "%= # end",
        None,
        [ (2, Some "operator"); (3, None); (8, Some "comment") ] );
    ];
  ()
