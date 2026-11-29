(* Supplemental reference checks against @codemirror/lang-sass 6.0.2.
   This package has zero upstream test registrations. *)

open Codemirror_ml_lang_sass
open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common
module Completion = Codemirror_ml_autocomplete.Completion
module Completion_editor = Codemirror_ml_autocomplete.Editor

let check condition message = if not condition then failwith message

let check_string label expected actual =
  check (expected = actual)
    (Printf.sprintf "%s: expected %s, got %s" label expected actual)

let utf16 = Utf16.of_utf8

let create ?(indented = false) ?selection ?(extensions = []) source =
  Editor_state.create ?selection
    ~doc:(Change_set.String (utf16 source))
    ~extensions:
      (Extension.group
         (Language.Support.extension (sass ~indented ())
         :: Facet.of_ Language.parse_clock (fun () -> 0.)
         :: extensions))
    ()

let tree_spans tree =
  let buffer = Buffer.create 128 in
  Tree.iterate tree ~enter:(fun node ->
      if Buffer.length buffer > 0 then Buffer.add_char buffer ' ';
      Printf.bprintf buffer "%d:%d" (Tree_cursor.from node)
        (Tree_cursor.to_ node);
      true);
  Buffer.contents buffer

let parser_and_api_metadata () =
  let data = Language.Data.comment_tokens in
  let comments =
    [
      {
        Language.Data.line = Some (utf16 "//");
        block = Some { opening = utf16 "/*"; closing = utf16 "*/" };
      };
    ]
  in
  List.iter
    (fun (indented, source, tree, spans) ->
      let support = sass ~indented () in
      let language = Language.Support.language support in
      let state = create ~indented source in
      let actual_tree = Language.syntax_tree state in
      check (Language.name language = "sass") "Language name";
      check (Language.is_active_at language state 5) "Inactive at style rule";
      check_string "Sass editor tree" tree (Tree.to_string actual_tree);
      check_string "Sass editor tree spans" spans (tree_spans actual_tree);
      check
        (Editor_state.language_data_at state data 5 = comments)
        "Language comment tokens";
      check
        (Editor_state.language_data_at state Language.Data.word_chars 5
        = [ utf16 "$-" ])
        "Language word characters";
      match
        Editor_state.language_data_at state Indent.indent_on_input_rule 5
      with
      | [ matches ] ->
          List.iter
            (fun (line, expected) ->
              check
                (matches (utf16 line) = expected)
                ("Incorrect closing brace trigger for " ^ line))
            [
              ("\u{FEFF}\u{3000}\t}", true);
              ("}\n", false);
              ("x}", false);
              ("", false);
            ]
      | _ -> failwith "Missing or duplicated indent-on-input rule")
    [
      ( false,
        ".a {\ncolor: red\n  blue;\n /* 😀 first\n  * more */\n}\n",
        {|StyleSheet(RuleSet(ClassSelector(".",ClassName),Block("{",Declaration(PropertyName,":",ValueName,ValueName),";",Comment,"}")))|},
        "0:51 0:50 0:2 0:1 1:2 3:50 3:4 5:22 5:10 10:11 12:15 18:22 22:23 \
         25:48 49:50" );
      ( true,
        ".a\n  color: red\n  .b\n    padding: 1px\n",
        {|StyleSheet(RuleSet(ClassSelector(".",ClassName),Block(Declaration(PropertyName,":",ValueName),RuleSet(ClassSelector(".",ClassName),Block(Declaration(PropertyName,":",NumberLiteral(Unit)))))))|},
        "0:38 0:38 0:2 0:1 1:2 2:38 5:15 5:10 10:11 12:15 18:38 18:20 18:19 \
         19:20 20:38 25:37 25:32 32:33 34:37 35:37" );
    ]

let indentation () =
  List.iter
    (fun (indented, source, columns) ->
      let state = create ~indented source in
      let doc = Editor_state.doc state in
      List.iteri
        (fun index expected ->
          let bounds = Text.line_bounds doc (index + 1) in
          check
            (Indent.get_indentation_at state bounds.from = Some expected)
            (Printf.sprintf "Indentation on line %d in %S" (index + 1) source))
        columns)
    [
      ( false,
        ".a {\ncolor: red\n  blue;\n /* 😀 first\n  * more */\n}\n",
        [ 0; 2; 2; 2; 2; 0; 0 ] );
      (true, ".a\n  color: red\n  .b\n    padding: 1px\n", [ 0; 2; 2; 4; 0 ]);
    ]

let fold_ranges () =
  List.iter
    (fun (indented, source, expected) ->
      let state = create ~indented source in
      let doc = Editor_state.doc state in
      let actual =
        List.init (Text.lines doc) (fun i ->
            let line = i + 1 in
            let bounds = Text.line_bounds doc line in
            Fold.foldable state ~line_start:bounds.from ~line_end:bounds.to_
            |> Option.map (fun { Fold.from; to_ } -> (line, from, to_)))
        |> List.filter_map Fun.id
      in
      check (expected = actual) ("Fold ranges in " ^ source))
    [
      ( false,
        ".a {\ncolor: red\n  blue;\n /* 😀 first\n  * more */\n}\n",
        [ (1, 4, 49); (4, 27, 46) ] );
      ( true,
        ".a\n  color: red\n  .b\n    padding: 1px\n",
        [ (1, 2, 38); (3, 20, 38) ] );
      ( true,
        ".a\n  /* 😀 first\n    more\n  color: red\n",
        [ (1, 2, 39); (2, 7, 25) ] );
      (false, "/* 😀 first\n   more", [ (1, 2, 19) ]);
    ]

let closing_brace_edit () =
  let source = ".a {\n  color: red;\n    " in
  let at = String.length source in
  let state =
    create
      ~selection:(Editor_selection.single at)
      ~extensions:[ Indent.indent_on_input () ]
      source
  in
  let changes =
    Change_set.Edit
      { from = at; to_ = None; insert = Some (Change_set.String (utf16 "}")) }
  in
  let spec =
    Transaction.spec ~changes
      ~selection:(Editor_selection.single (at + 1))
      ~user_event:"input.type" ()
  in
  let state = Editor_state.update state [ spec ] |> Transaction.state in
  check_string "Document after automatic SCSS reindentation"
    ".a {\n  color: red;\n}"
    (Editor_state.slice_doc state () |> Utf16.to_utf8);
  let head = Editor_selection.main (Editor_state.selection state) in
  check (Selection_range.head head = 20) "Selection after reindentation"

let completion () =
  let sources_at = Completion_editor.sources_at in
  let check_variables state ~pos ~from =
    match sources_at state ~pos with
    | [ source ] -> (
        let host =
          {
            Completion_editor.apply_snippet = (fun _ () _ ~from:_ ~to_:_ -> ());
          }
        in
        let context =
          {
            Completion.state;
            pos;
            activation = Explicit;
            view = None;
            aborted = (fun () -> false);
            on_abort = (fun ~on_doc_change:_ _ -> ());
          }
        in
        match source.run host context with
        | Immediate (Some result) ->
            let labels =
              List.map
                (fun option ->
                  Utf16.to_utf8 (Utf16.of_code_units option.Completion.label))
                result.options
            in
            check (result.from = from) "Incorrect completion start";
            check
              (labels = [ "--tone"; "$accent" ])
              "Incorrect variable completions"
        | _ -> failwith "Expected synchronous variable completions")
    | _ -> failwith "Expected one Sass completion source"
  in
  let scss = ".a { --tone: blue; $accent: red; color: $a; color: var(--t); }" in
  let indented =
    ".a\n  --tone: blue\n  $accent: red\n  color: $a\n  color: var(--t)"
  in
  List.iter
    (fun (is_indented, source, sass_end, css_end) ->
      let state = create ~indented:is_indented ("/* 😀 */\n" ^ source) in
      check_variables state ~pos:(sass_end + 9) ~from:(sass_end + 7);
      check_variables state ~pos:(css_end + 9) ~from:(css_end + 6))
    [ (false, scss, 42, 58); (true, indented, 44, 61) ];
  let bare_language = Language.Lr_language.language sass_language in
  let bare_state =
    Editor_state.create
      ~doc:(Change_set.String (utf16 scss))
      ~extensions:(Language.extension bare_language)
      ()
  in
  check
    (sources_at bare_state ~pos:42 = [])
    "Bare Sass language registers completion";
  let nested = Language.Support.language (sass ()) in
  let outer =
    Lezer_lr.Parse.configure Lezer_sass.parser
      ~wrap:
        (Mix.parse_mixed (fun node _ ->
             if Syntax_node.name node = "RuleSet" then
               Some
                 {
                   Mix.parser = Language.parser nested;
                   overlay = None;
                   bracketed = false;
                 }
             else None))
    |> Language.Lr_language.define ~name:"outer"
    |> Language.Lr_language.language
  in
  let mixed =
    Editor_state.create
      ~doc:(Change_set.String (utf16 ("/* 😀 */\n" ^ scss)))
      ~extensions:
        (Extension.group
           [
             Language.extension outer;
             Language.Support.support (sass ());
             Facet.of_ Language.parse_clock (fun () -> 0.);
           ])
      ()
  in
  check
    (sources_at mixed ~pos:4 = [])
    "Sass completion escaped its embedded region";
  check_variables mixed ~pos:51 ~from:49

let supplemental_cases =
  [
    ( "Sass language identity, dialect trees, spans and language data",
      parser_and_api_metadata );
    ("SCSS continuation and indented Sass indentation", indentation);
    ("Sass block and comment folds including unterminated comments", fold_ranges);
    ( "Typing an SCSS closing brace reindents through Editor_state",
      closing_brace_edit );
    ("Variable completion in SCSS, indented Sass and embedded Sass", completion);
  ]

let () =
  List.iter
    (fun (title, test) ->
      try test () with exn -> failwith (title ^ ": " ^ Printexc.to_string exn))
    supplemental_cases;
  Printf.printf "%d supplemental CodeMirror Sass cases passed\n%!"
    (List.length supplemental_cases)
