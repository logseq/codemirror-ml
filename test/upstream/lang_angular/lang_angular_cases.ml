(* Supplemental cases recorded against the styled local parser from the
   published @codemirror/lang-angular 0.1.4 bundle (55bf1cdebf806484d223c694f8b84584a54d5794),
   with the pinned Lezer LR 1.4.13, Common 1.5.7, and Highlight 1.2.5. *)

open Codemirror_ml_lang_angular
open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common

module Highlight = Codemirror_ml_lezer_highlight.Highlight

let highlighter =
  let open Highlight in
  Highlighter.of_tags
    [
      ([ Tags.content ], "content");
      ([ Tags.definition_operator ], "definitionOperator");
      ([ Tags.attribute_name ], "attributeName");
      ([ Tags.attribute_value ], "attributeValue");
      ([ Tags.character ], "character");
      ([ Tags.invalid ], "invalid");
      ([ Tags.variable_name ], "variableName");
      ([ Tags.keyword ], "keyword");
      ([ Tags.brace ], "brace");
      ([ Tags.paren ], "paren");
      ([ Tags.bracket ], "bracket");
      ([ Tags.punctuation ], "punctuation");
      ([ Tags.special Tags.attribute_name ], "specialAttributeName");
    ]

let check_spans kind expected actual =
  if actual <> expected then
    let show spans =
      String.concat ", "
        (List.map
           (fun (name, from, to_) ->
             Printf.sprintf "%s [%d,%d)" name from to_)
           spans)
    in
    failwith
      (Printf.sprintf "expected %s %s\nactual %s %s" kind (show expected)
         kind (show actual))

let check_tree actual ~tree ~nodes ~styles =
  let shape = Tree.to_string actual in
  if shape <> tree then
    failwith (Printf.sprintf "expected tree %s\nactual tree %s" tree shape);
  let spans = ref [] in
  Tree.iterate actual ~enter:(fun cursor ->
      spans :=
        (Tree_cursor.name cursor, Tree_cursor.from cursor, Tree_cursor.to_ cursor)
        :: !spans;
      true);
  check_spans "nodes" nodes (List.rev !spans);
  let highlights = ref [] in
  Highlight.highlight_tree actual [ highlighter ] ~put_style:(fun from to_ style ->
      highlights := (style, from, to_) :: !highlights);
  check_spans "styles" styles (List.rev !highlights)

let check_parse parser source =
  check_tree
    (Lezer_lr.Parse.parse parser (Input.of_text (Input.Text.of_utf8 source)))

let content () =
  check_parse content_parser "💡 lead &amp;\r\n&bad {{}} then { {{ a } b }}\nlast"
    ~tree:{|Content(Text,Text,Interpolation("{{","}}"),Text,Interpolation("{{",InterpolationContent,"}}"),Text,Text)|}
    ~nodes:
      [
        ("Content", 0, 48);
        ("Text", 0, 15);
        ("Text", 15, 20);
        ("Interpolation", 20, 24);
        ("{{", 20, 22);
        ("}}", 22, 24);
        ("Text", 24, 32);
        ("Interpolation", 32, 43);
        ("{{", 32, 34);
        ("InterpolationContent", 34, 41);
        ("}}", 41, 43);
        ("Text", 43, 44);
        ("Text", 44, 48);
      ]
    ~styles:
      [
        ("content", 0, 15);
        ("content", 15, 20);
        ("brace", 20, 22);
        ("brace", 22, 24);
        ("content", 24, 32);
        ("brace", 32, 34);
        ("brace", 41, 43);
        ("content", 43, 44);
        ("content", 44, 48);
      ];
  check_parse content_parser "{{💡}}\n💡"
    ~tree:{|Content(Interpolation("{{",InterpolationContent,"}}"),Text,Text)|}
    ~nodes:
      [
        ("Content", 0, 9);
        ("Interpolation", 0, 6);
        ("{{", 0, 2);
        ("InterpolationContent", 2, 4);
        ("}}", 4, 6);
        ("Text", 6, 7);
        ("Text", 7, 9);
      ]
    ~styles:
      [ ("brace", 0, 2); ("brace", 4, 6); ("content", 6, 7); ("content", 7, 9) ];
  check_parse content_parser "" ~tree:"Content(⚠)"
    ~nodes:[ ("Content", 0, 0); ("⚠", 0, 0) ] ~styles:[]

let plain_attributes () =
  check_parse attribute_parser "title='💡 &amp; & {{ name }} tail'"
    ~tree:{|Attribute(AttributeName(Identifier),Is,AttributeValue(Entity,InvalidEntity,Interpolation("{{",InterpolationContent,"}}")))|}
    ~nodes:
      [
        ("Attribute", 0, 34);
        ("AttributeName", 0, 5);
        ("Identifier", 0, 5);
        ("Is", 5, 6);
        ("AttributeValue", 6, 34);
        ("Entity", 10, 15);
        ("InvalidEntity", 16, 17);
        ("Interpolation", 18, 28);
        ("{{", 18, 20);
        ("InterpolationContent", 20, 26);
        ("}}", 26, 28);
      ]
    ~styles:
      [
        ("definitionOperator", 5, 6);
        ("attributeValue", 6, 10);
        ("character", 10, 15);
        ("attributeValue", 15, 16);
        ("invalid", 16, 17);
        ("attributeValue", 17, 18);
        ("brace", 18, 20);
        ("brace", 26, 28);
        ("attributeValue", 28, 34);
      ];
  check_parse attribute_parser {|data-id="💡 {{}} &gt; &"|}
    ~tree:{|Attribute(AttributeName(Identifier),Is,AttributeValue(Interpolation("{{","}}"),Entity,InvalidEntity))|}
    ~nodes:
      [
        ("Attribute", 0, 24);
        ("AttributeName", 0, 7);
        ("Identifier", 0, 7);
        ("Is", 7, 8);
        ("AttributeValue", 8, 24);
        ("Interpolation", 12, 16);
        ("{{", 12, 14);
        ("}}", 14, 16);
        ("Entity", 17, 21);
        ("InvalidEntity", 22, 23);
      ]
    ~styles:
      [
        ("definitionOperator", 7, 8);
        ("attributeValue", 8, 12);
        ("brace", 12, 14);
        ("brace", 14, 16);
        ("attributeValue", 16, 17);
        ("character", 17, 21);
        ("attributeValue", 21, 22);
        ("invalid", 22, 23);
        ("attributeValue", 23, 24);
      ]

let bound_attributes () =
  check_parse attribute_parser {|[(model.value)] = '💡 {{ raw }} &amp; "x"'|}
    ~tree:{|Attribute(BoundAttributeName("[","(",Identifier,Identifier,")","]"),Is,ExpressionAttributeValue(AttributeInterpolation))|}
    ~nodes:
      [
        ("Attribute", 0, 42);
        ("BoundAttributeName", 0, 15);
        ("[", 0, 1);
        ("(", 1, 2);
        ("Identifier", 2, 7);
        ("Identifier", 8, 13);
        (")", 13, 14);
        ("]", 14, 15);
        ("Is", 16, 17);
        ("ExpressionAttributeValue", 18, 42);
        ("AttributeInterpolation", 19, 41);
      ]
    ~styles:
      [
        ("bracket", 0, 1);
        ("paren", 1, 2);
        ("attributeName", 2, 7);
        ("attributeName", 8, 13);
        ("paren", 13, 14);
        ("bracket", 14, 15);
        ("definitionOperator", 16, 17);
        ("attributeValue", 18, 19);
        ("attributeValue", 41, 42);
      ];
  check_parse attribute_parser {|[value]="a &amp; {{ b }} 'c'"|}
    ~tree:{|Attribute(BoundAttributeName("[",Identifier,"]"),Is,ExpressionAttributeValue(AttributeInterpolation))|}
    ~nodes:
      [
        ("Attribute", 0, 29);
        ("BoundAttributeName", 0, 7);
        ("[", 0, 1);
        ("Identifier", 1, 6);
        ("]", 6, 7);
        ("Is", 7, 8);
        ("ExpressionAttributeValue", 8, 29);
        ("AttributeInterpolation", 9, 28);
      ]
    ~styles:
      [
        ("bracket", 0, 1);
        ("attributeName", 1, 6);
        ("bracket", 6, 7);
        ("definitionOperator", 7, 8);
        ("attributeValue", 8, 9);
        ("attributeValue", 28, 29);
      ]

let event_directive_and_reference () =
  check_parse attribute_parser {|(click)="clicked($event)"|}
    ~tree:{|Attribute(EventName("(",Identifier,")"),Is,StatementAttributeValue(AttributeInterpolation))|}
    ~nodes:
      [
        ("Attribute", 0, 25);
        ("EventName", 0, 7);
        ("(", 0, 1);
        ("Identifier", 1, 6);
        (")", 6, 7);
        ("Is", 7, 8);
        ("StatementAttributeValue", 8, 25);
        ("AttributeInterpolation", 9, 24);
      ]
    ~styles:
      [
        ("paren", 0, 1);
        ("specialAttributeName", 1, 6);
        ("paren", 6, 7);
        ("definitionOperator", 7, 8);
        ("attributeValue", 8, 9);
        ("attributeValue", 24, 25);
      ];
  check_parse attribute_parser "*ngIf='condition &amp; {{ raw }}'"
    ~tree:{|Attribute(DirectiveName("*",Identifier),Is,StatementAttributeValue(AttributeInterpolation))|}
    ~nodes:
      [
        ("Attribute", 0, 33);
        ("DirectiveName", 0, 5);
        ("*", 0, 1);
        ("Identifier", 1, 5);
        ("Is", 5, 6);
        ("StatementAttributeValue", 6, 33);
        ("AttributeInterpolation", 7, 32);
      ]
    ~styles:
      [
        ("keyword", 1, 5);
        ("definitionOperator", 5, 6);
        ("attributeValue", 6, 7);
        ("attributeValue", 32, 33);
      ];
  check_parse attribute_parser {|#field="input"|}
    ~tree:{|Attribute(ReferenceName("#",Identifier),Is,ExpressionAttributeValue(AttributeInterpolation))|}
    ~nodes:
      [
        ("Attribute", 0, 14);
        ("ReferenceName", 0, 6);
        ("#", 0, 1);
        ("Identifier", 1, 6);
        ("Is", 6, 7);
        ("ExpressionAttributeValue", 7, 14);
        ("AttributeInterpolation", 8, 13);
      ]
    ~styles:
      [
        ("punctuation", 0, 1);
        ("variableName", 1, 6);
        ("definitionOperator", 6, 7);
        ("attributeValue", 7, 8);
        ("attributeValue", 13, 14);
      ]

let editor_recovery () =
  let language =
    Language.Lr_language.define ~name:"angular-content" content_parser
    |> Language.Lr_language.language
  in
  let state =
    Editor_state.create
      ~doc:(Change_set.String (Utf16.of_utf8 "💡 {{ value }}"))
      ~extensions:
        (Extension.group
           [
             Language.Support.extension (Language.Support.create language);
             Facet.of_ Language.parse_clock (fun () -> 0.);
           ])
      ()
  in
  let check_state state =
    assert (Language.is_active_at language state 0);
    assert (Language.syntax_tree_available state);
    check_tree (Language.syntax_tree state)
  in
  let check_intact state =
    check_state state
      ~tree:{|Content(Text,Interpolation("{{",InterpolationContent,"}}"))|}
      ~nodes:
        [
          ("Content", 0, 14);
          ("Text", 0, 3);
          ("Interpolation", 3, 14);
          ("{{", 3, 5);
          ("InterpolationContent", 5, 12);
          ("}}", 12, 14);
        ]
      ~styles:[ ("content", 0, 3); ("brace", 3, 5); ("brace", 12, 14) ]
  in
  let edit state changes =
    Editor_state.update state [ Transaction.spec ~changes () ] |> Transaction.state
  in
  check_intact state;
  let damaged = edit state (Edit { from = 13; to_ = Some 14; insert = None }) in
  check_state damaged
    ~tree:{|Content(Text,Interpolation("{{",InterpolationContent,⚠),Text)|}
    ~nodes:
      [
        ("Content", 0, 13);
        ("Text", 0, 3);
        ("Interpolation", 3, 12);
        ("{{", 3, 5);
        ("InterpolationContent", 5, 12);
        ("⚠", 12, 12);
        ("Text", 12, 13);
      ]
    ~styles:[ ("content", 0, 3); ("brace", 3, 5); ("content", 12, 13) ];
  let restored =
    edit damaged
      (Edit { from = 13; to_ = None; insert = Some (String (Utf16.of_utf8 "}")) })
  in
  check_intact restored

(* Mixed trees and metadata recorded against the same published Angular bundle
   with pinned @codemirror/lang-html 6.4.12 and lang-javascript 6.2.5. *)
let mixed_template () =
  let parser = Language.Lr_language.parser angular_language in
  check_parse parser
    "<box title='plain' aria-label='{{ name }}' *ngIf='ok' [value]='n + 1' \
     (tap)='hit(); n++' #ref>💡 {{name}}</box><thing/>"
    ~tree:
      ("Document(Element(OpenTag(StartTag,TagName,Attribute(AttributeName,Is,AttributeValue),"
      ^ {|Attribute(AttributeName(Identifier),Is,AttributeValue(Interpolation("{{",SingleExpression(VariableName),"}}"))),|}
      ^ {|Attribute(DirectiveName("*",Identifier),Is,StatementAttributeValue(Script(ExpressionStatement(VariableName)))),|}
      ^ {|Attribute(BoundAttributeName("[",Identifier,"]"),Is,ExpressionAttributeValue(SingleExpression(BinaryExpression(VariableName,ArithOp,Number)))),|}
      ^ {|Attribute(EventName("(",Identifier,")"),Is,StatementAttributeValue(Script(ExpressionStatement(CallExpression(VariableName,ArgList("(",")")),";"),ExpressionStatement(PostfixExpression(VariableName,ArithOp))))),|}
      ^ {|Attribute(ReferenceName("#",Identifier)),EndTag),Content(Text,Interpolation("{{",SingleExpression(VariableName),"}}")),|}
      ^ "CloseTag(StartCloseTag,TagName,EndTag)),Element(SelfClosingTag(StartTag,TagName,SelfClosingEndTag)))")
    ~nodes:
      [
        ("Document", 0, 119);
        ("Element", 0, 111);
        ("OpenTag", 0, 94);
        ("StartTag", 0, 1);
        ("TagName", 1, 4);
        ("Attribute", 5, 18);
        ("AttributeName", 5, 10);
        ("Is", 10, 11);
        ("AttributeValue", 11, 18);
        ("Attribute", 19, 42);
        ("AttributeName", 19, 29);
        ("Identifier", 19, 29);
        ("Is", 29, 30);
        ("AttributeValue", 30, 42);
        ("Interpolation", 31, 41);
        ("{{", 31, 33);
        ("SingleExpression", 33, 39);
        ("VariableName", 34, 38);
        ("}}", 39, 41);
        ("Attribute", 43, 53);
        ("DirectiveName", 43, 48);
        ("*", 43, 44);
        ("Identifier", 44, 48);
        ("Is", 48, 49);
        ("StatementAttributeValue", 49, 53);
        ("Script", 50, 52);
        ("ExpressionStatement", 50, 52);
        ("VariableName", 50, 52);
        ("Attribute", 54, 69);
        ("BoundAttributeName", 54, 61);
        ("[", 54, 55);
        ("Identifier", 55, 60);
        ("]", 60, 61);
        ("Is", 61, 62);
        ("ExpressionAttributeValue", 62, 69);
        ("SingleExpression", 63, 68);
        ("BinaryExpression", 63, 68);
        ("VariableName", 63, 64);
        ("ArithOp", 65, 66);
        ("Number", 67, 68);
        ("Attribute", 70, 88);
        ("EventName", 70, 75);
        ("(", 70, 71);
        ("Identifier", 71, 74);
        (")", 74, 75);
        ("Is", 75, 76);
        ("StatementAttributeValue", 76, 88);
        ("Script", 77, 87);
        ("ExpressionStatement", 77, 83);
        ("CallExpression", 77, 82);
        ("VariableName", 77, 80);
        ("ArgList", 80, 82);
        ("(", 80, 81);
        (")", 81, 82);
        (";", 82, 83);
        ("ExpressionStatement", 84, 87);
        ("PostfixExpression", 84, 87);
        ("VariableName", 84, 85);
        ("ArithOp", 85, 87);
        ("Attribute", 89, 93);
        ("ReferenceName", 89, 93);
        ("#", 89, 90);
        ("Identifier", 90, 93);
        ("EndTag", 93, 94);
        ("Content", 94, 105);
        ("Text", 94, 97);
        ("Interpolation", 97, 105);
        ("{{", 97, 99);
        ("SingleExpression", 99, 103);
        ("VariableName", 99, 103);
        ("}}", 103, 105);
        ("CloseTag", 105, 111);
        ("StartCloseTag", 105, 107);
        ("TagName", 107, 110);
        ("EndTag", 110, 111);
        ("Element", 111, 119);
        ("SelfClosingTag", 111, 119);
        ("StartTag", 111, 112);
        ("TagName", 112, 117);
        ("SelfClosingEndTag", 117, 119);
      ]
    ~styles:
      [
        ("bracket", 0, 1);
        ("attributeName", 5, 10);
        ("definitionOperator", 10, 11);
        ("attributeValue", 11, 18);
        ("definitionOperator", 29, 30);
        ("attributeValue", 30, 31);
        ("brace", 31, 33);
        ("variableName", 34, 38);
        ("brace", 39, 41);
        ("attributeValue", 41, 42);
        ("keyword", 44, 48);
        ("definitionOperator", 48, 49);
        ("attributeValue", 49, 50);
        ("variableName", 50, 52);
        ("attributeValue", 52, 53);
        ("bracket", 54, 55);
        ("attributeName", 55, 60);
        ("bracket", 60, 61);
        ("definitionOperator", 61, 62);
        ("attributeValue", 62, 63);
        ("variableName", 63, 64);
        ("attributeValue", 68, 69);
        ("paren", 70, 71);
        ("specialAttributeName", 71, 74);
        ("paren", 74, 75);
        ("definitionOperator", 75, 76);
        ("attributeValue", 76, 77);
        ("variableName", 77, 80);
        ("paren", 80, 81);
        ("paren", 81, 82);
        ("punctuation", 82, 83);
        ("variableName", 84, 85);
        ("attributeValue", 87, 88);
        ("punctuation", 89, 90);
        ("variableName", 90, 93);
        ("bracket", 93, 94);
        ("content", 94, 97);
        ("brace", 97, 99);
        ("variableName", 99, 103);
        ("brace", 103, 105);
        ("bracket", 105, 107);
        ("bracket", 110, 111);
        ("bracket", 111, 112);
        ("bracket", 117, 119);
      ]

let angular_state support source =
  Editor_state.create
    ~doc:(Change_set.String (Utf16.of_utf8 source))
    ~extensions:
      (Extension.group
         [
           Language.Support.extension support;
           Facet.of_ Language.parse_clock (fun () -> 0.);
         ])
    ()

let mixed_editor_recovery () =
  let support = angular () in
  let language = Language.Support.language support in
  let javascript =
    Language.Lr_language.language
      Codemirror_ml_lang_javascript.javascript_language
  in
  let state = angular_state support "<p>💡 {{ a }}</p>" in
  let initial =
    {|Document(Element(OpenTag(StartTag,TagName,EndTag),Content(Text,Interpolation("{{",SingleExpression(VariableName),"}}")),CloseTag(StartCloseTag,TagName,EndTag)))|}
  in
  let check state shape content_end =
    let tree = Language.syntax_tree state in
    assert (Language.syntax_tree_available state);
    assert (Tree.to_string tree = shape);
    let expression = Tree.resolve_inner ~side:Tree.Left tree 11 in
    check_spans "mounted expression"
      [ ("SingleExpression", 8, 11) ]
      [ (Syntax_node.name expression, Syntax_node.from expression,
         Syntax_node.to_ expression) ];
    let closing = Tree.resolve_inner ~side:Tree.Right tree content_end in
    assert (Syntax_node.name closing = "StartCloseTag");
    assert (Syntax_node.from closing = content_end);
    assert (Language.is_active_at language state 2);
    assert (not (Language.is_active_at language state 10));
    assert (Language.is_active_at javascript state 10)
  in
  assert (Language.name language = "angular");
  check state initial 13;
  let update state changes =
    Editor_state.update state [ Transaction.spec ~changes () ] |> Transaction.state
  in
  let damaged = update state (Edit { from = 12; to_ = Some 13; insert = None }) in
  check damaged
    {|Document(Element(OpenTag(StartTag,TagName,EndTag),Content(Text,Interpolation("{{",SingleExpression(VariableName),⚠),Text),CloseTag(StartCloseTag,TagName,EndTag)))|}
    12;
  let restored =
    update damaged
      (Edit { from = 12; to_ = None; insert = Some (String (Utf16.of_utf8 "}")) })
  in
  check restored initial 13

let configured_html_support () =
  let module Html = Codemirror_ml_lang_html in
  let module Autocomplete = Codemirror_ml_autocomplete in
  let module Data = Language.Data in
  let text = Utf16.of_utf8 in
  let base =
    Html.configure_html ~self_closing_tags:false ~auto_close_tags:false
      ~extra_tags:
        [
          ( text "widget-card",
            Html.tag_spec ~attrs:[ (text "theme", Html.Values [ text "dark" ]) ] () );
        ]
      ()
  in
  let support = angular ~base () in
  let state =
    angular_state support
      "<box>\n<!--plain-->\n💡 {{ a }}\n<script>const n = 1</script>\n</box>"
  in
  assert (Language.syntax_tree_available state);
  assert
    (Tree.to_string (Language.syntax_tree state)
    = ("Document(Element(OpenTag(StartTag,TagName,EndTag),Content(Text),Comment,"
      ^ {|Content(Text,Text,Interpolation("{{",SingleExpression(VariableName),"}}"),Text),|}
      ^ "Element(OpenTag(StartTag,TagName,EndTag),Script(VariableDeclaration(const,VariableDefinition,Equals,Number)),"
      ^ "CloseTag(StartCloseTag,TagName,EndTag)),Content(Text),CloseTag(StartCloseTag,TagName,EndTag)))"));
  assert (Fold.foldable state ~line_start:0 ~line_end:5 = Some { from = 5; to_ = 59 });
  assert (Indent.get_indentation_at state 6 = Some 2);
  assert
    (Editor_state.language_data_at state Data.close_brackets 2
    = [ { brackets = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "["; "{"; "\"" ]);
         before = None; string_prefixes = None } ]);
  assert
    (Editor_state.language_data_at state Data.comment_tokens 2
    = [ { line = None; block = Some { opening = text "<!--"; closing = text "-->" } } ]);
  assert
    (Editor_state.language_data_at state Data.comment_tokens 26
    = [ { line = Some (text "//"); block = Some { opening = text "/*"; closing = text "*/" } } ]);
  (match Editor_state.language_data_at state Indent.indent_on_input_rule 2 with
  | [ angular_indent; html_indent ] ->
      assert (List.for_all (fun s -> angular_indent (text s)) [ "]"; "\t }"; " ]" ]);
      assert
        (List.for_all (fun s -> not (angular_indent (text s)))
           [ ""; "}\n"; "] "; "x]"; ")" ]);
      assert (html_indent (text "  </box>"))
  | _ -> failwith "expected Angular and HTML indentation triggers");
  assert
    (Tree.to_string (Language.syntax_tree (angular_state support "<thing/>"))
    = "Document(Element(OpenTag(StartTag,TagName,EndTag)))");
  let completion_state = angular_state support "<widget-card theme=" in
  let pos = 19 in
  match Autocomplete.Editor.sources_at completion_state ~pos with
  | [ source ] -> (
      match
        Autocomplete.Completion.run_source source
          {
            state = completion_state;
            pos;
            activation = Explicit;
            view = None;
            aborted = (fun () -> false);
            on_abort = (fun ~on_doc_change:_ _ -> ());
          }
      with
      | Autocomplete.Completion.Immediate (Some result) ->
          assert (result.from = pos && Option.value result.to_ ~default:pos = pos);
          assert
            (List.map
               (fun (c : (_, _) Autocomplete.Completion.t) -> Utf16.of_code_units c.label)
               result.options
            = [ text "dark" ])
      | _ -> failwith "expected HTML attribute value completions")
  | _ -> failwith "expected the configured HTML completion source"

let supplemental_cases =
  [
    ("Reference parser: content boundaries and UTF-16 interpolation", content);
    ("Reference parser: interpolation and entities in quoted attributes", plain_attributes);
    ("Reference parser: bound attributes and script quote boundaries", bound_attributes);
    ("Reference parser: statement and reference attributes with contextual styles",
     event_directive_and_reference);
    ("Editor API: content syntax tree recovers through UTF-16 transactions", editor_recovery);
    ("Reference parser: mixed HTML template and JavaScript syntax", mixed_template);
    ("Editor API: mixed syntax tree recovers through UTF-16 transactions",
     mixed_editor_recovery);
    ("Editor API: Angular retains the configured HTML language and support",
     configured_html_support);
  ]

let () =
  List.iter
    (fun (name, run) ->
      try run () with exn -> failwith (name ^ ": " ^ Printexc.to_string exn))
    supplemental_cases
