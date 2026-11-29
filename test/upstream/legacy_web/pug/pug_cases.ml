module Legacy = Codemirror_ml_legacy_modes
module Stream = Legacy.Mode.Stream

let mode = Legacy.Pug.pug

let check_lines name state lines =
  List.iteri
    (fun line_number (line, expected) ->
      let stream = Stream.create ~tab_size:4 ~indent_unit:2 line in
      if Stream.eol stream then mode.blank_line state 2;
      let rec check = function
        | [] ->
            if not (Stream.eol stream) then
              failwith
                (Printf.sprintf "%s:%d: tokenizer stopped early" name
                   line_number)
        | (from, to_, style) :: rest ->
            let start = Stream.pos stream in
            Stream.set_start stream start;
            let actual = mode.token stream state in
            let stop = Stream.pos stream in
            if (start, stop, actual) <> (from, to_, style) then
              failwith
                (Printf.sprintf "%s:%d: expected (%d,%d,%s), got (%d,%d,%s)"
                   name line_number from to_
                   (Option.value ~default:"-" style)
                   start stop
                   (Option.value ~default:"-" actual));
            check rest
      in
      check expected)
    lines

let () =
  let state = mode.start_state 2 in
  assert (
    mode.name = "" && mode.merge_tokens && Option.is_none mode.language_data);
  assert (mode.indent state (Legacy.Mode.text "div") ~unit_width:2 = None);
  List.iter
    (fun (name, lines) -> check_lines name (mode.start_state 2) lines)
    Pug_fixtures.documents;
  List.iter
    (fun (name, pre, a, b) ->
      let original = mode.start_state 2 in
      check_lines (name ^ " prefix") original pre;
      let copy = mode.copy_state original in
      check_lines (name ^ " original") original a;
      check_lines (name ^ " copy") copy b)
    Pug_fixtures.forks
