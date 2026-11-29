open Codemirror_ml_legacy_modes
open Legacy_fixture
module S = Simple_mode

let ascii_uppercase text =
  String.init (Mode.Text.length text) (fun index ->
      Char.uppercase_ascii (Char.chr (Mode.Text.get text index)))

let test_simple_mode () =
  let open S in
  let r ?flags ?token ?sol ?transition ?indent ?dedent ?dedent_if_line_start
      source =
    rule ~regexp:(regexp ?flags source) ?token ?sol ?transition ?indent ?dedent
      ?dedent_if_line_start ()
  in
  let sample =
    simple_mode_exn ~name:"sample" ~merge_tokens:false
      ~dont_indent_states:[ "quoted" ]
      ~start:
        [
          r ~flags:"i" ~token:(Style "keyword.modifier") ~sol:true ~indent:true
            "OPEN";
          r ~token:(Style "bracket") ~transition:(Push "quoted") {|\{\{|};
          r ~token:(Style "bracket") ~dedent:true ~transition:(Next "aux")
            {|\s*\}|};
          r ~token:(Style "operator") ~dedent:true ~dedent_if_line_start:false
            "!";
          r
            ~token:
              (Compute
                 (fun m ->
                   let word = ascii_uppercase (Option.get m.captures.(2)) in
                   Names [ Some word; Some "unused" ]))
            {|(@)([a-z]+)()|};
          r
            ~token:
              (Captures
                 [ Some "definition.local"; None; Some "punctuation.special" ])
            {|([A-Z])()(\.)|};
          r ~flags:"s" ~token:(Style "string") "a.b";
          r
            ~token:(Captures [ Some "one"; Some "two"; Some "three" ])
            "(a)?(b)(c)?";
          r ~token:(Style "positive") {|(?<!x)\+|};
          r ~transition:(Next "aux") "(?=BL)";
          r ~flags:"u" ~token:(Style "plain") ".";
        ]
      [
        ( "quoted",
          [
            r ~token:(Style "bracket") ~transition:Pop {|\}\}|};
            r ~token:(Style "string") "[^}]+";
          ] );
        ( "aux",
          [
            r ~token:(Style "atom") ~transition:(Next "start") "BL";
            r ~token:(Style "label") "z";
            rule ~transition:(Next "start") ();
          ] );
      ]
  in
  check_lines "simple_mode" sample Simple_mode_golden.lines;
  if sample.name <> "sample" || sample.merge_tokens then
    failwith "simple mode metadata";
  let state = sample.start_state 2 in
  ignore (read_line "simple mode open" sample state (Mode.text "\tOpen"));
  ignore (read_line "simple mode push" sample state (Mode.text "{{"));
  let copy = sample.copy_state state in
  ignore (read_line "simple mode copy pop" sample copy (Mode.text "}}"));
  if sample.indent state Mode.Text.empty ~unit_width:2 <> None then
    failwith "copy leaked its state transition";
  let stream = make_stream (Mode.text "@one") in
  let state = sample.start_state 2 in
  if sample.token stream state <> Some "ONE" then
    failwith "first computed style";
  let copy = sample.copy_state state in
  if sample.token stream copy <> None || Stream.pos stream <> 4 then
    failwith "deferred computed style";
  let raised =
    try
      ignore (sample.token stream state);
      false
    with Invalid_argument _ -> true
  in
  if not raised then failwith "pending capture queue should be shared";
  let expected = Error (Undefined_state "missing") in
  if simple_mode ~start:[ rule ~transition:(Push "missing") () ] [] <> expected
  then failwith "undefined mode state";
  (match simple_mode ~start:[ r "(" ] [] with
  | Error (Invalid_regexp ("(", _)) -> ()
  | _ -> failwith "invalid mode expression");
  let state = sample.start_state 2 in
  let lone = Result.get_ok (Mode.Text.of_code_units [| 0xd800; 0x2b |]) in
  if
    read_line "simple mode lone surrogate" sample state lone
    <> [ (0, 1, Some "plain"); (1, 2, Some "positive") ]
  then failwith "lone UTF-16 code unit"

let test_rust () =
  let mode = Rust.rust in
  check_lines "rust" mode Rust_golden.lines;
  check_metadata mode ~name:"rust" ~line:"//" ~block:("/*", "*/")
    ~electric:[ ("}", true); ("\t}", true); (" } ", false); ("]", false) ]
    ()

let test_factor () =
  let mode = Factor.factor in
  check_lines "factor" mode Factor_golden.lines;
  check_metadata mode ~name:"factor" ~line:"!" ()

let test_nsis () =
  let mode = Nsis.nsis in
  check_lines "nsis" mode Nsis_golden.lines;
  check_metadata mode ~name:"nsis" ~line:"#" ~block:("/*", "*/")
    ~electric:
      [
        ("  SectionGroupEnd", true);
        ("functionEND", true);
        ("!ENDIF", true);
        ("${LoopUntil}", true);
        ("${endunless}", true);
        ("${EndSelect}", false);
        ("!else", false);
        ("SectionEnd ", false);
      ]
    ()

let test_wast () =
  let mode = Wast.wast in
  check_lines "wast" mode Wast_golden.lines;
  check_metadata mode ~name:"wast" ()

let test_dockerfile () =
  let mode = Dockerfile.docker_file in
  check_lines "dockerfile" mode Dockerfile_golden.lines;
  check_metadata mode ~name:"" ~line:"#" ()

let test_simple_mode_callback () =
  let open S in
  let callback matches =
    let names =
      Some
        [
          (Mode.text "head", Some (Mode.text "a"));
          (Mode.text "tail", Some (Mode.text "bc"));
        ]
    in
    let same_group (name, value) (expected_name, expected_value) =
      Mode.Text.equal name expected_name
      && Option.equal Mode.Text.equal value expected_value
    in
    if
      (not (Option.equal (List.equal same_group) matches.groups names))
      || not (Mode.Text.equal matches.input (Mode.text "abc"))
    then failwith "computed style match payload";
    matches.captures.(2) <- Some (Mode.text "b");
    Name "symbol.marker"
  in
  let mode =
    simple_mode_exn ~name:"mutation" ~merge_tokens:false
      ~dont_indent_states:[ "start" ]
      ~start:
        [
          rule
            ~regexp:(regexp "(?<head>a)(?<tail>bc)")
            ~token:(Compute callback) ();
        ]
      []
  in
  if
    metadata mode_name mode <> Some "mutation"
    || metadata merge_tokens mode <> Some false
    || metadata dont_indent_states mode <> Some [ "start" ]
  then failwith "metadata from the simple mode declaration";
  check_lines "simple mode callback" mode
    [
      {
        input = "abc";
        indents = [];
        tokens = [ (0, 1, Some "s"); (1, 2, None); (2, 3, None) ];
      };
    ];
  match simple_mode ~start:[ rule ~regexp:(regexp "\255") () ] [] with
  | Error (Invalid_regexp ("\255", _)) -> ()
  | _ -> failwith "invalid UTF-8 regex source"

let () =
  test_simple_mode ();
  test_simple_mode_callback ();
  test_rust ();
  test_factor ();
  test_nsis ();
  test_wast ();
  test_dockerfile ();
  let counts =
    List.map List.length
      [
        Simple_mode_golden.lines;
        Rust_golden.lines;
        Factor_golden.lines;
        Nsis_golden.lines;
        Wast_golden.lines;
        Dockerfile_golden.lines;
      ]
  in
  Printf.printf "legacy simple modes: %d pinned lines\n"
    (List.fold_left ( + ) 0 counts)
