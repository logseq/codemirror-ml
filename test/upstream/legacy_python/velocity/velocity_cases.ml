module Legacy = Codemirror_ml_legacy_modes
module Mode = Legacy.Mode
module Stream = Mode.Stream
module Editor = Codemirror_ml_state.Editor_state
module Language = Codemirror_ml_language.Language
module Stream_parser = Codemirror_ml_language.Stream_parser

let parser = Legacy.Velocity.velocity

let scan label state lines =
  List.iteri
    (fun index (line, expected) ->
      let stream = Stream.create ~tab_size:4 ~indent_unit:2 line in
      if Stream.eol stream then parser.blank_line state 2;
      let fail format =
        Printf.ksprintf
          (fun msg -> failwith (Printf.sprintf "%s, line %d: %s" label (index + 1) msg))
          format
      in
      let show_style = Option.value ~default:"unstyled" in
      List.iter
        (fun (expected_end, expected_style) ->
          let start = Stream.pos stream in
          if Stream.eol stream then fail "expected a token at %d" start;
          Stream.set_start stream start;
          let style = parser.token stream state in
          let end_ = Stream.pos stream in
          if (end_, style) <> (expected_end, expected_style) then
            fail "token at %d: expected (%d, %s), got (%d, %s)" start expected_end
              (show_style expected_style) end_ (show_style style))
        expected;
      if Stream.pos stream <> Mode.Text.length line then
        fail "unconsumed input at %d" (Stream.pos stream))
    lines

let check_fixtures () =
  List.iter
    (fun (name, prefix, continuations) ->
      let state = parser.start_state 2 in
      scan name state prefix;
      List.iteri
        (fun index lines ->
          let label = Printf.sprintf "%s, continuation %d" name (index + 1) in
          scan label (parser.copy_state state) lines)
        continuations)
    Velocity_fixtures.cases

let check_language_data () =
  if parser.name <> "velocity" || not parser.merge_tokens then
    failwith "unexpected mode name or merge behavior";
  let lang = Stream_parser.define_legacy parser in
  let doc =
    Codemirror_ml_state.Change_set.String (Mode.text "#if($x)\n  #end")
  in
  let editor = Editor.create ~doc ~extensions:(Language.extension lang) () in
  let expected = Mode.{ line = Some "##"; block = Some { open_ = "#*"; close = "*#" } } in
  if Editor.language_data_at editor Mode.comment_tokens 0 <> [ expected ] then
    failwith "unexpected comment language data";
  if Editor.language_data_at editor Mode.electric_input 0 <> []
     || Editor.language_data_at editor Mode.indent_on_input 0 <> [] then
    failwith "unexpected electric or indent-on-input metadata";
  if Lezer_common.Tree.length (Language.syntax_tree editor) <> 14 then
    failwith "Velocity should publish a syntax tree for the editor document";
  if Codemirror_ml_language.Indent.get_indentation_at editor 8 <> None then
    failwith "Velocity should use the editor's default indentation"

let () =
  check_fixtures ();
  check_language_data ();
  print_endline "Velocity 6.5.5 fixtures passed"
