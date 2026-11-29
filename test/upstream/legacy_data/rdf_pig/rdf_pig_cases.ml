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
      if stop <= from then failwith "Legacy tokenizer did not advance";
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

let check_rdf_data mode =
  let data = Option.get mode.Parser.language_data in
  assert (find comment_tokens data = Some { line = Some "#"; block = None });
  assert (find electric_input data = None);
  assert (find indent_on_input data = None);
  assert mode.merge_tokens

let check_completion_data () =
  let data = Option.get Pig.pig.Parser.language_data in
  let items = Option.get (find autocomplete data) in
  (* Hash the pinned ordered list, including the empty item between functions. *)
  let hash = ref 0 in
  String.iter
    (fun ch -> hash := ((!hash * 31) + Char.code ch) land 0xffffff)
    (String.concat "\n" items);
  assert (List.length items = 175 && !hash = 1576023);
  assert (find comment_tokens data = None);
  assert (find electric_input data = None);
  assert (find indent_on_input data = None);
  assert Pig.pig.merge_tokens

let check_copy mode opener style =
  let state = mode.Parser.start_state 3 in
  ignore (token_line mode state (text opener));
  let copy = mode.copy_state state in
  assert (token_line mode copy (text "two\"") = [ (4, Some style) ]);
  assert (token_line mode state (text "three\"") = [ (6, Some style) ])

let () =
  check_rdf_data Sparql.sparql;
  check_rdf_data Turtle.turtle;
  check_completion_data ();
  check_copy Sparql.sparql "{ \"one" "string";
  check_copy Turtle.turtle "{ \"one" "string";
  check_copy Pig.pig "\"one\\" "error";
  check "sparql" Sparql.sparql
    [
      ( "PREFIX ex: <https://example.com/#x> BASE <urn:base>",
        Some 0,
        [
          (6, Some "keyword");
          (7, None);
          (10, Some "atom");
          (11, None);
          (35, Some "atom");
          (36, None);
          (40, Some "keyword");
          (41, None);
          (51, Some "atom");
        ] );
      ( "select DISTINCT ?ép $变量 ? ?z ?🪶 ?·x ?x·y ?x‿y",
        Some 0,
        [
          (6, Some "keyword");
          (7, None);
          (15, Some "keyword");
          (16, None);
          (19, Some "variableName.local");
          (20, None);
          (23, Some "variableName.local");
          (24, None);
          (25, Some "operator");
          (26, None);
          (28, Some "variableName.local");
          (29, None);
          (30, Some "variableName.local");
          (31, Some "variable");
          (32, Some "variable");
          (33, None);
          (34, Some "variableName.local");
          (36, Some "variable");
          (37, None);
          (41, Some "variableName.local");
          (42, None);
          (46, Some "variableName.local");
        ] );
      ( "WHERE { ?s ex:pred \"one",
        Some 0,
        [
          (5, Some "keyword");
          (6, None);
          (7, Some "bracket");
          (8, None);
          (10, Some "variableName.local");
          (11, None);
          (18, Some "atom");
          (19, None);
          (23, Some "string");
        ] );
      ( "\t  two \\\"still\"@en-US ;",
        Some 11,
        [
          (3, None);
          (15, Some "string");
          (21, Some "meta");
          (22, None);
          (23, Some "bracket");
        ] );
      ( " ex:next [",
        Some 11,
        [ (1, None); (8, Some "atom"); (9, None); (10, Some "bracket") ] );
      ( "  ?s ex:a _:blank .",
        Some 4,
        [
          (2, None);
          (4, Some "variableName.local");
          (5, None);
          (9, Some "atom");
          (10, None);
          (11, Some "variable");
          (17, Some "atom");
          (18, None);
          (19, Some "bracket");
        ] );
      ( " ] ]",
        Some 1,
        [ (1, None); (2, Some "bracket"); (3, None); (4, Some "bracket") ] );
      ("}", Some 6, [ (1, Some "bracket") ]);
      ("\t{", Some 0, [ (1, None); (2, Some "bracket") ]);
      ("  # ignored for alignment", Some 7, [ (2, None); (25, Some "comment") ]);
      ( "  ASK (?x)",
        Some 7,
        [
          (2, None);
          (5, Some "keyword");
          (6, None);
          (7, Some "bracket");
          (9, Some "variableName.local");
          (10, Some "bracket");
        ] );
      ( "  ex:a ex:a.b. ex:a.%ab ex:a.%qz ex:x\\~a ex:x\\.z .",
        Some 7,
        [
          (2, None);
          (6, Some "atom");
          (7, None);
          (13, Some "atom");
          (14, Some "bracket");
          (15, None);
          (23, Some "atom");
          (24, None);
          (29, Some "atom");
          (32, Some "variable");
          (33, None);
          (40, Some "atom");
          (41, None);
          (48, Some "atom");
          (49, None);
          (50, Some "bracket");
        ] );
      ("}", Some 4, [ (1, Some "bracket") ]);
      ( "a..b:c x.:z _:z A: x...:z .:abc%ab \\u1234",
        Some 0,
        [
          (6, Some "atom");
          (7, None);
          (8, Some "variable");
          (9, Some "bracket");
          (11, Some "atom");
          (12, None);
          (13, Some "variable");
          (15, Some "atom");
          (16, None);
          (18, Some "atom");
          (19, None);
          (20, Some "variable");
          (21, Some "bracket");
          (22, Some "bracket");
          (23, Some "bracket");
          (25, Some "atom");
          (26, None);
          (27, Some "bracket");
          (34, Some "atom");
          (35, None);
          (41, Some "variable");
        ] );
      ( "<= < = < <> <abc def> > ?  ? ! ?",
        Some 0,
        [
          (1, Some "operator");
          (2, Some "operator");
          (3, None);
          (4, Some "operator");
          (5, None);
          (6, Some "operator");
          (7, None);
          (8, Some "operator");
          (9, None);
          (11, Some "atom");
          (12, None);
          (16, Some "atom");
          (17, None);
          (20, Some "variable");
          (21, Some "operator");
          (22, None);
          (23, Some "operator");
          (24, None);
          (25, Some "operator");
          (27, None);
          (28, Some "operator");
          (29, None);
          (30, Some "operator");
          (31, None);
          (32, Some "variableName.local");
        ] );
      ( "group_concat(BNODE()) fake rank NOT EXISTS true as \"\\",
        Some 0,
        [
          (12, Some "builtin");
          (13, Some "bracket");
          (18, Some "builtin");
          (19, Some "bracket");
          (20, Some "bracket");
          (21, Some "bracket");
          (22, None);
          (26, Some "variable");
          (27, None);
          (31, Some "variable");
          (32, None);
          (35, Some "keyword");
          (36, None);
          (42, Some "builtin");
          (43, None);
          (47, Some "keyword");
          (48, None);
          (50, Some "keyword");
          (51, None);
          (53, Some "string");
        ] );
      ( "\tline\" )",
        Some 0,
        [ (1, None); (6, Some "string"); (7, None); (8, Some "bracket") ] );
    ];
  check "turtle" Turtle.turtle
    [
      ( "@PrEfIx ex: <https://example.com/#x> . @base <urn:base> .",
        Some 0,
        [
          (7, Some "meta");
          (8, None);
          (10, Some "variableName.special");
          (11, Some "operator");
          (12, None);
          (36, Some "atom");
          (37, None);
          (38, None);
          (39, None);
          (44, Some "meta");
          (45, None);
          (55, Some "atom");
          (56, None);
          (57, None);
        ] );
      ( "a A uppercase Lower 's' ^^xsd:integer +--= &| : _x",
        Some 0,
        [
          (1, Some "meta");
          (2, None);
          (3, Some "meta");
          (4, None);
          (13, Some "keyword");
          (14, None);
          (19, Some "comment");
          (20, None);
          (23, Some "string");
          (24, None);
          (25, Some "keyword");
          (29, Some "variableName.special");
          (30, Some "operator");
          (37, Some "keyword");
          (38, None);
          (42, None);
          (43, None);
          (45, None);
          (46, None);
          (47, Some "operator");
          (48, None);
          (50, Some "keyword");
        ] );
      ( "{ ex:s ex:p [",
        Some 0,
        [
          (1, None);
          (2, None);
          (4, Some "variableName.special");
          (5, Some "operator");
          (6, Some "keyword");
          (7, None);
          (9, Some "variableName.special");
          (10, Some "operator");
          (11, Some "keyword");
          (12, None);
          (13, None);
        ] );
      ( "   ex:q <urn:q> ;",
        Some 3,
        [
          (3, None);
          (5, Some "variableName.special");
          (6, Some "operator");
          (7, Some "keyword");
          (8, None);
          (15, Some "atom");
          (16, None);
          (17, None);
        ] );
      ( "\t  ex:r \"a",
        Some 8,
        [
          (3, None);
          (5, Some "variableName.special");
          (6, Some "operator");
          (7, Some "keyword");
          (8, None);
          (10, Some "string");
        ] );
      ( "  b \\\"c\"@en-US",
        Some 8,
        [
          (2, None);
          (8, Some "string");
          (11, Some "keyword");
          (12, None);
          (14, Some "comment");
        ] );
      (" ] .", Some 0, [ (1, None); (2, None); (3, None); (4, None) ]);
      ("}", Some 0, [ (1, None) ]);
      ( "[ { ex:local ex:Dot.Name /* not a comment */ } ]",
        Some 0,
        [
          (1, None);
          (2, None);
          (3, None);
          (4, None);
          (6, Some "variableName.special");
          (7, Some "operator");
          (12, Some "keyword");
          (13, None);
          (15, Some "variableName.special");
          (16, Some "operator");
          (19, Some "comment");
          (20, None);
          (24, Some "comment");
          (25, None);
          (26, Some "keyword");
          (27, None);
          (28, None);
          (31, Some "keyword");
          (32, None);
          (33, Some "meta");
          (34, None);
          (41, Some "keyword");
          (42, None);
          (43, None);
          (44, Some "keyword");
          (45, None);
          (46, None);
          (47, None);
          (48, None);
        ] );
      ( "Dash-Name: AThing # actual comment",
        Some 0,
        [
          (4, Some "comment");
          (5, None);
          (9, Some "variableName.special");
          (10, Some "operator");
          (11, None);
          (17, Some "comment");
          (18, None);
          (34, Some "comment");
        ] );
      ( "<= < = < <> <abc def> ? # ignored",
        Some 0,
        [
          (2, None);
          (3, None);
          (4, None);
          (5, None);
          (6, None);
          (7, None);
          (8, None);
          (9, None);
          (11, Some "atom");
          (12, None);
          (16, Some "atom");
          (17, None);
          (20, Some "keyword");
          (21, None);
          (22, None);
          (23, Some "keyword");
          (24, None);
          (33, Some "comment");
        ] );
    ];
  check "pig" Pig.pig
    [
      ( "a = LOAD 'foo' USING PigStorage('\\t') AS (name:chararray, n:int);",
        None,
        [
          (1, Some "variable");
          (2, None);
          (3, Some "operator");
          (4, None);
          (8, Some "keyword");
          (9, None);
          (14, Some "error");
          (15, None);
          (20, Some "keyword");
          (21, None);
          (31, Some "builtin");
          (32, None);
          (36, Some "error");
          (37, None);
          (38, None);
          (40, Some "keyword");
          (41, None);
          (42, None);
          (46, Some "variable");
          (47, Some "operator");
          (56, Some "type");
          (57, None);
          (58, None);
          (59, Some "variable");
          (60, Some "operator");
          (63, Some "type");
          (64, None);
          (65, None);
        ] );
      ( "b = foreach a generate GROUP.$0, flatten(group), group., EMPTY, MIN, \
         intavg;",
        None,
        [
          (1, Some "variable");
          (2, None);
          (3, Some "operator");
          (4, None);
          (11, Some "keyword");
          (12, None);
          (13, Some "variable");
          (14, None);
          (22, Some "keyword");
          (23, None);
          (29, Some "variable");
          (31, Some "variable");
          (32, None);
          (33, None);
          (40, Some "keyword");
          (41, None);
          (47, Some "variable");
          (48, None);
          (49, None);
          (55, Some "variable");
          (56, None);
          (57, None);
          (62, Some "variable");
          (63, None);
          (64, None);
          (67, Some "builtin");
          (68, None);
          (69, None);
          (75, Some "builtin");
          (76, None);
        ] );
      ( "UNIoN foo_BAR $x $_ __proto__ 0bad.1 4.. 0xAF *. != -- comment",
        None,
        [
          (5, Some "keyword");
          (6, None);
          (13, Some "variable");
          (14, None);
          (16, Some "variable");
          (17, None);
          (19, Some "variable");
          (20, None);
          (29, Some "variable");
          (30, None);
          (36, Some "number");
          (37, None);
          (40, Some "number");
          (41, None);
          (45, Some "number");
          (46, None);
          (47, Some "operator");
          (48, None);
          (49, None);
          (51, Some "operator");
          (52, None);
          (62, Some "comment");
        ] );
      ("/* outer", None, [ (8, Some "comment") ]);
      ( "still */ SUM 42 / /% -- tail",
        None,
        [
          (8, Some "comment");
          (9, None);
          (12, Some "builtin");
          (13, None);
          (15, Some "number");
          (16, None);
          (17, Some "operator");
          (18, None);
          (20, Some "operator");
          (21, None);
          (28, Some "comment");
        ] );
      ("'unclosed", None, [ (9, Some "error") ]);
      ( "FILTER x \"foo\\",
        None,
        [
          (6, Some "keyword");
          (7, None);
          (8, Some "variable");
          (9, None);
          (14, Some "error");
        ] );
      ( "  still \\\"in\\\" ending\" bytearray",
        None,
        [ (2, None); (22, Some "error"); (23, None); (32, Some "type") ] );
      ( "ſtore ﬂatten ınner ﬃ Foo 🪶x FALSE GROUP) GROUP.\t",
        None,
        [
          (5, Some "keyword");
          (6, None);
          (12, Some "keyword");
          (13, None);
          (18, Some "keyword");
          (19, None);
          (20, Some "variable");
          (21, None);
          (24, Some "variable");
          (25, None);
          (26, Some "variable");
          (28, Some "variable");
          (29, None);
          (34, Some "keyword");
          (35, None);
          (41, Some "variable");
          (42, None);
          (48, Some "variable");
          (49, None);
        ] );
      ( "a/-+/--z +** ||",
        None,
        [
          (1, Some "variable");
          (7, Some "operator");
          (8, Some "variable");
          (9, None);
          (12, Some "operator");
          (13, None);
          (15, Some "operator");
        ] );
    ];
  ()
