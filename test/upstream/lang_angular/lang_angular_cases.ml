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

let supplemental_cases =
  [
    ("Reference parser: content boundaries and UTF-16 interpolation", content);
    ("Reference parser: interpolation and entities in quoted attributes", plain_attributes);
    ("Reference parser: bound attributes and script quote boundaries", bound_attributes);
    ("Reference parser: statement and reference attributes with contextual styles",
     event_directive_and_reference);
    ("Editor API: content syntax tree recovers through UTF-16 transactions", editor_recovery);
  ]

let () =
  List.iter
    (fun (name, run) ->
      try run () with exn -> failwith (name ^ ": " ^ Printexc.to_string exn))
    supplemental_cases
