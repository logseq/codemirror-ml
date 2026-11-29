module Legacy = Codemirror_ml_legacy_modes
module Mode = Legacy.Mode
module Stream = Mode.Stream
module Parser = Mode.Parser
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let parser = Legacy.Perl.perl

let tokens state line =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 line in
  if Stream.eol stream then parser.blank_line state 2;
  let rec read spans =
    if Stream.eol stream then List.rev spans
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = parser.token stream state in
      let stop = Stream.pos stream in
      if stop <= start then failwith "Perl tokenizer made no progress";
      read ((stop, style) :: spans)
  in
  read []

let check_tokens name state line expected =
  let expected =
    List.map
      (fun (stop, style) -> (stop, if style = "" then None else Some style))
      expected
  in
  let actual = tokens state (Mode.text line) in
  if actual <> expected then
    let show spans =
      spans
      |> List.map (fun (stop, style) ->
          Printf.sprintf "%d:%s" stop (Option.value style ~default:"<null>"))
      |> String.concat " "
    in
    failwith
      (Printf.sprintf "%s, line %S\nexpected %s\nactual   %s" name line
         (show expected) (show actual))

let rec find_data : type a. a Key.t -> Data.value list -> a option =
 fun key -> function
  | [] -> None
  | Data.Value (candidate, value) :: rest -> (
      match Key.equal key candidate with
      | Some Key.Refl -> Some value
      | None -> find_data key rest)

let check_contract () =
  assert (parser.name = "perl" && parser.merge_tokens);
  let data = Option.get parser.language_data in
  assert (List.length data = 2);
  assert (
    find_data Mode.comment_tokens data
    = Some { Mode.line = Some "#"; block = None });
  let word_chars = Option.get (find_data Data.word_chars data) in
  assert (Codemirror_ml_state.Utf16.length word_chars = 1);
  assert (Codemirror_ml_state.Utf16.get word_chars 0 = Char.code '$');
  let state = parser.start_state 8 in
  assert (parser.indent state (Mode.text "}") ~unit_width:4 = None);
  assert (find_data Mode.electric_input data = None);
  assert (find_data Mode.indent_on_input data = None)

let check_copies () =
  let check name opener opening (left, left_expected) (right, right_expected) =
    let original = parser.start_state 2 in
    check_tokens name original opener opening;
    let fork = parser.copy_state original in
    check_tokens name original left left_expected;
    check_tokens name fork right right_expected
  in
  check "unfinished quote copy" "'open"
    [ (5, "string") ]
    ("close';", [ (6, "string"); (7, "") ])
    ("still open", [ (10, "string") ]);
  check "pending replacement copy" "s/one/"
    [ (6, "string.special") ]
    ("two/g;", [ (5, "string.special"); (6, "") ])
    ("  three/p", [ (2, ""); (9, "string.special") ]);
  check "heredoc copy" "<<DONE"
    [ (6, "string") ]
    ("DONE", [ (4, "string") ])
    ("say 1", [ (5, "string") ])

let check_surrogates () =
  let line =
    match Mode.Text.of_code_units [| 0xd800; 0x27; 0xdc00; 0x27; 0x30 |] with
    | Ok text -> text
    | Error _ -> assert false
  in
  assert (
    tokens (parser.start_state 2) line
    = [ (1, None); (4, Some "string"); (5, Some "number") ])

let () =
  List.iter
    (fun (name, lines) ->
      let state = parser.start_state 2 in
      List.iter
        (fun (line, expected) -> check_tokens name state line expected)
        lines)
    Perl_fixtures.cases;
  check_contract ();
  check_copies ();
  check_surrogates ()
