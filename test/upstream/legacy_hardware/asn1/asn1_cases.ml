(* Fixtures recorded with @codemirror/legacy-modes 6.5.5 (cee55a6909d5497a48960d19ed7d53ce8e5d59a7)
   and @codemirror/streamparser 6.0.0. *)

module Asn1 = Codemirror_ml_legacy_modes.Asn1
module Mode = Codemirror_ml_legacy_modes.Mode
module Stream = Mode.Stream
module State = Codemirror_ml_state
module Editor = State.Editor_state

let check label expected actual = if expected <> actual then failwith label

let check_line (mode : _ Mode.t) state input expected =
  let line = Stream.create ~tab_size:4 ~indent_unit:4 (Mode.text input) in
  if Stream.eol line then mode.blank_line state 4;
  let rec collect acc =
    if Stream.eol line then List.rev acc
    else
      let from = Stream.pos line in
      Stream.set_start line from;
      let style = mode.token line state in
      if style = Some "" then failwith ("Unexpected empty style on " ^ input);
      let style = Option.value ~default:"" style in
      let until = Stream.pos line in
      if until <= from || until > Stream.Text.length (Stream.string line) then
        failwith ("Invalid token progress on " ^ input);
      collect ((from, until, style) :: acc)
  in
  let actual = collect [] in
  if expected <> actual then
    let show tokens =
      List.map
        (fun (from, until, style) ->
          Printf.sprintf "(%d, %d, %S)" from until style)
        tokens
      |> String.concat "; "
    in
    failwith
      (Printf.sprintf "%S\n  expected %s\n  got      %s" input (show expected)
         (show actual))

let default_tokens () =
  let mode = Asn1.asn1 () in
  let state = mode.start_state 4 in
  List.iter
    (fun (input, expected) -> check_line mode state input expected)
    [
      ( "DEFINITIONS ADD OPTIONAL deprecated IMPLICIT INTEGER ATTRIBUTES \
         read-only",
        [
          (0, 11, "keyword");
          (11, 12, "");
          (12, 15, "variableName");
          (15, 16, "");
          (16, 24, "atom");
          (24, 25, "");
          (25, 35, "comment");
          (35, 36, "");
          (36, 44, "typeName");
          (44, 45, "");
          (45, 52, "modifier");
          (52, 53, "");
          (53, 63, "modifier");
          (63, 64, "");
          (64, 73, "modifier");
        ] );
      ( "DEFINITIONS definitions toString __proto__ éWord 😀INTEGER",
        [
          (0, 11, "keyword");
          (11, 12, "");
          (12, 23, "variableName");
          (23, 24, "");
          (24, 32, "variableName");
          (32, 33, "");
          (33, 42, "variableName");
          (42, 43, "");
          (43, 48, "variableName");
          (48, 49, "");
          (49, 50, "variableName");
          (50, 58, "variableName");
        ] );
      ( "\t{[()]} ::= ,; |^^| -- trailing INTEGER 😀",
        [
          (0, 1, "");
          (1, 2, "punctuation");
          (2, 3, "punctuation");
          (3, 4, "punctuation");
          (4, 5, "punctuation");
          (5, 6, "punctuation");
          (6, 7, "punctuation");
          (7, 8, "");
          (8, 9, "punctuation");
          (9, 10, "punctuation");
          (10, 11, "punctuation");
          (11, 12, "");
          (12, 13, "punctuation");
          (13, 14, "punctuation");
          (14, 15, "");
          (15, 19, "operator");
          (19, 20, "");
          (20, 42, "comment");
        ] );
      ( "1.23abc 9.._x 0xAf -7 +8 .7 a--b --",
        [
          (0, 7, "number");
          (7, 8, "");
          (8, 13, "number");
          (13, 14, "");
          (14, 18, "number");
          (18, 19, "");
          (19, 21, "variableName");
          (21, 22, "");
          (22, 24, "variableName");
          (24, 25, "");
          (25, 27, "variableName");
          (27, 28, "");
          (28, 32, "variableName");
          (32, 33, "");
          (33, 35, "comment");
        ] );
      ( "'101'B 'fF'h '77'O \"p\"b \"q\"x ''H",
        [
          (0, 6, "string");
          (6, 7, "");
          (7, 12, "string");
          (12, 13, "");
          (13, 18, "string");
          (18, 19, "");
          (19, 23, "string");
          (23, 24, "");
          (24, 27, "string");
          (27, 28, "variableName");
          (28, 29, "");
          (29, 32, "string");
        ] );
      ({|'a\'b'o "a\\"H|}, [ (0, 7, "string"); (7, 8, ""); (8, 14, "string") ]);
      ("A \"open😀", [ (0, 1, "variableName"); (1, 2, ""); (2, 9, "string") ]);
      ("", []);
      ("\t  ", [ (0, 3, "") ]);
      ("\tINTEGER 😀", [ (0, 1, ""); (1, 11, "string") ]);
      ( "  end\"H DEFINED",
        [ (0, 2, ""); (2, 7, "string"); (7, 8, ""); (8, 15, "modifier") ] );
      ("  'first\\", [ (0, 2, ""); (2, 9, "string") ]);
      ("'O read-only", [ (0, 2, "string"); (2, 3, ""); (3, 12, "modifier") ]);
    ]

let config_and_checkpoints () =
  let words = List.map Mode.text in
  let high_surrogate =
    Stream.Text.of_code_units [| 0xd83d |] |> Result.get_ok
  in
  let mode =
    Asn1.asn1
      ~keywords:(high_surrogate :: words [ "both"; "special"; "éT"; "as-word" ])
      ~cmip_verbs:(words [ "both"; "verb" ])
      ~compare_types:(words [ "verb"; "atom" ])
      ~status:(words [ "atom"; "status" ])
      ~tags:(words [ "status"; "customTag" ])
      ~storage:(words [ "customTag"; "store" ])
      ~modifier:(words [ "store"; "mod" ])
      ~access_types:(words [ "mod"; "access" ])
      ~multi_line_strings:false ()
  in
  let state = mode.start_state 4 in
  check_line mode state
    "both special éT 😀 as-word verb atom status customTag store mod access"
    [
      (0, 4, "keyword");
      (4, 5, "");
      (5, 12, "keyword");
      (12, 13, "");
      (13, 15, "keyword");
      (15, 16, "");
      (16, 17, "keyword");
      (17, 18, "variableName");
      (18, 19, "");
      (19, 26, "keyword");
      (26, 27, "");
      (27, 31, "variableName");
      (31, 32, "");
      (32, 36, "atom");
      (36, 37, "");
      (37, 43, "comment");
      (43, 44, "");
      (44, 53, "typeName");
      (53, 54, "");
      (54, 59, "modifier");
      (59, 60, "");
      (60, 63, "modifier");
      (63, 64, "");
      (64, 70, "modifier");
    ];
  check_line mode state
    "DEFINITIONS ADD OPTIONAL current APPLICATION INTEGER ATTRIBUTE read-only"
    [
      (0, 11, "variableName");
      (11, 12, "");
      (12, 15, "variableName");
      (15, 16, "");
      (16, 24, "variableName");
      (24, 25, "");
      (25, 32, "variableName");
      (32, 33, "");
      (33, 44, "variableName");
      (44, 45, "");
      (45, 52, "variableName");
      (52, 53, "");
      (53, 62, "variableName");
      (62, 63, "");
      (63, 72, "variableName");
    ];
  check_line mode state "\"copy" [ (0, 5, "string") ];
  let copy = mode.copy_state state in
  check_line mode state "end\"b both"
    [ (0, 5, "string"); (5, 6, ""); (6, 10, "keyword") ];
  check_line mode copy "continue 😀" [ (0, 11, "string") ];
  check_line mode state "both" [ (0, 4, "keyword") ];
  check_line mode copy "close\"O special"
    [ (0, 7, "string"); (7, 8, ""); (8, 15, "keyword") ];
  let empty = Asn1.asn1 ~keywords:[] () in
  check_line empty (empty.start_state 4) "DEFINITIONS OBJECT INTEGER"
    [
      (0, 11, "variableName");
      (11, 12, "");
      (12, 18, "modifier");
      (18, 19, "");
      (19, 26, "modifier");
    ]

let metadata_and_indent () =
  let mode = Asn1.asn1 () in
  check "name" "asn1" mode.name;
  check "default token merging" true mode.merge_tokens;
  let parser_state = mode.start_state 4 in
  check_line mode parser_state "{ field"
    [ (0, 1, "punctuation"); (1, 2, ""); (2, 7, "variableName") ];
  List.iter
    (fun input ->
      check
        ("no indent callback for " ^ input)
        None
        (mode.indent parser_state (Mode.text input) ~unit_width:4))
    [ "next"; "}"; "  {" ];
  let metadata =
    match mode.language_data with
    | Some metadata -> metadata
    | None -> failwith "missing ASN.1 language data"
  in
  let extensions =
    State.Facet.of_ Editor.language_data (fun _ _ _ -> [ metadata ])
  in
  let editor = Editor.create ~extensions () in
  check "line comments"
    [ Mode.{ line = Some "--"; block = None } ]
    (Editor.language_data_at editor Mode.comment_tokens 0);
  check "no electric input" []
    (Editor.language_data_at editor Mode.electric_input 0);
  match Editor.language_data_at editor Mode.indent_on_input 0 with
  | [ matches ] ->
      List.iter
        (fun (input, expected) ->
          check
            ("indent on input for " ^ input)
            expected
            (matches (Mode.text input)))
        [
          ("{", true);
          ("}", true);
          ("\t\u{00a0}}", true);
          ("\u{2028}{", true);
          ("\u{feff}{", true);
          ("{ ", false);
          ("{\n", false);
          ("{}", false);
          ("", false);
          ("[", false);
          ("\u{0085}{", false);
          ("\u{200b}}", false);
        ]
  | _ -> failwith "Expected exactly one indent-on-input predicate"

let () =
  default_tokens ();
  config_and_checkpoints ();
  metadata_and_indent ()
