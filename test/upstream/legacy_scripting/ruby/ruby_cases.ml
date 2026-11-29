module Mode = Codemirror_ml_legacy_modes.Mode
module Stream = Mode.Stream
module Editor = Codemirror_ml_state.Editor_state
module Key = Codemirror_ml_state.Typed_key

let ruby = Codemirror_ml_legacy_modes.Ruby.ruby

let tokens state text =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 text in
  let rec read acc =
    if Stream.eol stream then List.rev acc
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = ruby.token stream state in
      let stop = Stream.pos stream in
      if stop <= start then failwith "Ruby token made no progress";
      read ((stop, style) :: acc)
  in
  if Stream.eol stream then ruby.blank_line state 2;
  read []

let show_style = Option.value ~default:"unstyled"

let show_indent = function
  | None -> "none"
  | Some indent -> string_of_int indent

let show_tokens tokens =
  String.concat " "
    (List.map
       (fun (stop, style) -> Printf.sprintf "%d:%s" stop (show_style style))
       tokens)

let check_tokens label expected actual =
  if actual <> expected then
    failwith
      (Printf.sprintf "%s: expected [%s], got [%s]" label (show_tokens expected)
         (show_tokens actual))

let run_cases () =
  List.iter
    (fun (name, lines) ->
      let state = ruby.start_state 2 in
      List.iter
        (fun (line, expected_tokens, (usual_indent, exceptions)) ->
          check_tokens
            (Printf.sprintf "%s: %S" name line)
            expected_tokens
            (tokens state (Mode.text line));
          List.iter
            (fun probe ->
              let expected =
                Option.value
                  (List.assoc_opt probe exceptions)
                  ~default:usual_indent
              in
              let actual = ruby.indent state (Mode.text probe) ~unit_width:2 in
              if actual <> expected then
                failwith
                  (Printf.sprintf "%s: indent %S after %S: expected %s, got %s"
                     name probe line (show_indent expected) (show_indent actual)))
            Ruby_fixtures.indent_probes)
        lines)
    Ruby_fixtures.cases

let run_copy_cases () =
  let original = ruby.start_state 2 in
  ignore (tokens original (Mode.text "def example"));
  let fork = ruby.copy_state original in
  check_tokens "copied context branch"
    [ (3, Some "keyword") ]
    (tokens fork (Mode.text "end"));
  assert (ruby.indent fork (Mode.text "x") ~unit_width:2 = Some 0);
  assert (ruby.indent original (Mode.text "x") ~unit_width:2 = Some 2);
  let original = ruby.start_state 2 in
  ignore (tokens original (Mode.text "\"#$"));
  let fork = ruby.copy_state original in
  let expected_original, expected_fork = Ruby_fixtures.copied_interpolation in
  let line = Mode.text "$x rest\"" in
  check_tokens "original one-token interpolation" expected_original
    (tokens original line);
  check_tokens "copied one-token interpolation" expected_fork (tokens fork line)

let run_unicode_case () =
  let units = [| 0xd800; 0x21; 0x20; 0x3f; 0xdc00; 0x20; 0xdc00; 0x3a |] in
  let line = Result.get_ok (Mode.Text.of_code_units units) in
  check_tokens "unpaired UTF-16 code units"
    [
      (2, Some "variable");
      (3, None);
      (5, Some "string");
      (6, None);
      (8, Some "atom");
    ]
    (tokens (ruby.start_state 2) line)

let run_malformed_indent_case () =
  let state = ruby.start_state 2 in
  ignore (tokens state (Mode.text "%{#{(})"));
  (* The pinned tokenizer produces NaN after this malformed interpolation.
     The shared OCaml contract represents an unavailable indent with None. *)
  assert (ruby.indent state (Mode.text "x") ~unit_width:2 = None)

let run_exhausted_stream_case () =
  let state = ruby.start_state 2 in
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 (Mode.text "") in
  assert (ruby.token stream state = Some "variable" && Stream.pos stream = 0);
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 (Mode.text ".") in
  assert (ruby.token stream state = Some "operator");
  Stream.set_start stream 1;
  assert (ruby.token stream state = Some "property" && Stream.pos stream = 1)

let metadata (type value) (key : value Key.t) =
  let rec find : Mode.metadata -> value option = function
    | [] -> None
    | Editor.Language_data.Value (candidate, value) :: rest -> (
        match Key.equal key candidate with
        | Some Key.Refl -> Some value
        | None -> find rest)
  in
  find (Option.get ruby.language_data)

let run_metadata_cases () =
  assert (ruby.name = "ruby");
  assert ruby.merge_tokens;
  assert (metadata Mode.comment_tokens = Some { line = Some "#"; block = None });
  assert (metadata Mode.autocomplete = Some Ruby_fixtures.keywords);
  assert (metadata Mode.electric_input = None);
  assert (metadata Mode.close_brackets = None);
  let trigger = Option.get (metadata Mode.indent_on_input) in
  List.iter
    (fun (line, expected) ->
      if trigger (Mode.text line) <> expected then
        failwith (Printf.sprintf "Ruby indentOnInput: %S" line))
    [
      ("end", true);
      ("  rescue", true);
      ("\telsif", true);
      ("\u{a0}else", true);
      ("  }", true);
      ("end ", false);
      ("endless", false);
      ("begin", false);
      ("\u{85}else", false);
      ("  }\n", false);
      ("  end # comment", false);
      ("until", false);
    ]

let () =
  run_cases ();
  run_copy_cases ();
  run_unicode_case ();
  run_malformed_indent_case ();
  run_exhausted_stream_case ();
  run_metadata_cases ()
