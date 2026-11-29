(* Supplemental reference cases checked against @lezer/java 1.2.1
   (76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0) and @codemirror/lang-java
   6.0.2 (a75c10204fccf9b42d1172208a5eb7799a54c11e). The latter package
   has no upstream test registrations. *)

open Codemirror_ml_language
open Codemirror_ml_state
open Codemirror_ml_lang_java
open Lezer_common
module Lr = Lezer_lr.Parse
module H = Codemirror_ml_lezer_highlight.Highlight

let check condition message = if not condition then failwith message

let check_string expected actual =
  check (expected = actual) ("Expected " ^ expected ^ ", got " ^ actual)

let create ?selection ?(extensions = []) doc =
  Editor_state.create ?selection
    ~doc:(Change_set.String (Utf16.of_utf8 doc))
    ~extensions:
      (Extension.group
         (Language.Support.extension (java ())
         :: Facet.of_ Language.parse_clock (fun () -> 0.)
         :: extensions))
    ()

let parse parser source =
  Lr.parse parser (Input.of_text (Input.Text.of_utf8 source))

let parsing () =
  check_string
    {|Program(RecordDeclaration(record,Definition,RecordHeader("(",RecordComponent(PrimitiveType,Definition),",",RecordComponent(PrimitiveType,Definition),")"),RecordBody("{","}")))|}
    (parse Lezer_java.parser "record Pair(int x, int y) {}" |> Tree.to_string);
  check_string
    {|ClassContent(FieldDeclaration(Modifiers(private),PrimitiveType,VariableDeclarator(Definition,AssignOp,IntegerLiteral),";"))|}
    (parse
       (Lr.configure ~top:"ClassContent" Lezer_java.parser)
       "private int number = 3;"
    |> Tree.to_string);
  check_string
    {|Program(ClassDeclaration(class,Definition,ClassBody("{",FieldDeclaration(PrimitiveType,VariableDeclarator(Definition,AssignOp,⚠),";"),"}")))|}
    (parse Lezer_java.parser "class Broken { int x = ; }" |> Tree.to_string)

let highlighting () =
  let source =
    "package demo; class Hello { int count = 1; void run() { // 🚀\n\
    \  this.save(count + 2); }\n\
     }"
  in
  let theme =
    let open H.Tags in
    H.Highlighter.of_tags
      [
        ([ module_keyword ], "module");
        ([ definition_keyword ], "definition-keyword");
        ([ variable_name ], "variable");
        ([ definition variable_name ], "definition");
        ([ function_ variable_name ], "function");
        ([ standard type_name ], "primitive");
        ([ integer ], "integer");
        ([ keyword ], "keyword");
        ([ line_comment ], "comment");
        ([ self ], "self");
        ([ arithmetic_operator ], "arithmetic");
        ([ brace ], "brace");
        ([ paren ], "paren");
        ([ deref_operator ], "deref");
        ([ separator ], "separator");
        ([ definition_operator ], "assignment");
      ]
  in
  let expected =
    [
      (0, 7, "module");
      (8, 12, "variable");
      (12, 13, "separator");
      (14, 19, "definition-keyword");
      (20, 25, "definition");
      (26, 27, "brace");
      (28, 31, "primitive");
      (32, 37, "definition");
      (38, 39, "assignment");
      (40, 41, "integer");
      (41, 42, "separator");
      (43, 47, "keyword");
      (48, 51, "definition");
      (51, 52, "paren");
      (52, 53, "paren");
      (54, 55, "brace");
      (56, 61, "comment");
      (64, 68, "self");
      (68, 69, "deref");
      (69, 73, "function");
      (73, 74, "paren");
      (74, 79, "variable");
      (80, 81, "arithmetic");
      (82, 83, "integer");
      (83, 84, "paren");
      (84, 85, "separator");
      (86, 87, "brace");
      (88, 89, "brace");
    ]
  in
  let verify tree =
    let spans = ref [] in
    H.highlight_tree
      ~put_style:(fun from to_ classes ->
        spans := (from, to_, classes) :: !spans)
      tree [ theme ];
    let render items =
      List.map
        (fun (from, to_, classes) -> Printf.sprintf "%d-%d %s" from to_ classes)
        items
      |> String.concat ", "
    in
    check_string (render expected) (render (List.rev !spans))
  in
  verify (parse Lezer_java.parser source);
  verify (Language.syntax_tree (create source))

let language_data () =
  let state = create "class C {}" in
  let active = Language.Lr_language.language java_language in
  check (Language.name active = "java") "Unexpected Java language name";
  check (Language.is_active_at active state 7) "Java language is inactive";
  check (not (Language.allows_nesting active)) "Java allows nested parsing";
  check
    (Editor_state.language_data_at state Language.Data.comment_tokens 7
    = [
        {
          line = Some (Utf16.of_utf8 "//");
          block = Some { opening = Utf16.of_utf8 "/*"; closing = Utf16.of_utf8 "*/" };
        };
      ])
    "Unexpected Java comment tokens";
  match Editor_state.language_data_at state Indent.indent_on_input_rule 7 with
  | [ matches ] ->
      List.iter
        (fun (line, expected) ->
          check
            (matches (Utf16.of_utf8 line) = expected)
            ("Unexpected indent trigger for " ^ line))
        [
          ("\u{FEFF}\u{3000}case ", true);
          ("\u{2028}default:", true);
          ("\t{", true);
          ("}", true);
          ("case\t", false);
          ("default: ", false);
          ("}\n", false);
          ("\u{0085}}", false);
        ]
  | _ -> failwith "Missing or repeated Java indent trigger"

let indentation () =
  List.iter
    (fun (source, expected) ->
      let state = create source in
      List.iteri
        (fun index expected ->
          let line = index + 1 in
          let bounds = Text.line_bounds (Editor_state.doc state) line in
          let from = bounds.Text.from in
          let actual = Indent.get_indentation_at state from in
          let show = function
            | Some columns -> string_of_int columns
            | None -> "none"
          in
          check (expected = actual)
            (Printf.sprintf "Expected %s columns on line %d, got %s in %s"
               (show expected) line (show actual) source))
        expected)
    [
      ( "class C {\n\
        \  void f() {\n\
        \    switch (x) {\n\
         \u{3000}case 1:\n\
         run();\n\
        \ default:\n\
         run();\n\
        \ \u{3000} }\n\
        \  }\n\
         }",
        List.map Option.some [ 0; 2; 4; 6; 8; 6; 8; 4; 2; 0 ] );
      ( "class C {\n\
        \  void f() {\n\
        \    if (x)\n\
        \       run();\n\
         \u{00a0}else\n\
         run();\n\
        \    while (x)\n\
         {\n\
         run();\n\
         }\n\
        \  }\n\
         }",
        List.map Option.some [ 0; 2; 4; 6; 4; 6; 4; 4; 2; 0; 2; 0 ] );
      ( "class C {\n\
        \  void f() {\n\
        \    try\n\
         {\n\
         run();\n\
         }\n\
         \u{00a0}catch (Exception e)\n\
         {\n\
         run();\n\
         }\n\
         \u{00a0}finally\n\
         {run();\n\
         }\n\
        \  }\n\
         }",
        List.map Option.some [ 0; 2; 4; 6; 2; 0; 4; 6; 2; 0; 4; 4; 0; 2; 0 ] );
      ( "class C {\n\
        \  void f() {\n\
        \    label:\n\
         run();\n\
        \    /* first\n\
         inside\n\
         */\n\
        \    return\n\
         value;\n\
        \  }\n\
         }",
        [
          Some 0;
          Some 2;
          Some 4;
          Some 4;
          Some 4;
          None;
          None;
          Some 4;
          Some 6;
          Some 2;
          Some 0;
        ] );
    ];
  let source = "class C {\n\u{00a0}    " in
  let from = Utf16.length (Utf16.of_utf8 source) in
  let state =
    create
      ~selection:(Editor_selection.single from)
      ~extensions:[ Indent.indent_on_input () ]
      source
  in
  let changes =
    Change_set.Edit
      {
        from;
        to_ = None;
        insert = Some (Change_set.String (Utf16.of_utf8 "}"));
      }
  in
  let transaction =
    Transaction.spec ~changes
      ~selection:(Editor_selection.single (from + 1))
      ~user_event:"input.type" ()
    |> fun spec -> Editor_state.update state [ spec ]
  in
  let state = Transaction.state transaction in
  check_string "class C {\n}" (Editor_state.slice_doc state () |> Utf16.to_utf8);
  check
    (Selection_range.head (Editor_selection.main (Editor_state.selection state))
    = 11)
    "The selection did not map through Java automatic reindentation"

let folding () =
  List.iter
    (fun (source, expected) ->
      let state = create source in
      let doc = Editor_state.doc state in
      let folds =
        List.init (Text.lines doc) (fun index ->
            let line = index + 1 in
            let bounds = Text.line_bounds doc line in
            Fold.foldable state ~line_start:bounds.Text.from
              ~line_end:bounds.Text.to_
            |> Option.map (fun { Fold.from; to_ } -> (line, from, to_)))
        |> List.filter_map Fun.id
      in
      check (folds = expected) ("Unexpected Java folds in " ^ source))
    [
      ( "class C {\n\
        \  /* 🚀 first\n\
        \   * more */\n\
        \  void f() {\n\
        \    switch (x) {\n\
        \    case 1:\n\
        \      run();\n\
        \    }\n\
        \  }\n\
         }",
        [ (1, 9, 102); (2, 14, 34); (4, 49, 100); (5, 66, 96) ] );
      ("open module demo {\nrequires other;\n}", [ (1, 18, 35) ]);
      ( "enum Color {\n  RED,\n  BLUE\n}\ninterface Reader {\nvoid read();\n}",
        [ (1, 12, 27); (5, 47, 61) ] );
      ( "class C {\n  C() {\n    int[] numbers = {\n      1, 2\n    };\n  }\n}",
        [ (1, 9, 62); (2, 17, 60); (3, 39, 55) ] );
      ( "@SuppressWarnings({\n  \"one\", \"two\"\n})\nclass C {}",
        [ (1, 19, 35) ] );
      ("class C {\n  void f() {\n    run();\n", [ (1, 9, 34); (2, 22, 34) ]);
    ]

let cases =
  [
    ("Java parser reference: default top, class members, and recovery", parsing);
    ("Java parser reference: UTF-16 highlights for names", highlighting);
    ( "Java API smoke: language identity, comments, and indent triggers",
      language_data );
    ("Java API smoke: syntax and on-input indentation", indentation);
    ("Java API smoke: syntax folds and UTF-16 comment boundaries", folding);
  ]

let () =
  List.iter
    (fun (title, test) ->
      try test () with exn -> failwith (title ^ ": " ^ Printexc.to_string exn))
    cases;
  Printf.printf "Java reference and API cases passed (%d)\n" (List.length cases)
