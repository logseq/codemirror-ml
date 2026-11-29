module Legacy = Codemirror_ml_legacy_modes
module Mode = Legacy.Mode
module Stream = Mode.Stream
module Key = Codemirror_ml_state.Typed_key
module Data = Codemirror_ml_state.Editor_state.Language_data

let parser = Legacy.Stylus.stylus

let check location expected actual =
  if expected <> actual then failwith location

let replay ~tab_size ~indent_unit ?override_indent state line =
  let stream = Stream.create ?override_indent ~tab_size ~indent_unit line in
  let rec tokenize count rev =
    if Stream.eol stream then List.rev rev
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = parser.token stream state in
      let stop = Stream.pos stream in
      (* An unquoted document body can return a zero-width string at ')'. *)
      if stop < start then failwith "Stylus moved the stream backwards";
      if count > (2 * Mode.Text.length line) + 10 then
        failwith "Stylus stopped advancing";
      tokenize (count + 1) ((stop, style) :: rev)
  in
  tokenize 0 []

let show_tokens tokens =
  tokens
  |> List.map (fun (stop, style) ->
      Printf.sprintf "%d:%s" stop (Option.value ~default:"-" style))
  |> String.concat " "

let text = function
  | Stylus_fixtures.Utf8 text -> Mode.text text
  | Stylus_fixtures.Units units -> Result.get_ok (Mode.Text.of_code_units units)

let test_case (name, tab_size, indent_unit, lines) =
  let state = parser.start_state 99 in
  List.iteri
    (fun index (source, override_indent, tokens, indents) ->
      let location = Printf.sprintf "%s, line %d" name (index + 1) in
      let source = text source in
      let actual =
        replay ~tab_size ~indent_unit ?override_indent state source
        |> show_tokens
      in
      if actual <> tokens then
        failwith
          (Printf.sprintf "%s\nexpected %s\nreceived %s" location tokens actual);
      List.iter2
        (fun (after, unit_width) expected ->
          let actual = parser.indent state (Mode.text after) ~unit_width in
          if actual <> Some expected then
            failwith
              (Printf.sprintf
                 "%s, indent %S at unit %d, expected %d, received %s" location
                 after unit_width expected
                 (Option.fold ~none:"None" ~some:string_of_int actual)))
        Stylus_fixtures.indent_queries indents)
    lines

let find_data : type a. a Key.t -> Mode.metadata -> a option =
 fun expected ->
  let find (Data.Value (key, value)) : a option =
    match Key.equal key expected with
    | Some Key.Refl -> Some value
    | None -> None
  in
  List.find_map find

let test_metadata () =
  check "parser name" "stylus" parser.name;
  check "merge tokens default" true parser.merge_tokens;
  let data = Option.get parser.language_data in
  check "comment delimiters"
    (Some Mode.{ line = Some "//"; block = Some { open_ = "/*"; close = "*/" } })
    (find_data Mode.comment_tokens data);
  check "electric-input metadata" None (find_data Mode.electric_input data);
  check "close-brackets metadata" None (find_data Mode.close_brackets data);
  check "word-character metadata" None (find_data Data.word_chars data);
  check "full ordered autocomplete metadata" (Some Stylus_fixtures.autocomplete)
    (find_data Mode.autocomplete data);
  let indent_on_input = Option.get (find_data Mode.indent_on_input data) in
  List.iter
    (fun (source, expected) ->
      check
        ("indent on input " ^ source)
        expected
        (indent_on_input (Mode.text source)))
    Stylus_fixtures.indent_on_input

let test_copy () =
  let run state line =
    replay ~tab_size:4 ~indent_unit:2 state (Mode.text line)
  in
  let original = parser.start_state 2 in
  let fork = parser.copy_state original in
  let media_indent () =
    parser.indent original (Mode.text "@media") ~unit_width:2
  in
  check "original media indent before tokenizing the fork" (Some 0)
    (media_indent ());
  ignore (run fork "  .foo");
  check "the fork updates the original's shared line data" (Some 2)
    (media_indent ());
  let indent state = parser.indent state (Mode.text "return") ~unit_width:2 in
  let original = parser.start_state 2 in
  let copy = parser.copy_state original in
  check "initial indent" (Some 0) (indent copy);
  ignore (run original "\tdiv");
  check "upstream shares root context line data" (Some 4) (indent copy);
  let closing_indent state =
    parser.indent state (Mode.text "}") ~unit_width:2
  in
  check "new context is local to the original" (Some 4)
    (closing_indent original);
  check "copy retains its original context pointer" (Some 0)
    (closing_indent copy);
  ignore (run original "/* comment");
  let copy = parser.copy_state original in
  parser.blank_line original 4;
  check "blank line preserves comment state" "2:comment 3:- 4:variable"
    (run original "*/ x" |> show_tokens);
  check "closing a comment in the original preserves the copy's lexer"
    "1:comment"
    (run copy "x" |> show_tokens);
  let original = parser.start_state 2 in
  ignore (run original "@keyframes fade");
  let copy = parser.copy_state original in
  let context_indent state =
    parser.indent state Mode.Text.empty ~unit_width:2
  in
  check "initial keyframes indent" (Some 2) (context_indent copy);
  ignore (run original "    {");
  ignore (run original "    }");
  check "closing a nested keyframes block updates the shared parent indent"
    (Some 4) (context_indent copy)

let () =
  List.iter test_case Stylus_fixtures.cases;
  test_metadata ();
  test_copy ()
