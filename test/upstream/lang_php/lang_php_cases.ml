(* Supplemental reference cases for @codemirror/lang-php 6.0.2 at
   ce25655e29f32714d3f9b7b3732084445821907d. There are no runnable
   registrations in the pinned CodeMirror package. *)

open Codemirror_ml_lang_php
open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common

let check condition message = if not condition then failwith message

let create_with_support support doc =
  let extensions =
    Extension.group
      [
        Language.Support.extension support;
        Facet.of_ Language.parse_clock (fun () -> 0.);
      ]
  in
  Editor_state.create
    ~doc:(Change_set.String (Utf16.of_utf8 doc))
    ~extensions ()

let create ?plain ?(base_language = None) doc =
  create_with_support (php_with_base ?plain ~base_language ()) doc

let language_data () =
  let state = create ~plain:true "$value = 'text';" in
  let active = Language.Lr_language.language php_language in
  check (Language.name active = "php") "Unexpected PHP language name";
  check (Language.is_active_at active state 3) "PHP language is inactive";
  let data key = Editor_state.language_data_at state key 3 in
  check
    (data Language.Data.comment_tokens
    = [
        {
          line = Some (Utf16.of_utf8 "//");
          block =
            Some { opening = Utf16.of_utf8 "/*"; closing = Utf16.of_utf8 "*/" };
        };
      ])
    "Unexpected PHP comment tokens";
  check
    (data Language.Data.word_chars = [ Utf16.of_utf8 "$" ])
    "Expected dollar sign in PHP word characters";
  check
    (data Language.Data.close_brackets
    = [
        {
          brackets = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "("; "["; "{"; "'"; "\"" ]);
          before = None;
          string_prefixes = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "b"; "B" ]);
        };
      ])
    "Unexpected PHP close bracket data";
  match data Indent.indent_on_input_rule with
  | [ matches ] ->
      List.iter
        (fun (source, expected) ->
          check
            (matches (Utf16.of_utf8 source) = expected)
            (Printf.sprintf "Unexpected PHP indentation trigger for %S" source))
        [
          ("case ", true);
          ("case\t", false);
          ("    endif", true);
          ("    ENDiF", false);
          ("elseif", true);
          ("elseifMore", false);
          ("  }\n", false);
          ("\u{FEFF}\u{3000}default:", true);
          ("\u{0085}}", false);
        ]
  | _ -> failwith "Expected exactly one PHP indent-on-input rule"

let indentation_and_folding () =
  let fold from to_ = Some { Range.from; to_ } in
  let check_document source expectation =
    let state = create ~plain:true source in
    List.iteri
      (fun index (indent, fold) ->
        let line = index + 1 in
        let bounds = Text.line_bounds (Editor_state.doc state) line in
        check
          (Indent.get_indentation_at state bounds.from = indent)
          (Printf.sprintf "Unexpected indentation on line %d of %S" line source);
        check
          (Fold.foldable state ~line_start:bounds.from ~line_end:bounds.to_
          = fold)
          (Printf.sprintf "Unexpected fold on line %d of %S" line source))
      expectation
  in
  check_document "if ($x):\n  echo $x;\nelse:\n  echo 'no';\nendif;"
    [
      (Some 0, fold 8 19);
      (Some 2, None);
      (Some 0, fold 25 38);
      (Some 2, None);
      (Some 0, None);
    ];
  check_document
    "class C {\n\
    \  public function f() {\n\
    \    /* open\n\
    \       😀\n\
    \     */\n\
    \    return 0;\n\
    \  }\n\
     }"
    [
      (Some 0, fold 9 82);
      (Some 2, fold 33 80);
      (Some 4, fold 40 61);
      (None, None);
      (None, None);
      (Some 4, None);
      (Some 2, None);
      (Some 0, None);
    ];
  check_document "switch ($x) {\ncase 1:\n  echo $x;\ndefault:\n  break;\n}"
    [
      (Some 0, fold 13 51);
      (Some 2, None);
      (Some 2, None);
      (Some 2, None);
      (Some 2, None);
      (Some 0, None);
    ];
  check_document "$f = fn($x) =>\n    $x + 1;"
    [ (Some 0, None); (Some 2, None) ]

let template_modes () =
  let source = {|{"s":"😀<?php echo $x ?>!"}|} in
  let json =
    Language.Lr_language.language Codemirror_ml_lang_json.json_language
  in
  let php = Language.Lr_language.language php_language in
  let outer =
    "Template(TextInterpolation(Text,PhpOpen),EchoStatement(echo,VariableName),TextInterpolation(PhpClose,Text))"
  in
  let state = create ~base_language:(Some json) source in
  let tree = Language.syntax_tree state in
  check (Tree.to_string tree = outer) "Unexpected PHP template tree";
  check (Tree.length tree = 27) "Unexpected template UTF-16 length";
  (match Tree.prop tree Tree.mounted with
  | None -> failwith "Missing explicit JSON base language"
  | Some mount ->
      check
        (mount.overlay
        = Some [ { Range.from = 0; to_ = 8 }; { from = 24; to_ = 27 } ])
        "Unexpected UTF-16 overlay ranges";
      check
        (Tree.to_string mount.tree
       = {|JsonText(Object("{",Property(PropertyName,":",String),"}"))|})
        "Unexpected JSON base parse");
  check
    (List.map
       (fun pos ->
         ( Language.is_active_at php state pos,
           Language.is_active_at json state pos ))
       [ 3; 6; 15; 23; 25 ]
    = [
        (false, true); (false, true); (true, false); (true, false); (false, true);
      ])
    "Unexpected language on a PHP or JSON range";
  let disabled = Language.syntax_tree (create source) in
  check
    (Tree.prop disabled Tree.mounted = None && Tree.to_string disabled = outer)
    "Explicitly disabling the base should leave the PHP tree";
  let plain =
    Language.syntax_tree (create ~plain:true ~base_language:(Some json) source)
  in
  check
    (Tree.prop plain Tree.mounted = None)
    "Plain PHP should have no text overlay";
  check
    (Tree.to_string plain
   = {|Program(Block("{",ExpressionStatement(ConditionalExpression(String,⚠,":",String(VariableName)),⚠),"}"))|}
    )
    "Plain PHP should start at the beginning of the document"

let default_html_overlay () =
  let state =
    create_with_support (php ()) "<div>😀<?php echo $x ?><b>ok</b></section>"
  in
  let tree = Language.syntax_tree state in
  check (Tree.length tree = 42) "Unexpected PHP/HTML UTF-16 length";
  (match Tree.prop tree Tree.mounted with
  | None -> failwith "Missing default HTML overlay"
  | Some mount ->
      check
        (mount.overlay
        = Some [ { Range.from = 0; to_ = 7 }; { from = 23; to_ = 42 } ])
        "Unexpected HTML overlay ranges";
      check
        (Tree.to_string mount.tree
       = "Document(Element(OpenTag(StartTag,TagName,EndTag),Text,Element(OpenTag(StartTag,TagName,EndTag),Text,CloseTag(StartCloseTag,TagName,EndTag)),CloseTag(StartCloseTag,TagName,EndTag)))"
        )
        "Default HTML should accept mismatched closing tags");
  let php = Language.Lr_language.language php_language in
  let sources_at = Codemirror_ml_autocomplete.Editor.sources_at state in
  List.iter
    (fun pos ->
      check (not (Language.is_active_at php state pos)) "PHP active in HTML";
      check (List.length (sources_at ~pos) = 1) "Missing HTML completion source")
    [ 2; 25 ];
  check (Language.is_active_at php state 14) "PHP inactive in PHP statement";
  check (sources_at ~pos:14 = []) "HTML completion active in PHP"

let supplemental_cases =
  [
    ("PHP language data and indentation triggers", language_data);
    ("PHP indentation and folding through EditorState", indentation_and_folding);
    ("PHP template overlay, disabled base, and plain Program", template_modes);
    ("PHP default HTML overlay and editor support", default_html_overlay);
  ]

let () =
  List.iter
    (fun (title, run) ->
      try run () with Failure message -> failwith (title ^ ": " ^ message))
    supplemental_cases;
  Printf.printf
    "%d supplemental @codemirror/lang-php cases passed (0 upstream \
     registrations)\n\
     %!"
    (List.length supplemental_cases)
