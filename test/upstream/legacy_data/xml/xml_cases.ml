open Codemirror_ml_legacy_modes
open Xml_fixtures
module Stream = Mode.Stream
module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let parser = function
  | Xml -> (Xml.xml, Xml.Xml)
  | Html -> (Xml.html, Xml.Html)
  | Custom ->
      let mode =
        Xml.mk_xml ~allow_missing_tag_name:true ~align_cdata:true
          ~match_closing:false ~multiline_tag_indent_past_tag:false
          ~multiline_tag_indent_factor:3. ()
      in
      (mode.parser, mode.configuration)
  | Override_html ->
      let mode =
        Xml.mk_xml ~html_mode:true
          ~auto_self_closers:[ text "void" ]
          ~implicitly_closed:[ text "open" ]
          ~context_grabbers:
            [
              (text "ος", [ text "i\u{0307}" ]); (text "open", [ text "void" ]);
            ]
          ~do_not_indent:[ text "QUIET" ]
          ~allow_unquoted:false ~allow_missing:false
          ~multiline_tag_indent_past_tag:false ~multiline_tag_indent_factor:0. ()
      in
      (mode.parser, mode.configuration)

let rec data : type a. a Key.t -> Mode.metadata -> a option =
 fun key -> function
  | [] -> None
  | Data.Value (candidate, value) :: rest -> (
      match Key.equal key candidate with
      | Some Key.Refl -> Some value
      | None -> data key rest)

let check_metadata (parser : Xml.state Mode.t) =
  let metadata = Option.get parser.language_data in
  let delimiters : Mode.comment_tokens =
    {
      line = None;
      block =
        Some { open_ = fst comment_delimiters; close = snd comment_delimiters };
    }
  in
  assert (data Mode.comment_tokens metadata = Some delimiters);
  assert (data Mode.electric_input metadata = None);
  let indent_on_input_matches =
    Option.get (data Mode.indent_on_input metadata)
  in
  List.iter
    (fun (source, expected) ->
      assert (indent_on_input_matches source = expected))
    indent_on_input;
  assert (parser.name = "xml" && parser.merge_tokens)

let check_fixture preset label lines =
  let parser, configuration = parser preset in
  let expected_configuration =
    match preset with
    | Xml | Custom -> Xml.Xml
    | Html | Override_html -> Xml.Html
  in
  assert (configuration = expected_configuration);
  check_metadata parser;
  let state = parser.start_state 7 in
  let equal_context actual expected = List.equal Text.equal actual expected in
  let detail line detail =
    Printf.sprintf "%s, line %d: %s" label (line + 1) detail
  in
  let run_line line state source skip expected =
    let stream = Stream.create ~tab_size:4 ~indent_unit:2 source in
    if Stream.eol stream then parser.blank_line state 2;
    List.iter
      (fun (stop, style, tag) ->
        let offset = Stream.pos stream in
        Stream.set_start stream offset;
        if skip = Some offset then Xml.skip_attribute state;
        let style' = parser.token stream state in
        if style <> style' || stop <> Stream.pos stream then
          failwith
            (detail line
               (Printf.sprintf "at %d expected %d/%s, got %d/%s" offset stop
                  (Option.value ~default:"<none>" style)
                  (Stream.pos stream)
                  (Option.value ~default:"<none>" style')));
        let expected_tag =
          Option.map
            (fun (name, close) -> ({ name; close } : Xml.current_tag))
            tag
        in
        let equal_tag (actual : Xml.current_tag) (expected : Xml.current_tag) =
          Text.equal actual.name expected.name && actual.close = expected.close
        in
        if not (Option.equal equal_tag (Xml.xml_current_tag state) expected_tag)
        then
          failwith
            (detail line
               (Printf.sprintf "current tag after token at %d" offset)))
      expected;
    if not (Stream.eol stream) then failwith (detail line "unconsumed input")
  in
  List.iteri
    (fun line (source, skip, indent, tokens, probes, context) ->
      let snapshot = parser.copy_state state in
      let previous_context = Xml.xml_current_context state in
      let check_indent state source expected =
        let actual = parser.indent state source ~unit_width:2 in
        if actual <> expected then
          let fmt = Option.fold ~none:"<none>" ~some:string_of_int in
          failwith
            (detail line
               (Printf.sprintf "indent expected %s, got %s" (fmt expected)
                  (fmt actual)))
      in
      check_indent state source indent;
      run_line line state source skip tokens;
      check_indent snapshot source indent;
      if not (equal_context (Xml.xml_current_context snapshot) previous_context)
      then failwith (detail line "tokenization mutated the snapshot context");
      run_line line snapshot source skip tokens;
      List.iter
        (fun state ->
          if not (equal_context (Xml.xml_current_context state) context) then
            failwith (detail line "unexpected context");
          List.iter
            (fun (after, indent) -> check_indent state after indent)
            probes)
        [ state; snapshot ])
    lines

let check_editor_indent_on_input () =
  let open Codemirror_ml_state in
  let open Codemirror_ml_language in
  let language = Stream_parser.define_legacy Xml.xml in
  let source = text "<root>\n  </root" in
  let pos = Mode.Text.length source in
  let editor =
    Editor_state.create ~doc:(Change_set.String source)
      ~selection:(Editor_selection.single pos)
      ~extensions:
        (Extension.group
           [ Language.extension language; Indent.indent_on_input () ])
      ()
  in
  let changes =
    Change_set.Edit
      { from = pos; to_ = None; insert = Some (Change_set.String (text ">")) }
  in
  let transaction =
    Editor_state.update editor
      [
        Transaction.spec ~changes ~selection:(Editor_selection.single (pos + 1))
          ~user_event:"input.type" ();
      ]
  in
  let actual = Editor_state.slice_doc (Transaction.state transaction) () in
  if not (Mode.Text.equal actual (text "<root>\n</root>")) then
    failwith "typing the closing angle bracket should unindent the closing tag"

let () =
  check_editor_indent_on_input ();
  List.iter
    (fun (preset, label, lines) -> check_fixture preset label lines)
    scenarios;
  let { Xml.parser; _ } =
    Xml.mk_xml ~multiline_tag_indent_past_tag:false
      ~multiline_tag_indent_factor:1.25 ()
  in
  let state = parser.start_state 2 in
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 (text "<tag") in
  while not (Stream.eol stream) do
    Stream.set_start stream (Stream.pos stream);
    ignore (parser.token stream state)
  done;
  assert (parser.indent_number state (text "attr='value'") ~unit_width:2 = Some 2.5)
