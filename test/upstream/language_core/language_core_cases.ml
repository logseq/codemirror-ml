open Codemirror_ml_language
module Stream = Codemirror_ml_streamparser.String_stream
module Tokenizer = Codemirror_ml_streamparser.Stream_parser
module Text = Stream.Text

let text input = Result.get_ok (Text.of_utf8 input)
let stream input = Stream.create ~tab_size:4 ~indent_unit:2 input
let check condition message = if not condition then failwith message

(* Isolated assertions from @codemirror/language test/test-syntax.ts,
   commit 21a38068286652eceb17d8e02da88cbed52f8263. *)
let tracks_indent_units () =
  let verify options tab_size width columns rendered =
    let indent = Result.get_ok (Indent.resolve_unit (List.map text options)) in
    check (Indent.get_indent_unit ~tab_size indent = width) "unit width";
    check
      (Text.equal (Indent.indent_string ~tab_size indent ~columns) (text rendered))
      "rendered indentation"
  in
  verify [] 4 2 4 "    ";
  verify [ "   " ] 4 3 4 "    ";
  verify [ "\t" ] 8 8 16 "\t\t";
  verify [ "\u{3000}" ] 4 1 2 "\u{3000}\u{3000}";
  verify [ "\t\t"; "ignored" ] 4 8 10 "\t\t  "

let rejects_bad_indent_units () =
  List.iter
    (fun literal ->
      let candidate = text literal in
      match Indent.resolve_unit [ candidate; text "  " ] with
      | Error (Indent.Invalid_indent_unit input) ->
          check (Text.equal input candidate) "error carries the first invalid unit"
      | Ok _ -> failwith "invalid indent unit was accepted")
    [ ""; "\t "; "hello" ]

let token_progress () =
  let parse ~advance_at =
    Tokenizer.create ~start_state:(fun _ -> ref 0) ~copy_state:(fun s -> ref !s)
      (fun stream count ->
        incr count;
        if !count = advance_at then ignore (Stream.next stream);
        None)
  in
  let parser = parse ~advance_at:10 in
  let s = stream (text "xy") in
  Stream.set_pos s 1;
  let state = parser.start_state 2 in
  check (Stream_parser.read_token parser s state = Ok None)
    "the tenth call may advance without returning a style";
  check (!state = 10 && Stream.start s = 1 && Stream.pos s = 2)
    "the attempts share state and retain the token start";
  let s = stream (text "xy") in
  let parser = parse ~advance_at:11 in
  let state = parser.start_state 2 in
  check
    (Stream_parser.read_token parser s state = Error Stream_parser.Failed_to_advance
    && !state = 10)
    "the eleventh attempt is never made";
  let copied = parser.copy_state state in
  incr state;
  check (!copied = 10) "respect the state's copy callback";
  parser.blank_line state 2;
  check
    (!state = 11 && parser.indent state (text "xy") ~unit_width:2 = None
    && parser.name = "" && parser.merge_tokens && parser.language_data = None)
    "apply the upstream defaults to optional tokenizer callbacks and metadata"

let () =
  let cases =
    [
      ("tracks indent units (isolated)", tracks_indent_units);
      ("errors for bad indent units (isolated)", rejects_bad_indent_units);
      ("token progress", token_progress);
    ]
  in
  List.iter
    (fun (name, run) ->
      try run () with Failure message -> failwith (name ^ ": " ^ message))
    cases;
  Printf.printf "Language core: %d cases passed\n" (List.length cases)
