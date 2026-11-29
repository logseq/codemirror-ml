module Stream = Codemirror_ml_legacy_modes.Mode.Stream
module Text = Stream.Text
module Fixtures = Livescript_fixtures

let parser = Codemirror_ml_legacy_modes.Livescript.live_script
let unit_width = 7
let text = Codemirror_ml_legacy_modes.Mode.text
let indent state = parser.indent state (text "}") ~unit_width

let check_equal label expected actual =
  if expected <> actual then
    failwith (Printf.sprintf "%s: expected %S, got %S" label expected actual)

let check_indent label expected state =
  if indent state <> Some expected then
    failwith (Printf.sprintf "%s: expected indentation %d" label expected)

let check_line name state index (input, expected, expected_indent) =
  let input =
    match input with
    | Fixtures.Utf8 value -> text value
    | Fixtures.Code_units value -> Text.of_code_units value |> Result.get_ok
  in
  let stream = Stream.create ~tab_size:4 ~indent_unit:unit_width input in
  let label = Printf.sprintf "%s, line %d" name (index + 1) in
  if Stream.eol stream then parser.blank_line state unit_width;
  let rec collect tokens =
    if Stream.eol stream then String.concat "," (List.rev tokens)
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = parser.token stream state in
      let stop = Stream.pos stream in
      if stop <= start || stop > Text.length input then
        failwith (Printf.sprintf "%s: invalid span %d..%d" label start stop);
      let token =
        Printf.sprintf "%d:%s:%d" stop
          (Option.value style ~default:"<no style>")
          (indent state |> Option.get)
      in
      collect (token :: tokens)
  in
  check_equal label expected (collect []);
  check_indent label expected_indent state

let check_lines name state lines = List.iteri (check_line name state) lines

let () =
  check_equal "parser name" "livescript" parser.name;
  if parser.language_data <> None then failwith "unexpected language data";
  if not parser.merge_tokens then failwith "expected default token merging";
  let start () = parser.start_state unit_width in
  check_indent "initial state" 0 (start ());
  List.iter
    (fun (name, lines) -> check_lines name (start ()) lines)
    Fixtures.cases;
  let original = start () in
  check_lines "copy prefix" original Fixtures.copy_prefix;
  let fork = parser.copy_state original in
  check_lines "original continuation" original Fixtures.copy_original;
  check_indent "copy retained prefix indentation" 4 fork;
  check_lines "fork continuation" fork Fixtures.copy_fork;
  check_indent "original indentation after fork advances" 0 original
