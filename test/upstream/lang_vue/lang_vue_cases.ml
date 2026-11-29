(* Supplemental cases referenced against @codemirror/lang-vue 0.1.3 at
   50efb40d5a538b9397953b4eb51d94d984ab9efa and @lezer/lr 1.4.13. *)

open Codemirror_ml_lang_vue
open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common

module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Editor_view = Codemirror_ml_view.Editor_view

let input doc = Input.of_text (Input.Text.of_utf8 doc)

let collect tree select =
  let spans = ref [] in
  Tree.iterate tree ~enter:(fun cursor ->
      let open Tree.Tree_cursor in
      if select (node cursor) then
        spans := (name cursor, from cursor, to_ cursor) :: !spans;
      true);
  List.rev !spans

let check_shape tree shape =
  let actual = Tree.to_string tree in
  if shape <> actual then
    failwith (Printf.sprintf "expected tree %s\nactual tree %s" shape actual)

let check_tree tree ~shape ~nodes =
  check_shape tree shape;
  assert (collect tree (fun _ -> true) = nodes)

let highlighter =
  let open Highlight in
  Highlighter.of_tags
    [
      ([ Tags.content ], "content");
      ([ Tags.definition_operator ], "definitionOperator");
      ([ Tags.attribute_name ], "attributeName");
      ([ Tags.keyword ], "keyword");
      ([ Tags.variable_name ], "variableName");
      ([ Tags.attribute_value ], "attributeValue");
      ([ Tags.character ], "character");
      ([ Tags.brace ], "brace");
      ([ Tags.punctuation ], "punctuation");
    ]

let check_highlights tree expected =
  let styles = ref [] in
  Highlight.highlight_tree tree [ highlighter ] ~put_style:(fun from to_ style ->
      styles := (from, to_, style) :: !styles);
  assert (List.rev !styles = expected)

let isolated node =
  Syntax_node.prop node Node_prop.isolate = Some Node_prop.Auto

let reference_content () =
  let doc = input "😀 hi &amp; {{ user.名 }}\n{{}} tail" in
  let tree = Lezer_lr.Parse.parse Template.content_parser doc in
  check_tree tree
    ~shape:{|Content(Text,Entity,Text,Interpolation(InterpolationContent,"}}"),Text,Interpolation("}}"),Text)|}
    ~nodes:
      [
        ("Content", 0, 34);
        ("Text", 0, 6);
        ("Entity", 6, 11);
        ("Text", 11, 12);
        ("Interpolation", 12, 24);
        ("InterpolationContent", 14, 22);
        ("}}", 22, 24);
        ("Text", 24, 25);
        ("Interpolation", 25, 29);
        ("}}", 27, 29);
        ("Text", 29, 34);
      ];
  check_highlights tree
    [
      (0, 6, "content");
      (6, 11, "character");
      (11, 12, "content");
      (22, 24, "brace");
      (24, 25, "content");
      (27, 29, "brace");
      (29, 34, "content");
    ];
  assert (
    collect tree isolated = [ ("Interpolation", 12, 24); ("Interpolation", 25, 29) ]);
  let content node = Template.template_region node doc = Some Template.Content in
  assert (
    collect tree content
    = [ ("Text", 0, 6); ("Text", 11, 12); ("Text", 24, 25); ("Text", 29, 34) ]);
  assert (
    collect tree (Template.expression_region Content)
    = [ ("InterpolationContent", 14, 22) ]);
  assert (collect tree (Template.expression_region Attribute) = [])

let reference_attributes () =
  let check doc ~shape ~nodes ~highlights ~script ~isolate ~region =
    let doc = input doc in
    let tree = Lezer_lr.Parse.parse Template.attribute_parser doc in
    check_tree tree ~shape ~nodes;
    check_highlights tree highlights;
    assert (collect tree isolated = isolate);
    assert (collect tree (Template.expression_region Attribute) = script);
    assert (collect tree (Template.expression_region Content) = []);
    assert (Template.template_region (Tree.top_node tree) doc = region)
  in
  check {|v-bind:título.prop = "a + '😀'"|}
    ~shape:{|Attribute(VueAttributeName,":",Identifier,Identifier,Is,ScriptAttributeValue(AttributeScript))|}
    ~nodes:
      [
        ("Attribute", 0, 31);
        ("VueAttributeName", 0, 6);
        (":", 6, 7);
        ("Identifier", 7, 13);
        ("Identifier", 14, 18);
        ("Is", 19, 20);
        ("ScriptAttributeValue", 21, 31);
        ("AttributeScript", 22, 30);
      ]
    ~highlights:
      [
        (0, 6, "keyword");
        (6, 7, "punctuation");
        (7, 13, "variableName");
        (14, 18, "variableName");
        (19, 20, "definitionOperator");
        (21, 22, "attributeValue");
        (30, 31, "attributeValue");
      ]
    ~script:[ ("AttributeScript", 22, 30) ]
    ~isolate:[ ("ScriptAttributeValue", 21, 31) ] ~region:(Some Attribute);
  check {|@click.stop='go("😀")'|}
    ~shape:{|Attribute("@",Identifier,Identifier,Is,ScriptAttributeValue(AttributeScript))|}
    ~nodes:
      [
        ("Attribute", 0, 22);
        ("@", 0, 1);
        ("Identifier", 1, 6);
        ("Identifier", 7, 11);
        ("Is", 11, 12);
        ("ScriptAttributeValue", 12, 22);
        ("AttributeScript", 13, 21);
      ]
    ~highlights:
      [
        (0, 1, "punctuation");
        (1, 6, "variableName");
        (7, 11, "variableName");
        (11, 12, "definitionOperator");
        (12, 13, "attributeValue");
        (21, 22, "attributeValue");
      ]
    ~script:[ ("AttributeScript", 13, 21) ]
    ~isolate:[ ("ScriptAttributeValue", 12, 22) ] ~region:(Some Attribute);
  check {|:x=""|} ~shape:{|Attribute(":",Identifier,Is,ScriptAttributeValue)|}
    ~nodes:
      [
        ("Attribute", 0, 5);
        (":", 0, 1);
        ("Identifier", 1, 2);
        ("Is", 2, 3);
        ("ScriptAttributeValue", 3, 5);
      ]
    ~highlights:
      [
        (0, 1, "punctuation");
        (1, 2, "variableName");
        (2, 3, "definitionOperator");
        (3, 5, "attributeValue");
      ]
    ~script:[] ~isolate:[ ("ScriptAttributeValue", 3, 5) ] ~region:(Some Attribute);
  check "title='😀 &amp; ok'" ~shape:"Attribute(AttributeName,Is,AttributeValue(Entity))"
    ~nodes:
      [
        ("Attribute", 0, 19);
        ("AttributeName", 0, 5);
        ("Is", 5, 6);
        ("AttributeValue", 6, 19);
        ("Entity", 10, 15);
      ]
    ~highlights:
      [
        (0, 5, "attributeName");
        (5, 6, "definitionOperator");
        (6, 10, "attributeValue");
        (10, 15, "character");
        (15, 19, "attributeValue");
      ]
    ~script:[] ~isolate:[ ("AttributeValue", 6, 19) ] ~region:None

let create_editor support doc =
  Editor_state.create
    ~doc:(Change_set.String (Utf16.of_utf8 doc))
    ~extensions:
      (Extension.group
         [
           Language.Support.extension support;
           Facet.of_ Language.parse_clock (fun () -> 0.);
         ])
    ()

let editor_recovery () =
  let language =
    Language.Lr_language.define Template.content_parser
    |> Language.Lr_language.language
  in
  let support = Language.Support.create language in
  let state = create_editor support "😀\n{{ letter }}\nend" in
  assert (Language.is_active_at language state 6);
  let check_initial state =
    assert (Language.syntax_tree_available ~upto:19 state);
    check_tree (Language.syntax_tree state)
      ~shape:{|Content(Text,Interpolation(InterpolationContent,"}}"),Text)|}
      ~nodes:
        [
          ("Content", 0, 19);
          ("Text", 0, 3);
          ("Interpolation", 3, 15);
          ("InterpolationContent", 5, 13);
          ("}}", 13, 15);
          ("Text", 15, 19);
        ]
  in
  let update state ~to_ insert =
    let changes =
      Change_set.Edit { from = 13; to_; insert }
    in
    Editor_state.update state [ Transaction.spec ~changes () ]
    |> Transaction.state
  in
  check_initial state;
  let broken = update state ~to_:(Some 14) None in
  assert (Language.syntax_tree_available ~upto:18 broken);
  check_tree (Language.syntax_tree broken)
    ~shape:"Content(Text,Interpolation(InterpolationContent,⚠))"
    ~nodes:
      [
        ("Content", 0, 18);
        ("Text", 0, 3);
        ("Interpolation", 3, 18);
        ("InterpolationContent", 5, 18);
        ("⚠", 18, 18);
      ];
  check_initial (update broken ~to_:None (Some (String (Utf16.of_utf8 "}"))));
  check_initial state

let mixed_template () =
  let support = vue () in
  let language = Language.Lr_language.language vue_language in
  assert (Language.Support.language support == language);
  assert (Language.name language = "vue");
  let state =
    create_editor support
      {|<template>
  <Widget :msg="msg + '😀'" @click="count++" v-if="ready"/>&amp; {{ greeting }}
</template>
<script>let n = 1</script>
<style>.x { color: red }</style>|}
  in
  let tree = Language.syntax_tree state in
  assert (List.length (Editor_state.facet state Editor_view.input_handler) = 1);
  let shape expression =
    String.concat ""
      [
        {|Document(Element(OpenTag(StartTag,TagName,EndTag),Content(Text),Element(SelfClosingTag(StartTag,TagName,|};
        {|Attribute(":",Identifier,Is,ScriptAttributeValue(SingleExpression(BinaryExpression(VariableName,ArithOp,String)))),|};
        {|Attribute("@",Identifier,Is,ScriptAttributeValue(SingleExpression(PostfixExpression(VariableName,ArithOp)))),|};
        {|Attribute(VueAttributeName,Is,ScriptAttributeValue(SingleExpression(VariableName))),SelfClosingEndTag)),EntityReference,|};
        {|Content(Text,Interpolation(SingleExpression(|};
        expression;
        {|),"}}"),Text),CloseTag(StartCloseTag,TagName,EndTag)),Content(Text),|};
        {|Element(OpenTag(StartTag,TagName,EndTag),Script(VariableDeclaration(let,VariableDefinition,Equals,Number)),|};
        {|CloseTag(StartCloseTag,TagName,EndTag)),Content(Text),|};
        {|Element(OpenTag(StartTag,TagName,EndTag),StyleSheet(RuleSet(ClassSelector(".",ClassName),Block("{",|};
        {|Declaration(PropertyName,":",ValueName),"}"))),CloseTag(StartCloseTag,TagName,EndTag)))|};
      ]
  in
  let region node =
    match Syntax_node.name node with
    | "SelfClosingTag" | "String" | "EntityReference" | "Interpolation"
    | "SingleExpression" | "Script" | "StyleSheet" -> true
    | _ -> false
  in
  assert (Tree.length tree = 162);
  check_shape tree (shape "VariableName");
  assert (
    collect tree region
    = [
        ("SelfClosingTag", 13, 70);
        ("SingleExpression", 27, 37);
        ("String", 33, 37);
        ("SingleExpression", 47, 54);
        ("SingleExpression", 62, 67);
        ("EntityReference", 70, 75);
        ("Interpolation", 76, 90);
        ("SingleExpression", 78, 88);
        ("Script", 111, 120);
        ("StyleSheet", 137, 154);
      ]);
  let language_data key pos = Editor_state.language_data_at state key pos in
  let open Language.Data in
  assert (
    language_data close_brackets 2
    = [ { brackets = [ "{"; "\"" ]; before = None; string_prefixes = [] } ]);
  let javascript_brackets =
    [
      {
        brackets = [ "("; "["; "{"; "'"; "\""; "`" ];
        before = None;
        string_prefixes = [];
      };
    ]
  in
  assert (language_data close_brackets 29 = javascript_brackets);
  assert (Editor_state.language_data_at state ~side:After close_brackets 54 = []);
  assert (language_data close_brackets 80 = javascript_brackets);
  let utf16 = Utf16.of_utf8 in
  assert (
    language_data comment_tokens 2
    = [
        {
          line = None;
          block = Some { opening = utf16 "<!--"; closing = utf16 "-->" };
        };
      ]);
  assert (
    language_data comment_tokens 29
    = [
        {
          line = Some (utf16 "//");
          block = Some { opening = utf16 "/*"; closing = utf16 "*/" };
        };
      ]);
  (match language_data Indent.indent_on_input_rule 2 with
  | [ indent ] ->
      assert (indent (utf16 "  </template>"));
      assert (not (indent (utf16 "  <template>")))
  | _ -> failwith "expected the HTML indentation trigger");
  assert (
    Fold.foldable state ~line_start:0 ~line_end:10
    = Some { Range.from = 10; to_ = 91 });
  assert (Indent.get_indentation_at state 11 = Some 2);
  assert (Indent.get_indentation_at state 91 = Some 0);
  let changes =
    Change_set.Edit
      { from = 79; to_ = Some 87; insert = Some (String (utf16 "next.name")) }
  in
  let edited =
    Editor_state.update state [ Transaction.spec ~changes () ]
    |> Transaction.state |> Language.syntax_tree
  in
  assert (Tree.length edited = 163);
  check_shape edited (shape {|MemberExpression(VariableName,".",PropertyName)|});
  assert (
    collect edited region
    = [
        ("SelfClosingTag", 13, 70);
        ("SingleExpression", 27, 37);
        ("String", 33, 37);
        ("SingleExpression", 47, 54);
        ("SingleExpression", 62, 67);
        ("EntityReference", 70, 75);
        ("Interpolation", 76, 91);
        ("SingleExpression", 78, 89);
        ("Script", 112, 121);
        ("StyleSheet", 138, 155);
      ])

let custom_html_base () =
  let module Html = Codemirror_ml_lang_html in
  let module Autocomplete = Codemirror_ml_autocomplete in
  let module Completion = Autocomplete.Completion in
  let utf16 = Utf16.of_utf8 in
  let nested =
    Language.Lr_language.language
      Codemirror_ml_lang_javascript.javascript_language
    |> Language.parser
  in
  let base =
    Html.configure_html ~auto_close_tags:false
      ~extra_tags:[ (utf16 "custom-widget", Html.tag_spec ()) ]
      ~nested_languages:[ { Lezer_html.tag = "demo"; attrs = None; parser = nested } ]
      ()
  in
  let base_support = Html.configured_support base in
  let base_language =
    Language.Lr_language.language (Html.configured_lr_language base)
  in
  assert (Language.Support.language base_support == base_language);
  let default = vue ~base:(Html.configure_html ~auto_close_tags:false ()) () in
  assert (
    Language.Support.language default == Language.Lr_language.language vue_language);
  let support = vue ~base () in
  let language = Language.Support.language support in
  assert (language != Language.Lr_language.language vue_language);
  assert (Language.data language == Language.data base_language);
  let state =
    create_editor support {|<demo title="{{x}}">let n = 1</demo>
<custom-wi|}
  in
  let tree = Language.syntax_tree state in
  assert (Editor_state.facet state Editor_view.input_handler = []);
  check_shape tree
    {|Document(Element(OpenTag(StartTag,TagName,Attribute(AttributeName,Is,AttributeValue),EndTag),Content(Text),CloseTag(StartCloseTag,TagName,EndTag)),Content(Text),Element(OpenTag(StartTag,TagName,⚠)))|};
  let node = Tree.resolve_inner ~side:Tree.Right tree 21 in
  assert ((Syntax_node.name node, Syntax_node.from node, Syntax_node.to_ node) = ("let", 20, 23));
  let pos = Tree.length tree in
  let context : (Editor_state.t, unit) Completion.context =
    {
      state;
      pos;
      activation = Implicit;
      view = None;
      aborted = (fun () -> false);
      on_abort = (fun ~on_doc_change:_ _ -> ());
    }
  in
  let host : (unit, unit) Autocomplete.Editor.host =
    { apply_snippet = (fun _ _ _ ~from:_ ~to_:_ -> assert false) }
  in
  match Autocomplete.Editor.sources_at state ~pos with
  | [ source ] -> (
      match source.run host context with
      | Immediate (Some result) ->
          assert (result.from = 38);
          let label = Utf16.to_code_units (utf16 "custom-widget") in
          let kind = Some (Utf16.to_code_units (utf16 "type")) in
          assert (
            List.exists
              (fun (option : (unit, unit) Completion.t) ->
                option.label = label && option.kind = kind)
              result.options)
      | _ -> failwith "expected synchronous custom HTML completion")
  | _ -> failwith "expected one HTML completion source"

let supplemental_cases =
  [
    ("Reference parser: Vue text, entities and interpolation spans", reference_content);
    ("Reference parser: Vue directives, attributes and script spans", reference_attributes);
    ("Editor API: Vue interpolation recovery across transactions", editor_recovery);
    ("Reference mixed editor: Vue template expressions and HTML nesting", mixed_template);
    ("Editor API: Vue preserves custom HTML parsing and completion", custom_html_base);
  ]

let () =
  List.iter
    (fun (name, run) ->
      try run () with exn -> failwith (name ^ ": " ^ Printexc.to_string exn))
    supplemental_cases
