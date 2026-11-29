(* Supplemental reference checks for @codemirror/lang-yaml 6.1.3
   (1a5b4f7d1e5692181aa55c2dbad94da07b8ed944). This upstream package registers
   no tests. *)

open Codemirror_ml_lang_yaml
open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common
module H = Codemirror_ml_lezer_highlight.Highlight
module Data = Language.Data

let equal label show expected actual =
  if expected <> actual then
    failwith
      (Printf.sprintf "%s: expected %s, got %s" label (show expected)
         (show actual))

let check label condition = if not condition then failwith label

let create ?selection ?(extensions = []) support doc =
  Editor_state.create ?selection
    ~doc:(Change_set.String (Utf16.of_utf8 doc))
    ~extensions:
      (Extension.group
         (Language.Support.extension support
         :: Facet.of_ Language.parse_clock (fun () -> 0.)
         :: extensions))
    ()

let metadata_and_indentation () =
  let support = yaml () in
  let language = Language.Lr_language.language yaml_language in
  let state = create support "root: value" in
  check "YAML identity"
    (Language.Support.language support == language
    && Language.name language = "yaml"
    && Language.is_active_at language state 4);
  check "YAML comments"
    (Editor_state.language_data_at state Data.comment_tokens 4
    = [ { line = Some (Utf16.of_utf8 "#"); block = None } ]);
  check "YAML has no language-specific bracket overrides"
    (Editor_state.language_data_at state Data.close_brackets 4 = []);
  (match Editor_state.language_data_at state Indent.indent_on_input_rule 4 with
  | [ trigger ] ->
      List.iter
        (fun (source, expected) ->
          check
            ("Indent trigger for " ^ String.escaped source)
            (trigger (Utf16.of_utf8 source) = expected))
        [
          ("]", true);
          ("\t\u{3000}\u{FEFF}}", true);
          ("}\n", false);
          ("] ", false);
          ("]}", false);
          ("\u{0085}}", false);
        ]
  | _ -> failwith "Missing YAML indent trigger");
  let show = Option.fold ~none:"inherit" ~some:string_of_int in
  List.iter
    (fun (source, indents) ->
      let state = create support source in
      List.iteri
        (fun index expected ->
          let line = Text.line_bounds (Editor_state.doc state) (index + 1) in
          equal
            (Printf.sprintf "%S line %d indentation" source (index + 1))
            show expected
            (Indent.get_indentation_at state line.from))
        indents)
    [
      ( "a:\n\
        \  b: [\n\
        \    🚀,\n\
        \    two\n\
        \  ]\n\
        \  c: {\n\
        \    d: e\n\
        \  }\n\
        \  e: |\n\
        \    x🚀\n\
        \    y\n\
        \  z: end\n",
        [
          None;
          Some 2;
          Some 4;
          Some 4;
          Some 2;
          Some 2;
          Some 4;
          Some 2;
          Some 2;
          Some 4;
          Some 4;
          Some 2;
          None;
        ] );
      ( "docs:\n - |2\n   x\n   y\n - 'line\n   two'\n - plain\n   continued\n",
        [ None; Some 0; Some 3; Some 3; Some 1; None; Some 1; None; None ] );
      ("a:\n  b: |\n\n", [ None; Some 2; Some 4; None ]);
      ("key:\n  on own\n  more\n", [ None; Some 0; Some 2; None ]);
    ];
  let doc = "a: [\n  1\n    " in
  let from = String.length doc in
  let state =
    create support doc
      ~selection:(Editor_selection.single from)
      ~extensions:[ Indent.indent_on_input () ]
  in
  let state =
    Editor_state.update state
      [
        Transaction.spec
          ~changes:
            (Change_set.Edit
               {
                 from;
                 to_ = None;
                 insert = Some (Change_set.String (Utf16.of_utf8 "]"));
               })
          ~selection:(Editor_selection.single (from + 1))
          ~user_event:"input.type" ();
      ]
    |> Transaction.state
  in
  equal "Automatically reindented YAML" Fun.id "a: [\n  1\n]"
    (Editor_state.slice_doc state () |> Utf16.to_utf8);
  equal "Remapped selection" string_of_int 10
    (Selection_range.head
       (Editor_selection.main (Editor_state.selection state)))

let show_ranges ranges =
  List.map (fun (from, to_) -> Printf.sprintf "%d:%d" from to_) ranges
  |> String.concat " "

let folding () =
  List.iter
    (fun (source, expected) ->
      let state = create (yaml ()) source in
      let doc = Editor_state.doc state in
      let folds =
        List.init (Text.lines doc) (fun index ->
            Text.line_bounds doc (index + 1))
        |> List.filter_map (fun ({ Text.from; to_; _ } : Text.line_bounds) ->
            Fold.foldable state ~line_start:from ~line_end:to_
            |> Option.map (fun { Fold.from; to_ } -> (from, to_)))
      in
      equal "Fold ranges" show_ranges expected folds)
    [
      ( "a:\n\
        \  b: [\n\
        \    🚀,\n\
        \    two\n\
        \  ]\n\
        \  c: {\n\
        \    d: e\n\
        \  }\n\
        \  e: |\n\
        \    x🚀\n\
        \    y\n\
        \  z: end\n",
        [ (2, 79); (9, 29); (36, 49); (56, 70) ] );
      ( "docs:\n - |2\n   x\n   y\n - 'line\n   two'\n - plain\n   continued\n",
        [ (5, 60); (11, 21); (30, 38); (47, 60) ] );
    ]

let styled_spans theme tree =
  let spans = ref [] in
  H.highlight_tree tree [ theme ] ~put_style:(fun from to_ classes ->
      spans := (from, to_, classes) :: !spans);
  List.rev !spans

let show_highlights spans =
  List.map
    (fun (from, to_, classes) -> Printf.sprintf "%d:%d=%s" from to_ classes)
    spans
  |> String.concat " "

let highlighting () =
  let theme =
    let open H.Tags in
    H.Highlighter.of_tags
      [
        ([ keyword ], "keyword");
        ([ attribute_value ], "attr");
        ([ meta ], "meta");
        ([ string ], "string");
        ([ special string ], "block");
        ([ content ], "content");
        ([ definition property_name ], "key");
        ([ label_name ], "anchor");
        ([ type_name ], "tag");
        ([ line_comment ], "comment");
        ([ separator ], "sep");
        ([ square_bracket ], "square");
        ([ brace ], "brace");
        ([ punctuation ], "punct");
      ]
  in
  let state =
    create (yaml ())
      "%YAML 1.2\n\
       ---\n\
       '🚀': &name !paint { color: [red, *name] } # note\n\
       block: |-\n\
      \  two\n\
       ...\n"
  in
  equal
    ("YAML highlight ranges in " ^ Tree.to_string (Language.syntax_tree state))
    show_highlights
    [
      (0, 5, "keyword");
      (6, 9, "attr");
      (10, 13, "meta");
      (14, 18, "key");
      (18, 19, "sep");
      (20, 25, "anchor");
      (26, 32, "tag");
      (33, 34, "brace");
      (35, 40, "key");
      (40, 41, "sep");
      (42, 43, "square");
      (43, 46, "content");
      (46, 47, "sep");
      (48, 53, "anchor");
      (53, 54, "square");
      (55, 56, "brace");
      (57, 63, "comment");
      (64, 69, "key");
      (69, 70, "sep");
      (71, 73, "block");
      (74, 79, "content");
      (80, 83, "meta");
    ]
    (styled_spans theme (Language.syntax_tree state))

let frontmatter () =
  let body =
    Language.Lr_language.language Codemirror_ml_lang_json.json_language
  in
  let yaml = Language.Lr_language.language yaml_language in
  let doc = "---\nlabel: 🚀\n---\n{\"body\":[1,2]}\n" in
  let support = yaml_frontmatter ~content:(Language body) in
  let state = create support doc in
  let tree = Language.syntax_tree state in
  check "Frontmatter language identity"
    (Language.name (Language.Support.language support) = "yaml-frontmatter");
  equal "Mixed tree" Fun.id
    {|Document(Frontmatter(DashLine,Stream(Document(BlockMapping(Pair(Key(Literal),":",Literal)))),DashLine),JsonText(Object("{",Property(PropertyName,":",Array("[",Number,",",Number,"]")),"}")))|}
    (Tree.to_string tree);
  let regions language state =
    List.map
      (fun { Range.from; to_ } -> (from, to_))
      (Language.find_regions language state)
  in
  equal "YAML embedded regions" show_ranges [ (4, 14) ] (regions yaml state);
  equal "JSON embedded regions" show_ranges [ (18, 33) ] (regions body state);
  check "YAML comments stop at the end of the frontmatter"
    (Editor_state.language_data_at state Data.comment_tokens 12
     = [ { line = Some (Utf16.of_utf8 "#"); block = None } ]
    && Editor_state.language_data_at state Data.comment_tokens 23 = []);
  let theme = H.Highlighter.of_tags [ ([ H.Tags.meta ], "meta") ] in
  equal "Frontmatter delimiter highlights" show_highlights
    [ (0, 4, "meta"); (14, 18, "meta") ]
    (styled_spans theme tree);
  let edited =
    Editor_state.update state
      [
        Transaction.spec
          ~changes:(Change_set.Edit { from = 14; to_ = Some 18; insert = None })
          ();
      ]
    |> Transaction.state
  in
  equal "Mixed tree after deleting the closing delimiter" Fun.id
    {|Document(Frontmatter(DashLine,Stream(Document(BlockMapping(Pair(Key(Literal),":",Literal),⚠,Pair(Key(FlowMapping("{",Pair(Key(QuotedLiteral),":",FlowSequence("[",Item(Literal),",",Item(Literal),"]")),"}")))))),⚠),JsonText(⚠))|}
    (Tree.to_string (Language.syntax_tree edited));
  equal "Unterminated YAML region" show_ranges [ (4, 29) ] (regions yaml edited);
  equal "Empty body region" show_ranges [ (29, 29) ] (regions body edited);
  let marker = Facet.define_list () in
  let wrapped =
    Language.Support.create ~support:(Facet.of_ marker "body support") body
    |> fun support -> yaml_frontmatter ~content:(Support support)
  in
  let body_only = create wrapped "{\"body\":[1,2]}\n" in
  check "Frontmatter forwards body support extensions"
    (Editor_state.facet body_only marker = [ "body support" ]);
  equal "Body with no frontmatter" Fun.id
    {|Document(JsonText(Object("{",Property(PropertyName,":",Array("[",Number,",",Number,"]")),"}")))|}
    (Tree.to_string (Language.syntax_tree body_only))

let supplemental_cases =
  [
    ( "YAML API: language data, syntax indentation, and typed-input \
       reindentation",
      metadata_and_indentation );
    ("YAML API: flow, pair, item, and block scalar fold ranges", folding);
    ("YAML reference: UTF-16 highlight selectors", highlighting);
    ( "YAML API: mixed frontmatter, mounted language data, and delimiter \
       recovery",
      frontmatter );
  ]

let () =
  List.iter
    (fun (title, test) ->
      try test ()
      with error -> failwith (title ^ ": " ^ Printexc.to_string error))
    supplemental_cases;
  Printf.printf
    "%d/%d supplemental @codemirror/lang-yaml reference and API cases passed \
     (0 upstream registrations)\n\
     %!"
    (List.length supplemental_cases)
    (List.length supplemental_cases)
