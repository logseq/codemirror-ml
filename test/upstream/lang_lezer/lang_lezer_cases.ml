(* Supplemental expectations obtained using @lezer/lezer bd0f0b1 and
   @codemirror/lang-lezer b963aba, the pinned sources in the language inventory. *)

open Codemirror_ml_state
open Codemirror_ml_language
open Lezer_common

module Upstream_highlight = Codemirror_ml_lezer_highlight.Highlight
module Lang_lezer = Codemirror_ml_lang_lezer

let check label condition = if not condition then failwith label

let parse source =
  Lezer_lr.Parse.parse Lezer_grammar.parser
    (Input.of_text (Input.Text.of_utf8 source))

let highlighted_spans tree =
  let open Upstream_highlight in
  let highlighter =
    Highlighter.make
      ~style:(function
        | [] -> None
        | tags -> Some (String.concat " " (List.map Tag.to_string tags)))
      ()
  in
  let spans = ref [] in
  highlight_tree tree [ highlighter ] ~put_style:(fun from to_ style ->
      spans := (from, to_, style) :: !spans);
  List.rev !spans

let test_highlighted_grammar () =
  let source =
    {|// 😀
@top Main[prop=Foo] { Inline { (_ | "a")+ } Main? !prec ~amb }
@tokens { T { $[a] | ![b] | @digit } }
@external tokens ext from "./tokens" { Token }
@precedence { prec @right }
/* comment */
kw { @specialize<name, "q">* }|}
  in
  let tree = parse source in
  let expected_tree =
    String.concat ""
      [
        {|Grammar(LineComment,RuleDeclaration("@top",RuleName,Props("[",Prop(Name,"=",Name),"]"),|};
        {|Body("{",Sequence(InlineRule(RuleName,Body("{",Repeat1(ParenExpression("(",Choice(AnyChar,"|",Literal),")"),"+"),"}")),|};
        {|Optional(RuleName,"?"),PrecedenceMarker("!",PrecedenceName),AmbiguityMarker("~",Name)),"}")),|};
        {|TokensDeclaration("@tokens",TokensBody("{",RuleDeclaration(RuleName,Body("{",Choice(CharSet,"|",InvertedCharSet,"|",CharClass),"}")),"}")),|};
        {|ExternalTokensDeclaration("@external",tokens,Name,from,Literal,TokensBody("{",Token(RuleName),"}")),|};
        {|PrecedenceDeclaration("@precedence",PrecedenceBody("{",Precedence(PrecedenceName,"@right"),"}")),BlockComment,|};
        {|RuleDeclaration(RuleName,Body("{",Repeat(Specialization("@specialize",ArgList(RuleName,Literal)),"*"),"}")))|};
      ]
  in
  let expected_spans =
    [
      (0, 5, "lineComment");
      (6, 10, "modifier");
      (11, 15, "definition(variableName)");
      (15, 16, "squareBracket");
      (16, 20, "name");
      (21, 24, "name");
      (24, 25, "squareBracket");
      (26, 27, "brace");
      (28, 34, "definition(variableName)");
      (35, 36, "brace");
      (37, 38, "paren");
      (38, 39, "character");
      (40, 41, "operator");
      (42, 45, "string");
      (45, 46, "paren");
      (46, 47, "operator");
      (48, 49, "brace");
      (50, 54, "variableName");
      (54, 55, "operator");
      (56, 57, "operator");
      (57, 61, "labelName");
      (62, 63, "operator");
      (63, 66, "name");
      (67, 68, "brace");
      (69, 76, "definitionKeyword");
      (77, 78, "brace");
      (79, 80, "definition(variableName)");
      (81, 82, "brace");
      (83, 87, "regexp");
      (88, 89, "operator");
      (90, 94, "regexp");
      (95, 96, "operator");
      (97, 103, "atom");
      (104, 105, "brace");
      (106, 107, "brace");
      (108, 117, "modifier");
      (118, 124, "keyword");
      (125, 128, "name");
      (129, 133, "keyword");
      (134, 144, "string");
      (145, 146, "brace");
      (147, 152, "variableName");
      (153, 154, "brace");
      (155, 166, "definitionKeyword");
      (167, 168, "brace");
      (169, 173, "labelName");
      (174, 180, "modifier");
      (181, 182, "brace");
      (183, 196, "blockComment");
      (197, 199, "definition(variableName)");
      (200, 201, "brace");
      (202, 213, "operatorKeyword");
      (214, 218, "variableName");
      (220, 223, "string");
      (224, 225, "operator");
      (226, 227, "brace");
    ]
  in
  check "Reference tree" (Tree.to_string tree = expected_tree);
  check "Reference highlight spans" (highlighted_spans tree = expected_spans)

let test_recovery () =
  let tree = parse {|Rule { "😀"|} in
  let nodes = ref [] in
  Tree.iterate tree ~enter:(fun cursor ->
      let open Tree_cursor in
      nodes := (name cursor, from cursor, to_ cursor) :: !nodes;
      true);
  check "Reference recovered nodes and UTF-16 positions"
    (List.rev !nodes
    = [
        ("Grammar", 0, 11);
        ("RuleDeclaration", 0, 11);
        ("RuleName", 0, 4);
        ("Body", 5, 11);
        ("{", 5, 6);
        ("Literal", 7, 11);
        ("⚠", 11, 11);
      ]);
  check "Reference recovery highlight spans"
    (highlighted_spans tree
    = [
        (0, 4, "definition(variableName)");
        (5, 6, "brace");
        (7, 11, "string");
      ])

let test_editor_extension () =
  let support = Lang_lezer.lezer () in
  let language = Language.Lr_language.language Lang_lezer.lezer_language in
  let create doc =
    Editor_state.create
      ~doc:(Change_set.String (Utf16.of_utf8 doc))
      ~extensions:
        (Extension.group
           [
             Language.Support.extension support;
             Indent.indent_on_input ();
             Facet.of_ Language.parse_clock (fun () -> 0.);
           ])
      ()
  in
  let state = create "Main {\n  Rule\n    " in
  check "Named language is active in editor state"
    (Language.Support.language support == language
    && Language.name language = "lezer"
    && Language.is_active_at language state 0
    && Node_type.name (Tree.node_type (Language.syntax_tree state)) = "Grammar");
  check "Comment metadata"
    (Editor_state.language_data_at state Language.Data.comment_tokens 0
    = [
        {
          line = Some (Utf16.of_utf8 "//");
          block =
            Some { opening = Utf16.of_utf8 "/*"; closing = Utf16.of_utf8 "*/" };
        };
      ]);
  let indent_rule =
    match Editor_state.language_data_at state Indent.indent_on_input_rule 0 with
    | [ rule ] -> rule
    | _ -> failwith "Expected one indent-on-input predicate"
  in
  List.iter
    (fun (source, expected) ->
      check ("Indent trigger for " ^ source)
        (indent_rule (Utf16.of_utf8 source) = expected))
    [
      ("", false);
      ("}", true);
      (" \t}", true);
      ("\u{00a0}\u{2028}\u{2029}\u{feff}}", true);
      ("\u{0085}}", false);
      ("\u{180e}}", false);
      ("x}", false);
      ("}\n", false);
    ];
  let at = Text.length (Editor_state.doc state) in
  let changes =
    Change_set.Edit
      { from = at; to_ = None; insert = Some (Change_set.String (Utf16.of_utf8 "}")) }
  in
  let selection = Editor_selection.create [ Selection_range.cursor (at + 1) ] in
  let updated =
    Editor_state.update state
      [ Transaction.spec ~changes ~selection ~user_event:"input.type" () ]
    |> Transaction.state
  in
  check "Typing a closing brace reindents the line"
    (Utf16.equal (Editor_state.slice_doc updated ()) (Utf16.of_utf8 "Main {\n  Rule\n}"));
  List.iter
    (fun (source, expected) ->
      let state = create source in
      let line = Text.line_bounds (Editor_state.doc state) 1 in
      check ("Fold range for " ^ source)
        (Fold.foldable state ~line_start:line.from ~line_end:line.to_ = expected))
    [
      ("Rule {\n  Term\n}", Some { Fold.from = 6; to_ = 14 });
      ("@tokens {\n  T { 'x' }\n}", Some { Fold.from = 9; to_ = 22 });
      ("@skip {} {\n  Rule { Term }\n}", Some { Fold.from = 10; to_ = 27 });
      ("@precedence {\n  or @left\n}", Some { Fold.from = 13; to_ = 25 });
      ("@dialects {\n  markdown\n}", None);
    ]

let cases =
  [
    ("Reference parser: contextual highlights", test_highlighted_grammar);
    ("Reference parser: recovery after an astral literal", test_recovery);
    ("API smoke: comments, folding and reindent", test_editor_extension);
  ]

let () =
  List.iter
    (fun (name, run) ->
      match run () with
      | () -> ()
      | exception exn -> failwith (name ^ ": " ^ Printexc.to_string exn))
    cases
