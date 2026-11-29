module Mode = Codemirror_ml_legacy_modes.Mode
module Stream = Mode.Stream
module Text = Mode.Text
module Reference = Gherkin_reference

let parser = Codemirror_ml_legacy_modes.Gherkin.gherkin

let text = function
  | Reference.Text value -> Mode.text value
  | Units units -> (
      match Text.of_code_units units with
      | Ok value -> value
      | Error _ -> failwith "invalid UTF-16 fixture")

let spans state line =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 line in
  if Stream.eol stream then parser.blank_line state 2;
  let rec loop result =
    if Stream.eol stream then List.rev result
    else
      let from = Stream.pos stream in
      Stream.set_start stream from;
      let style = parser.token stream state in
      let upto = Stream.pos stream in
      if upto <= from || upto > Text.length line then
        failwith (Printf.sprintf "invalid token advance %d-%d" from upto);
      loop ((from, upto, style) :: result)
  in
  loop []

let check_line label state line expected =
  let actual = spans state line in
  let expected =
    List.map
      (fun (from, upto, style) ->
        (from, upto, if style = "" then None else Some style))
      expected
  in
  if actual <> expected then
    let show spans =
      spans
      |> List.map (fun (from, upto, style) ->
          Printf.sprintf "%d-%d %s" from upto
            (Option.value ~default:"unstyled" style))
      |> String.concat ", "
    in
    failwith
      (Printf.sprintf "%s: expected [%s], got [%s]" label (show expected)
         (show actual))

let check_trace label state trace =
  List.iteri
    (fun index (line, expected) ->
      check_line
        (Printf.sprintf "%s, line %d" label (index + 1))
        state (text line) expected)
    trace

let () =
  let state = parser.start_state 2 in
  if
    parser.name <> "gherkin"
    || parser.language_data <> None
    || (not parser.merge_tokens)
    || parser.indent state (Mode.text "  Given a sample") ~unit_width:2 <> None
  then failwith "unexpected Gherkin mode defaults";
  List.iter
    (fun (rule, setup, keywords) ->
      List.iter
        (fun (keyword, width) ->
          let state = parser.start_state 2 in
          List.iter (fun line -> ignore (spans state (Mode.text line))) setup;
          let line = Mode.text (keyword ^ Reference.payload) in
          check_line
            (Printf.sprintf "%s %S" rule keyword)
            state line
            [ (0, width, "keyword"); (width, Text.length line, "") ])
        keywords)
    Reference.keywords;
  List.iter
    (fun (label, trace) -> check_trace label (parser.start_state 2) trace)
    Reference.traces;
  List.iter
    (fun (label, setup, left, right) ->
      let state = parser.start_state 2 in
      check_trace label state setup;
      let first_copy = parser.copy_state state in
      let second_copy = parser.copy_state first_copy in
      check_trace (label ^ ", original") state left;
      check_trace (label ^ ", first copy") first_copy right;
      check_trace (label ^ ", second copy") second_copy left)
    Reference.copies
