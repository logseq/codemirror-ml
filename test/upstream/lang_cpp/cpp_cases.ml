(* Supplemental reference cases checked against @codemirror/lang-cpp 6.0.3
   (6abf50cbc667c1fcebbf37d6d70c8e159eb41090). The package has no upstream
   test registrations. *)

open Codemirror_ml_language
open Codemirror_ml_state
open Codemirror_ml_lang_cpp
module H = Codemirror_ml_lezer_highlight.Highlight

let check condition message = if not condition then failwith message

let create ?selection ?(extensions = []) doc =
  Editor_state.create ?selection
    ~doc:(Change_set.String (Utf16.of_utf8 doc))
    ~extensions:
      (Extension.group
         (Language.Support.extension (cpp ())
         :: Facet.of_ Language.parse_clock (fun () -> 0.)
         :: extensions))
    ()

let language_data () =
  let state = create "int x;" in
  let active = Language.Lr_language.language cpp_language in
  check (Language.name active = "cpp") "Unexpected language name";
  check (Language.is_active_at active state 4) "C++ language is inactive";
  check (not (Language.allows_nesting active)) "Unexpected language nesting";
  check
    (Editor_state.language_data_at state Language.Data.comment_tokens 4
    = [
        {
          line = Some (Utf16.of_utf8 "//");
          block =
            Some { opening = Utf16.of_utf8 "/*"; closing = Utf16.of_utf8 "*/" };
        };
      ])
    "Unexpected C++ comment tokens";
  check
    (Editor_state.language_data_at state Language.Data.close_brackets 4
    = [
        {
          brackets = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "("; "["; "{"; "'"; "\"" ]);
          before = None;
          string_prefixes =
            Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "L"; "u"; "U"; "u8"; "LR"; "UR"; "uR"; "u8R"; "R" ]);
        };
      ])
    "Unexpected C++ bracket metadata";
  match Editor_state.language_data_at state Indent.indent_on_input_rule 4 with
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
  | _ -> failwith "Expected one C++ on-input indentation rule"

let highlighting () =
  let source =
    "export module demo:part;\n\
     #include <vector>\n\
     int f() { return obj.x(F()); } // 🚀\n\
     auto s = R\"!(🚀)!\";"
  in
  let theme =
    let open H.Tags in
    H.Highlighter.of_tags
      [
        ([ definition_keyword ], "definition-keyword");
        ([ namespace ], "namespace");
        ([ label_name ], "label");
        ([ processing_instruction ], "directive");
        ([ special string ], "special-string");
        ([ standard type_name ], "primitive");
        ([ function_ (definition variable_name) ], "definition");
        ([ control_keyword ], "control");
        ([ function_ property_name ], "method");
        ([ variable_name ], "variable");
        ([ function_ variable_name ], "function");
        ([ line_comment ], "comment");
        ([ deref_operator ], "deref");
      ]
  in
  let expected =
    [
      (0, 6, "definition-keyword");
      (7, 13, "definition-keyword");
      (14, 18, "namespace");
      (19, 23, "label");
      (25, 33, "directive");
      (34, 42, "special-string");
      (43, 46, "primitive");
      (47, 48, "definition");
      (53, 59, "control");
      (60, 63, "variable");
      (64, 65, "method");
      (66, 67, "function");
      (74, 79, "comment");
      (80, 84, "definition-keyword");
      (85, 86, "variable");
      (89, 98, "special-string");
    ]
  in
  let tree = Language.syntax_tree (create source) in
  let spans = ref [] in
  H.highlight_tree
    ~put_style:(fun from to_ classes -> spans := (from, to_, classes) :: !spans)
    tree [ theme ];
  check (List.rev !spans = expected) "Unexpected C++ highlight spans"

let syntax_indentation_and_folding () =
  let verify (source, expected_indents, expected_folds) =
    let state = create source in
    let doc = Editor_state.doc state in
    check (Text.lines doc = List.length expected_indents) "Wrong line count";
    let folds =
      List.filter_map Fun.id
        (List.mapi
           (fun index expected ->
             let line = index + 1 in
             let bounds = Text.line_bounds doc line in
             check
               (Indent.get_indentation_at state bounds.from = expected)
               (Printf.sprintf "Unexpected C++ indentation on line %d" line);
             Fold.foldable state ~line_start:bounds.from ~line_end:bounds.to_
             |> Option.map (fun { Fold.from; to_ } -> (line, from, to_)))
           expected_indents)
    in
    check (folds = expected_folds) ("Unexpected C++ folds in " ^ source)
  in
  List.iter verify
    [
      ( "int main() {\n\
        \  if (true)\n\
         foo();\n\
         else\n\
         bar();\n\
        \  try\n\
         {foo();\n\
         }\n\
         catch (...)\n\
         {\n\
         }\n\
        \  label:\n\
        \    /* first\n\
         inside\n\
         */\n\
        \  return\n\
         x;\n\
         }",
        [
          Some 0;
          Some 2;
          Some 4;
          Some 2;
          Some 4;
          Some 2;
          Some 2;
          Some 0;
          Some 2;
          Some 4;
          Some 0;
          Some 2;
          Some 2;
          None;
          None;
          Some 2;
          Some 4;
          Some 0;
        ],
        [ (1, 12, 120); (7, 51, 58); (10, 73, 74); (13, 91, 105) ] );
      ( "int f(int n) {\n\
        \  switch (n) {\n\
        \    case 1:\n\
         run();\n\
         break;\n\
        \    default:\n\
         break;\n\
        \  }\n\
         }",
        List.map Option.some [ 0; 2; 4; 6; 6; 4; 6; 2; 0 ],
        [ (1, 14, 80); (2, 29, 78) ] );
      ( "namespace N {\n\
        \  /* 🚀 first\n\
        \   * more */\n\
        \  enum E {\n\
        \    Some, None\n\
        \  };\n\
        \  struct S {\n\
        \    int x;\n\
        \  };\n\
        \  int f() {\n\
        \    int values[] = {\n\
        \      1, 2\n\
        \    };\n\
        \  }\n\
         }",
        [
          Some 0;
          Some 2;
          None;
          Some 2;
          Some 4;
          Some 2;
          Some 2;
          Some 4;
          Some 2;
          Some 2;
          Some 4;
          Some 6;
          Some 4;
          Some 2;
          Some 0;
        ],
        [
          (1, 13, 156);
          (2, 18, 38);
          (4, 51, 69);
          (7, 84, 98);
          (10, 112, 154);
          (11, 133, 149);
        ] );
    ]

let on_input_indentation () =
  let source = "int f() {\n\u{00a0}    " in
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
  let spec =
    Transaction.spec ~changes
      ~selection:(Editor_selection.single (from + 1))
      ~user_event:"input.type" ()
  in
  let state = Transaction.state (Editor_state.update state [ spec ]) in
  check
    (Utf16.to_utf8 (Editor_state.slice_doc state ()) = "int f() {\n}")
    "Unexpected C++ automatic reindentation";
  check
    (Selection_range.head (Editor_selection.main (Editor_state.selection state))
    = 11)
    "Unexpected selection after C++ automatic reindentation"

let supplemental_cpp_cases =
  [
    ("C++ editor reference: language metadata", language_data);
    ("C++ editor reference: UTF-16 highlight spans", highlighting);
    ( "C++ editor reference: syntax indentation and folding",
      syntax_indentation_and_folding );
    ( "C++ editor reference: on-input indentation and selection",
      on_input_indentation );
  ]

let () =
  List.iter
    (fun (title, test) ->
      try test () with exn -> failwith (title ^ ": " ^ Printexc.to_string exn))
    supplemental_cpp_cases;
  Printf.printf "%d supplemental C++ editor cases passed\n%!"
    (List.length supplemental_cpp_cases)
