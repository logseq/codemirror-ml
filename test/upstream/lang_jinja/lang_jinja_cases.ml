(* Adapted from @codemirror/lang-jinja 6.0.1, e317d9b9da2ab0e04ad8f181348870ca44c18e1c.
   Copyright (C) 2025 by Marijn Haverbeke and others. See the package LICENSE. *)

open Lezer_common
module Jinja = Codemirror_ml_lang_jinja
module Completion = Jinja.Completion
module Autocomplete = Jinja.Autocomplete
module State = Codemirror_ml_state
module Language = Codemirror_ml_language.Language
module Fold = Codemirror_ml_language.Fold
module Indent = Codemirror_ml_language.Indent
module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Utf16 = State.Utf16

let check_equal name expected actual =
  if actual <> expected then
    failwith (Printf.sprintf "%s: expected %s, got %s" name expected actual)

let check_tree name tree ~expected_tree ~expected_positions =
  check_equal (name ^ " tree") expected_tree (Tree.to_string tree);
  let positions = Buffer.create (String.length expected_positions) in
  Tree.iterate tree ~enter:(fun node ->
      if Buffer.length positions > 0 then Buffer.add_char positions ' ';
      Printf.bprintf positions "%d:%d" (Tree_cursor.from node) (Tree_cursor.to_ node);
      true);
  check_equal (name ^ " UTF-16 spans") expected_positions (Buffer.contents positions)

let parser = Language.Lr_language.parser Jinja.tag_language
let input text = Input.of_text (Input.Text.of_utf8 text)

let check_examples () =
  let strict_parser = Lezer_lr.Parse.configure ~strict:true parser in
  List.iter
    (fun (name, (doc, strict, expected_tree, expected_positions)) ->
      let tree = Lezer_lr.Parse.parse (if strict then strict_parser else parser) (input doc) in
      check_tree name tree ~expected_tree ~expected_positions)
    Syntax_cases.examples_cases;
  Printf.printf "%d pinned Jinja syntax cases passed\n%!"
    (List.length Syntax_cases.examples_cases)

let base = Codemirror_ml_lang_json.json ()

let editor ?selection ?config doc =
  State.Editor_state.create ?selection ~doc:(State.Change_set.String (Utf16.of_utf8 doc))
    ~extensions:
      (State.Extension.group
         [
           State.Facet.of_ Language.parse_clock (fun () -> 0.);
           Language.Support.extension (Jinja.jinja_with_base ?config ~base ());
         ])
    ()

let completion ~config marked =
  let pos = String.index marked '@' in
  let doc =
    String.sub marked 0 pos
    ^ String.sub marked (pos + 1) (String.length marked - pos - 1)
  in
  let state = editor ~selection:(State.Editor_selection.single pos) ?config doc in
  match Autocomplete.sources_at state ~pos with
  | source :: _ ->
      let context =
        {
          Completion.state;
          pos;
          activation = Completion.Explicit;
          view = None;
          aborted = (fun () -> false);
          on_abort = (fun ~on_doc_change:_ _ -> ());
        }
      in
      let host =
        { Autocomplete.apply_snippet = (fun _ _ _ ~from:_ ~to_:_ -> failwith "Unexpected snippet") }
      in
      (match source.run host context with
      | Completion.Immediate answer -> answer
      | Completion.Async _ -> failwith "Expected synchronous Jinja completion")
  | [] -> failwith "Expected Jinja completion source in editor language data"

let option label = Completion.make (Utf16.to_code_units (Utf16.of_utf8 label))

let completion_cases =
  [
    ("Jinja completion completes tags", ("{% inc@", None, Some (3, 32, "include if endfor")));
    ("Jinja completion completes tag after an open tag", ("{% @", None, Some (3, 32, "include if endfor")));
    ("Jinja completion completes filters", ("{{a | grou@ }}", None, Some (6, 51, "groupby")));
    ("Jinja completion completes filter after a bar", ("{{a | @ }}", None, Some (6, 51, "groupby")));
    ("Jinja completion completes filter in a filter statement", ("{% filter @ %}", None, Some (10, 51, "groupby")));
    ("Jinja completion completes expressions in a variable name", ("{{ tr@ }}", None, Some (3, 46, "true")));
    ("Jinja completion completes expressions in a tag", ("{% if @ %}", None, Some (6, 46, "none upper")));
    ("Jinja completion completes expressions in an interpolation", ("{{ @ }}", None, Some (3, 46, "none upper")));
    ("Jinja completion doesn't complete in comments", ("{# @ #}", None, None));
    ("Jinja completion doesn't complete in strings", ("{{ '-@-' }}", None, None));
    ( "Jinja completion completes custom globals",
      ( "{{ @ }}",
        Some
          { Jinja.config = (fun _ ->
                { Jinja.default_completion_config with variables = [ option "custom" ] }) },
        Some (3, 47, "custom") ) );
    ( "Jinja completion can complete property names",
      ( "{{ a.b.c@ }}",
        Some
          {
            Jinja.config = (fun _ ->
              { Jinja.default_completion_config with
                properties =
                  Some
                    (fun path _ _ ->
                      [ option (String.concat "_" (List.map Utf16.to_utf8 path)) ]) });
          },
        Some (7, 1, "a_b") ) );
  ]

let check_completion () =
  List.iter
    (fun (name, (doc, config, expected)) ->
      match (completion ~config doc, expected) with
      | None, None -> ()
      | Some result, Some (from, count, words) ->
          let labels =
            List.map
              (fun completion ->
                Utf16.to_utf8 (Utf16.of_code_units completion.Completion.label))
              result.Completion.options
          in
          if result.from <> from then
            failwith (Printf.sprintf "%s: expected completion from %d, got %d" name from result.from);
          List.iter
            (fun word ->
              if not (List.mem word labels) then
                failwith (Printf.sprintf "%s: missing completion %s" name word))
            (String.split_on_char ' ' words);
          if List.length labels <> count then
            failwith (Printf.sprintf "%s: expected %d options, got %d" name count (List.length labels))
      | _ -> failwith (name ^ ": unexpected completion result"))
    completion_cases;
  Printf.printf "%d pinned Jinja completion cases passed\n%!" (List.length completion_cases)

let edited_recovery () =
  let state = editor "😀{% raw %}{{not}}{% endraw %}{{ user.name | upper }}" in
  let original = Language.syntax_tree state in
  check_tree "Unicode raw statement" original
    ~expected_tree:{|Template(Text,RawStatement(Tag("{%",raw,"%}"),RawText,EndTag("{%",endraw,"%}")),Interpolation("{{",FilterExpression(MemberExpression(VariableName,".",PropertyName),FilterOp,FilterName),"}}"))|}
    ~expected_positions:"0:53 0:2 2:30 2:11 2:4 5:8 9:11 11:18 18:30 18:20 21:27 28:30 30:53 30:32 33:50 33:42 33:37 37:38 38:42 43:44 45:50 51:53";
  let changed =
    State.Editor_state.update state
      [ State.Transaction.spec
          ~changes:(State.Change_set.Edit { from = 38; to_ = Some 42; insert = None })
          () ]
    |> State.Transaction.state
  in
  check_tree "Incremental member recovery" (Language.syntax_tree changed)
    ~expected_tree:{|Template(Text,RawStatement(Tag("{%",raw,"%}"),RawText,EndTag("{%",endraw,"%}")),Interpolation("{{",FilterExpression(MemberExpression(VariableName,".",⚠),FilterOp,FilterName),"}}"))|}
    ~expected_positions:"0:49 0:2 2:30 2:11 2:4 5:8 9:11 11:18 18:30 18:20 21:27 28:30 30:49 30:32 33:46 33:39 33:37 37:38 39:39 39:40 41:46 47:49"

let mixed_regions () =
  let state = editor "[0, {{ value }}, 42]" in
  let tree = Language.syntax_tree state in
  let node_name_at pos = Syntax_node.name (Tree.resolve_inner tree pos) in
  check_equal "Custom base number node" "Number" (node_name_at 18);
  check_equal "Jinja variable node" "VariableName" (node_name_at 9);
  let brackets = Language.Data.close_brackets in
  (match State.Editor_state.language_data_at state brackets 18 with
  | { Language.Data.brackets = [ "{" ]; _ } :: _ -> ()
  | _ -> failwith "Expected custom base brace metadata");
  let name = Tree.resolve_inner tree 9 in
  match Highlight.get_style_tags name with
  | Some { tags = [ tag ]; _ } when Highlight.Tag.equal tag Highlight.Tags.variable_name -> ()
  | _ -> failwith "Expected Jinja variable highlight tag"

let statement_metadata () =
  let state =
    editor "{% if active %}\n  {{ value }}\n{% else %}\n  {{ fallback }}\n{% endif %}"
  in
  if Fold.foldable state ~line_start:0 ~line_end:15 <> Some { Range.from = 15; to_ = 58 }
  then failwith "Expected fold between the opening and ending tags";
  List.iter
    (fun (pos, expected) ->
      if Indent.get_indentation_at state pos <> expected then
        failwith (Printf.sprintf "Unexpected Jinja indentation at %d" pos))
    [ (0, Some 0); (16, Some 2); (30, Some 0); (41, Some 2); (58, Some 0) ];
  match State.Editor_state.language_data_at state Indent.indent_on_input_rule 5 with
  | rule :: _ ->
      List.iter
        (fun (text, expected) ->
          if rule (Utf16.of_utf8 text) <> expected then
            failwith ("Unexpected Jinja indent-on-input match for " ^ text))
        [ ("{%- end", true); ("  {% else", true); ("{% elif", true);
          ("{% endif", false); ("{% else ", false) ]
  | [] -> failwith "Expected Jinja indent-on-input language data"

let percent_brace () =
  let state = editor ~selection:(State.Editor_selection.single 1) "{}" in
  match Jinja.close_percent_brace state ~from:1 ~to_:1 (Utf16.of_utf8 "%") with
  | None -> failwith "Expected percent-brace transaction"
  | Some tr ->
      let state = State.Transaction.state tr in
      check_equal "Paired percent signs" "{%%}" (State.Editor_state.slice_doc state () |> Utf16.to_utf8);
      if State.Selection_range.head (State.Editor_selection.main (State.Editor_state.selection state)) <> 2
         || not (State.Transaction.scroll_into_view tr)
         || not (State.Transaction.is_user_event tr "input.type")
      then failwith "Expected cursor between percent signs and typed input transaction"

let supplemental_cases =
  [
    ("UTF-16 raw text and incremental member recovery", edited_recovery);
    ("Custom base overlays, language data and Jinja highlighting", mixed_regions);
    ("Statement folding, indentation and input triggers", statement_metadata);
    ("Percent-brace input transaction", percent_brace);
  ]

let () =
  check_examples ();
  check_completion ();
  List.iter (fun (_, check) -> check ()) supplemental_cases;
  Printf.printf "%d supplemental Jinja cases passed\n%!" (List.length supplemental_cases)
