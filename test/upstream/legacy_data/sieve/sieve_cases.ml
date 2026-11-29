module Mode = Codemirror_ml_legacy_modes.Mode
module Stream = Mode.Stream
module Text = Mode.Text
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key
module Fixture = Sieve_fixture

let sieve = Codemirror_ml_legacy_modes.Sieve.sieve

let input = function
  | Fixture.Utf8 value -> Mode.text value
  | Fixture.Units value -> (
      match Text.of_code_units value with
      | Ok text -> text
      | Error _ -> failwith "Invalid UTF-16 in Sieve fixture")

let show_style = function None -> "<unstyled>" | Some style -> style

let check_line label state index (source, tokens, indents) =
  let line = input source in
  let stream = Stream.create ~tab_size:4 ~indent_unit:3 line in
  if Stream.eol stream then sieve.blank_line state 3;
  List.iter
    (fun (expected_stop, expected_style) ->
      let start = Stream.pos stream in
      if Stream.eol stream then
        failwith (Printf.sprintf "%s line %d: early end of line" label index);
      Stream.set_start stream start;
      let style = sieve.token stream state in
      let stop = Stream.pos stream in
      if stop <> expected_stop || style <> expected_style then
        failwith
          (Printf.sprintf "%s line %d at %d: expected %s to %d, got %s to %d"
             label index start (show_style expected_style) expected_stop
             (show_style style) stop))
    tokens;
  if not (Stream.eol stream) then
    failwith (Printf.sprintf "%s line %d: expected end of line" label index);
  List.iter2
    (fun (unit_width, after) expected ->
      if sieve.indent state (input after) ~unit_width <> Some expected then
        failwith
          (Printf.sprintf "%s line %d: expected indentation %d at width %d"
             label index expected unit_width))
    Fixture.indent_samples indents

let check_lexical (label, base, lines) =
  List.iteri (check_line label (sieve.start_state base)) lines

let check_fork (label, prefix, original, copied) =
  let state = sieve.start_state 0 in
  List.iteri (check_line (label ^ " prefix") state) prefix;
  let snapshot = sieve.copy_state state in
  List.iteri (check_line (label ^ " original") state) original;
  List.iteri (check_line (label ^ " copy") snapshot) copied

let check_metadata () =
  if sieve.name <> Fixture.name || sieve.merge_tokens <> Fixture.merge_tokens then
    failwith "Sieve stream defaults differ from upstream";
  let indent_on_input : Text.t -> bool =
    match (Fixture.language_data_keys, sieve.language_data) with
    | [ "indentOnInput" ], Some [ Data.Value (key, check) ] -> (
        match Key.equal Mode.indent_on_input key with
        | Some Key.Refl -> check
        | None -> failwith "Missing Sieve indent-on-input metadata")
    | _ -> failwith "Unexpected Sieve language metadata"
  in
  List.iteri
    (fun index (source, expected) ->
      if indent_on_input (input source) <> expected then
        failwith (Printf.sprintf "Sieve indent-on-input case %d" index))
    Fixture.indent_on_input

let () =
  List.iter check_lexical Fixture.lexical;
  List.iter check_fork Fixture.forks;
  check_metadata ()
