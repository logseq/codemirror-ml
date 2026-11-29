(* The 26 registrations from @codemirror/lang-liquid 6.3.4 test/test-liquid.ts
   at 2afa0e21101505fdf5f433c14c5f757f90115179 (MIT, see the package LICENSE).
   Each snapshot comes from the pinned language parser after it passed the
   original Lezer testTree assertion. The snapshots retain punctuation and all
   named nodes, with the UTF-16 spans listed in preorder. *)

open Codemirror_ml_lang_liquid
open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common

module Completion_editor = Codemirror_ml_autocomplete.Editor
module Editor_view = Codemirror_ml_view.Editor_view

let upstream_cases =
  [
    ( "Liquid parsing Interpolation",
      ( {|One {{ page.title }}|},
        {|Template(Text,Interpolation("{{",MemberExpression(VariableName,".",PropertyName),"}}"))|},
        {|0:20 0:4 4:20 4:6 7:17 7:11 11:12 12:17 18:20|} ) );
    ( "Liquid parsing Filters",
      ( {|{{ "adam!" | capitalize | prepend: "Hello " | replace: "Hello ", "Hi " }}|},
        {|Template(Interpolation("{{",StringLiteral,Filter("|",FilterName),Filter("|",FilterName,":",StringLiteral),Filter("|",FilterName,":",StringLiteral,",",StringLiteral),"}}"))|},
        {|0:73 0:73 0:2 3:10 11:23 11:12 13:23 24:43 24:25 26:33 33:34 35:43 44:70 44:45 46:53 53:54 55:63 63:64 65:70 71:73|} ) );
    ( "Liquid parsing Unknown tag",
      ( {|{% blah 88 %}|},
        {|Template(Tag("{%",TagName,NumberLiteral,"%}"))|},
        {|0:13 0:13 0:2 3:7 8:10 11:13|} ) );
    ( "Liquid parsing Named filter arguments",
      ( {|{{ price | default: 2.99, allow_false: true }}|},
        {|Template(Interpolation("{{",VariableName,Filter("|",FilterName,":",NumberLiteral,",",NamedArgument(ParameterName,":",BooleanLiteral)),"}}"))|},
        {|0:46 0:46 0:2 3:8 9:43 9:10 11:18 18:19 20:24 24:25 26:43 26:37 37:38 39:43 44:46|} ) );
    ( "Liquid parsing Unknown tag arguments",
      ( {|{% blah 88, size: 2 %}|},
        {|Template(Tag("{%",TagName,NumberLiteral,",",NamedArgument(ParameterName,":",NumberLiteral),"%}"))|},
        {|0:22 0:22 0:2 3:7 8:10 10:11 12:19 12:16 16:17 18:19 20:22|} ) );
    ( "Liquid parsing Unknown block tag",
      ( {|{% blah 88 %}Hi{% endblah %}|},
        {|Template(Tag("{%",TagName,NumberLiteral,"%}"),Text,EndTag("{%",TagName,"%}"))|},
        {|0:28 0:13 0:2 3:7 8:10 11:13 13:15 15:28 15:17 18:25 26:28|} ) );
    ( "Liquid parsing If",
      ( {|{% if customer.name == "kevin" %}
  Hey Kevin!
{% elsif customer.name != "anonymous" %}
  Hey you!
{% else %}
  Hi Stranger!
{% endif %}|},
        {|Template(IfDirective(Tag("{%",if,BinaryExpression(MemberExpression(VariableName,".",PropertyName),CompareOp,StringLiteral),"%}"),Text,Tag("{%",elsif,BinaryExpression(MemberExpression(VariableName,".",PropertyName),CompareOp,StringLiteral),"%}"),Text,Tag("{%",else,"%}"),Text,EndTag("{%",endif,"%}")))|},
        {|0:136 0:136 0:33 0:2 3:5 6:30 6:19 6:14 14:15 15:19 20:22 23:30 31:33 33:47 47:87 47:49 50:55 56:84 56:69 56:64 64:65 65:69 70:72 73:84 85:87 87:99 99:109 99:101 102:106 107:109 109:125 125:136 125:127 128:133 134:136|} ) );
    ( "Liquid parsing Operators",
      ( {|{% if x < 10 and y >= z or a contains b %}{% endif %}|},
        {|Template(IfDirective(Tag("{%",if,BinaryExpression(BinaryExpression(VariableName,CompareOp,NumberLiteral),LogicOp,BinaryExpression(BinaryExpression(VariableName,CompareOp,VariableName),LogicOp,BinaryExpression(VariableName,contains,VariableName))),"%}"),EndTag("{%",endif,"%}")))|},
        {|0:53 0:53 0:42 0:2 3:5 6:39 6:12 6:7 8:9 10:12 13:16 17:39 17:23 17:18 19:21 22:23 24:26 27:39 27:28 29:37 38:39 40:42 42:53 42:44 45:50 51:53|} ) );
    ( "Liquid parsing Booleans",
      ( {|{% if true or false == empty %}{% endif %}|},
        {|Template(IfDirective(Tag("{%",if,BinaryExpression(BooleanLiteral,LogicOp,BinaryExpression(BooleanLiteral,CompareOp,empty)),"%}"),EndTag("{%",endif,"%}")))|},
        {|0:42 0:42 0:31 0:2 3:5 6:28 6:10 11:13 14:28 14:19 20:22 23:28 29:31 31:42 31:33 34:39 40:42|} ) );
    ( "Liquid parsing Whitespace control",
      ( {|{%- echo 22 -%}|},
        {|Template(Tag("{%",echo,NumberLiteral,"%}"))|},
        {|0:15 0:15 0:3 4:8 9:11 12:15|} ) );
    ( "Liquid parsing Case",
      ( {|{% case handle %}
  {% when "cake" %}
     This is a cake
  {% when "cookie", "biscuit" %}
     This is a cookie
  {% else %}
     This is not a cake nor a cookie
{% endcase %}|},
        {|Template(CaseDirective(Tag("{%",case,VariableName,"%}"),Text,Tag("{%",when,StringLiteral,"%}"),Text,Tag("{%",when,StringLiteral,",",StringLiteral,"%}"),Text,Tag("{%",else,"%}"),Text,EndTag("{%",endcase,"%}")))|},
        {|0:176 0:176 0:17 0:2 3:7 8:14 15:17 17:20 20:37 20:22 23:27 28:34 35:37 37:60 60:90 60:62 63:67 68:76 76:77 78:87 88:90 90:115 115:125 115:117 118:122 123:125 125:163 163:176 163:165 166:173 174:176|} ) );
    ( "Liquid parsing For",
      ( {|{% for item in array limit: 3 offset: continue %}
  {{ item }}
  {% break %}
  {% continue %}
{% endfor %}|},
        {|Template(ForDirective(Tag("{%",for,VariableName,in,VariableName,Parameter(ParameterName,":",NumberLiteral),Parameter(ParameterName,":",continue),"%}"),Text,Interpolation("{{",VariableName,"}}"),Text,Tag("{%",break,"%}"),Text,Tag("{%",continue,"%}"),Text,EndTag("{%",endfor,"%}")))|},
        {|0:106 0:106 0:49 0:2 3:6 7:11 12:14 15:20 21:29 21:26 26:27 28:29 30:46 30:36 36:37 38:46 47:49 49:52 52:62 52:54 55:59 60:62 62:65 65:76 65:67 68:73 74:76 76:79 79:93 79:81 82:90 91:93 93:94 94:106 94:96 97:103 104:106|} ) );
    ( "Liquid parsing Range",
      ( {|{% assign range = (1..num) %}|},
        {|Template(Tag("{%",assign,AssignmentExpression(VariableName,AssignOp,RangeExpression("(",NumberLiteral,"..",VariableName,")")),"%}"))|},
        {|0:29 0:29 0:2 3:9 10:26 10:15 16:17 18:26 18:19 19:20 20:22 22:25 25:26 27:29|} ) );
    ( "Liquid parsing Cycle",
      ( {|{% cycle "one", "two", "three" %}
{% cycle "first": "one", "two", "three" %}|},
        {|Template(Tag("{%",cycle,StringLiteral,",",StringLiteral,",",StringLiteral,"%}"),Text,Tag("{%",cycle,StringLiteral,":",StringLiteral,",",StringLiteral,",",StringLiteral,"%}"))|},
        {|0:76 0:33 0:2 3:8 9:14 14:15 16:21 21:22 23:30 31:33 33:34 34:76 34:36 37:42 43:50 50:51 52:57 57:58 59:64 64:65 66:73 74:76|} ) );
    ( "Liquid parsing Tablerow",
      ( {|{% tablerow product in collection.products cols:2 offset:3 %}
  {{ product.title }}
{% endtablerow %}|},
        {|Template(TableDirective(Tag("{%",tablerow,VariableName,in,MemberExpression(VariableName,".",PropertyName),Parameter(ParameterName,":",NumberLiteral),Parameter(ParameterName,":",NumberLiteral),"%}"),Text,Interpolation("{{",MemberExpression(VariableName,".",PropertyName),"}}"),Text,EndTag("{%",endtablerow,"%}")))|},
        {|0:101 0:101 0:61 0:2 3:11 12:19 20:22 23:42 23:33 33:34 34:42 43:49 43:47 47:48 48:49 50:58 50:56 56:57 57:58 59:61 61:64 64:83 64:66 67:80 67:74 74:75 75:80 81:83 83:84 84:101 84:86 87:98 99:101|} ) );
    ( "Liquid parsing Comment",
      ( {|{% comment %}
{% assign verb = "converted" %}
{% endcomment %}|},
        {|Template(Comment(Tag("{%",comment,"%}"),CommentText,EndTag("{%",endcomment,"%}")))|},
        {|0:62 0:62 0:13 0:2 3:10 11:13 13:46 46:62 46:48 49:59 60:62|} ) );
    ( "Liquid parsing Inline comment",
      ( {|{%
  ###############################
  # This is a comment
  # across multiple lines
  ###############################
%}
{% # What?
  if true %}100{%
 # No?
endif
 # Ok
%}|},
        {|Template(Tag("{%",InlineComment,InlineComment,InlineComment,InlineComment,"%}"),Text,IfDirective(Tag("{%",InlineComment,if,BooleanLiteral,"%}"),Text,EndTag("{%",InlineComment,endif,InlineComment,"%}")))|},
        {|0:172 0:121 0:2 5:36 39:58 61:84 87:118 119:121 121:122 122:172 122:145 122:124 125:132 135:137 138:142 143:145 145:148 148:172 148:150 152:157 158:163 165:169 170:172|} ) );
    ( "Liquid parsing Raw",
      ( {|{% raw %}
In Handlebars, {{ this }} will be HTML-escaped, but {{{ that }}} will not.
{% endraw %}|},
        {|Template(RawDirective(Tag("{%",raw,"%}"),RawText,EndTag("{%",endraw,"%}")))|},
        {|0:97 0:97 0:9 0:2 3:6 7:9 9:85 85:97 85:87 88:94 95:97|} ) );
    ( "Liquid parsing Render",
      ( {|{% render "name", my_variable: my_variable, my_other_variable: "oranges" %}
{% render "product" with featured_product as product %}|},
        {|Template(Tag("{%",render,StringLiteral,RenderParameter(",",VariableName,":",VariableName),RenderParameter(",",VariableName,":",StringLiteral),"%}"),Text,Tag("{%",render,StringLiteral,RenderParameter(with,VariableName,as,VariableName),"%}"))|},
        {|0:131 0:75 0:2 3:9 10:16 16:42 16:17 18:29 29:30 31:42 42:72 42:43 44:61 61:62 63:72 73:75 75:76 76:131 76:78 79:85 86:95 96:128 96:100 101:117 118:120 121:128 129:131|} ) );
    ( "Liquid parsing Liquid",
      ( {|{% liquid
case section.blocks-a.size
when 1
  assign column_size = ''
  render "footer.liquid" with "dark"
when 2
  assign column_size = 'one-half'
when 3
  assign column_size = 'one-third'
else
  assign column_size = 'one-quarter'
endcase %}|},
        {|Template(Tag("{%",liquid,CaseDirective(Tag(case,MemberExpression(MemberExpression(VariableName,".",PropertyName),".",PropertyName)),Tag(when,NumberLiteral),Tag(assign,AssignmentExpression(VariableName,AssignOp,StringLiteral)),Tag(render,StringLiteral,RenderParameter(with,StringLiteral)),Tag(when,NumberLiteral),Tag(assign,AssignmentExpression(VariableName,AssignOp,StringLiteral)),Tag(when,NumberLiteral),Tag(assign,AssignmentExpression(VariableName,AssignOp,StringLiteral)),Tag(else),Tag(assign,AssignmentExpression(VariableName,AssignOp,StringLiteral)),EndTag(endcase)),"%}"))|},
        {|0:242 0:242 0:2 3:9 10:239 10:36 10:14 15:36 15:31 15:22 22:23 23:31 31:32 32:36 37:43 37:41 42:43 46:69 46:52 53:69 53:64 65:66 67:69 72:106 72:78 79:94 95:106 95:99 100:106 107:113 107:111 112:113 116:147 116:122 123:147 123:134 135:136 137:147 148:154 148:152 153:154 157:189 157:163 164:189 164:175 176:177 178:189 190:194 190:194 197:231 197:203 204:231 204:215 216:217 218:231 232:239 232:239 240:242|} ) );
    ( "Liquid parsing Assign with filter",
      ( {|{% assign zeroFillSize = zeroFill | size %}|},
        {|Template(Tag("{%",assign,AssignmentExpression(VariableName,AssignOp,VariableName),Filter("|",FilterName),"%}"))|},
        {|0:43 0:43 0:2 3:9 10:33 10:22 23:24 25:33 34:40 34:35 36:40 41:43|} ) );
    ( "Liquid parsing Keyword as variable in interpolation",
      ( {|{{ case.id }}|},
        {|Template(Interpolation("{{",MemberExpression(VariableName,".",PropertyName),"}}"))|},
        {|0:13 0:13 0:2 3:10 3:7 7:8 8:10 11:13|} ) );
    ( "Liquid parsing Keyword as variable in tag",
      ( {|{% if case.id == "x" %}{% endif %}|},
        {|Template(IfDirective(Tag("{%",if,BinaryExpression(MemberExpression(VariableName,".",PropertyName),CompareOp,StringLiteral),"%}"),EndTag("{%",endif,"%}")))|},
        {|0:34 0:34 0:23 0:2 3:5 6:20 6:13 6:10 10:11 11:13 14:16 17:20 21:23 23:34 23:25 26:31 32:34|} ) );
    ( "Liquid parsing Keyword as variable in liquid tag",
      ( {|{% liquid
echo case.id %}|},
        {|Template(Tag("{%",liquid,Tag(echo,MemberExpression(VariableName,".",PropertyName)),"%}"))|},
        {|0:25 0:25 0:2 3:9 10:22 10:14 15:22 15:19 19:20 20:22 23:25|} ) );
    ( "Liquid parsing Multiple keywords as variables",
      ( {|{{ for.x }} {{ assign.y }} {{ render.z }}|},
        {|Template(Interpolation("{{",MemberExpression(VariableName,".",PropertyName),"}}"),Text,Interpolation("{{",MemberExpression(VariableName,".",PropertyName),"}}"),Text,Interpolation("{{",MemberExpression(VariableName,".",PropertyName),"}}"))|},
        {|0:41 0:11 0:2 3:8 3:6 6:7 7:8 9:11 11:12 12:26 12:14 15:23 15:21 21:22 22:23 24:26 26:27 27:41 27:29 30:38 30:36 36:37 37:38 39:41|} ) );
    ( "Liquid parsing Whitespace-trimming end comment",
      ( {|{%- comment -%} ... {%- endcomment -%} {{ a }}|},
        {|Template(Comment(Tag("{%",comment,"%}"),CommentText,EndTag("{%",endcomment,"%}")),Text,Interpolation("{{",VariableName,"}}"))|},
        {|0:46 0:38 0:15 0:3 4:11 12:15 15:20 20:38 20:23 24:34 35:38 38:39 39:46 39:41 42:43 44:46|} ) );
  ]

let assert_snapshot expected_tree expected_spans tree =
  let spans = Buffer.create 128 in
  Tree.iterate tree ~enter:(fun cursor ->
      if Buffer.length spans > 0 then Buffer.add_char spans ' ';
      Printf.bprintf spans "%d:%d" (Tree_cursor.from cursor) (Tree_cursor.to_ cursor);
      true);
  let actual_tree = Tree.to_string tree in
  let actual_spans = Buffer.contents spans in
  if expected_tree <> actual_tree || expected_spans <> actual_spans then
    failwith
      (Printf.sprintf "Expected tree %s\nActual tree   %s\nExpected spans %s\nActual spans   %s"
         expected_tree actual_tree expected_spans actual_spans)

let parse doc =
  let parser = Language.Lr_language.parser liquid_language in
  Lezer_lr.Parse.parse parser (Input.of_text (Utf16.of_utf8 doc))

let state_for
    ?(extension = Language.Support.extension (liquid ()))
    doc =
  Editor_state.create
    ~doc:(Change_set.String (Utf16.of_utf8 doc))
    ~extensions:(Extension.group
        [ extension; Facet.of_ Language.parse_clock (fun () -> 0.) ])
    ()

let incremental_recovery () =
  let state = state_for {|💡
{% raw %}<b>{{ untouched }}</b>{% endraw %}
{{ page.title | escape }}
{% if a %}😀{% endif %}|} in
  assert_snapshot
    {|Template(Text,RawDirective(Tag("{%",raw,"%}"),RawText,EndTag("{%",endraw,"%}")),Text,Interpolation("{{",MemberExpression(VariableName,".",PropertyName),Filter("|",FilterName),"}}"),Text,IfDirective(Tag("{%",if,VariableName,"%}"),Text,EndTag("{%",endif,"%}")))|}
    {|0:96 0:3 3:46 3:12 3:5 6:9 10:12 12:34 34:46 34:36 37:43 44:46 46:47 47:72 47:49 50:60 50:54 54:55 55:60 61:69 61:62 63:69 70:72 72:73 73:96 73:83 73:75 76:78 79:80 81:83 83:85 85:96 85:87 88:93 94:96|}
    (Language.syntax_tree state);
  let changes = Change_set.Edit { from = 55; to_ = Some 60; insert = None } in
  let updated = Editor_state.update state [ Transaction.spec ~changes () ] |> Transaction.state in
  assert_snapshot
    {|Template(Text,RawDirective(Tag("{%",raw,"%}"),RawText,EndTag("{%",endraw,"%}")),Text,Interpolation("{{",MemberExpression(VariableName,".",⚠),Filter("|",FilterName),"}}"),Text,IfDirective(Tag("{%",if,VariableName,"%}"),Text,EndTag("{%",endif,"%}")))|}
    {|0:91 0:3 3:46 3:12 3:5 6:9 10:12 12:34 34:46 34:36 37:43 44:46 46:47 47:67 47:49 50:56 50:54 54:55 56:56 56:64 56:57 58:64 65:67 67:68 68:91 68:78 68:70 71:73 74:75 76:78 78:80 80:91 80:82 83:88 89:91|}
    (Language.syntax_tree updated)

let editor_properties () =
  let state = state_for {|  {%- if a %}
  hi
  {%- elsif b %}
  bye
  {% endif %}|} in
  let line n = Text.line_bounds (Editor_state.doc state) n in
  let indentation n = Indent.get_indentation_at state (line n).from in
  assert (List.map indentation [ 1; 2; 3; 4; 5 ] = [ Some 0; Some 4; Some 2; Some 4; Some 2 ]);
  assert (Fold.foldable state ~line_start:(line 1).from ~line_end:(line 1).to_
          = Some { Range.from = 13; to_ = 44 });
  let pos = 10 in
  let comment_tokens = Editor_state.language_data_at state Language.Data.comment_tokens pos in
  assert (comment_tokens = [ { Language.Data.line = Some (Utf16.of_utf8 "#"); block = None } ]);
  let triggers = Editor_state.language_data_at state Indent.indent_on_input_rule pos in
  match triggers with
  | [ trigger ] ->
      assert (trigger (Utf16.of_utf8 " {%- elsif"));
      assert (not (trigger (Utf16.of_utf8 "  {% endcase")))
  | _ -> failwith "Missing Liquid indent-on-input rule"


let mixed_with_base () =
  let base = Codemirror_ml_lang_json.json () in
  let support = liquid ~base () in
  let extension = Language.Support.extension support in
  let state =
    state_for ~extension
      {|{"x": {% raw %}"💡"{% endraw %}, "y": {{ value }} 3}{% comment %}ignored{% endcomment %}|}
  in
  let tree = Language.syntax_tree state in
  assert_snapshot
    {|Template(Text,RawDirective(Tag("{%",raw,"%}"),RawText,EndTag("{%",endraw,"%}")),Text,Interpolation("{{",VariableName,"}}"),Text,Comment(Tag("{%",comment,"%}"),CommentText,EndTag("{%",endcomment,"%}")))|}
    {|0:88 0:6 6:31 6:15 6:8 9:12 13:15 15:19 19:31 19:21 22:28 29:31 31:38 38:49 38:40 41:46 47:49 49:52 52:88 52:65 52:54 55:62 63:65 65:72 72:88 72:74 75:85 86:88|}
    tree;
  let mount =
    match Tree.prop tree Tree.mounted with
    | Some mount -> mount
    | None -> failwith "Missing the base language overlay"
  in
  assert_snapshot
    {|JsonText(Object("{",Property(PropertyName,":",String),",",Property(PropertyName,":",Number),"}"))|}
    {|0:52 0:52 0:1 1:31 1:4 4:5 15:31 31:32 33:51 33:36 36:37 50:51 51:52|}
    mount.tree;
  assert
    (mount.overlay
    = Some [ { Range.from = 0; to_ = 6 }; { Range.from = 15; to_ = 19 };
             { Range.from = 31; to_ = 38 }; { Range.from = 49; to_ = 52 } ]);
  assert (Syntax_node.name (Tree.resolve_inner tree 16) = "String");
  let close_brackets pos =
    Editor_state.language_data_at state Language.Data.close_brackets pos
    |> List.map (fun data -> data.Language.Data.brackets)
  in
  assert (close_brackets 16 = [ [ "{" ]; [ "["; "{"; "\"" ] ]);
  assert (close_brackets 42 = []);
  assert (Completion_editor.sources_at state ~pos:16 = []);
  assert (List.length (Completion_editor.sources_at state ~pos:42) = 1)

let default_html_overlay () =
  let support = liquid () in
  assert (Language.Support.language support == Language.Lr_language.language liquid_language);
  let state = state_for {|<p>💡{{ page.title }}</p>{% raw %}<b>{{ untouched }}</b>{% endraw %}{% comment %}<i>skip</i>{% endcomment %}|} in
  let tree = Language.syntax_tree state in
  assert_snapshot
    {|Template(Text,Interpolation("{{",MemberExpression(VariableName,".",PropertyName),"}}"),Text,RawDirective(Tag("{%",raw,"%}"),RawText,EndTag("{%",endraw,"%}")),Comment(Tag("{%",comment,"%}"),CommentText,EndTag("{%",endcomment,"%}")))|}
    {|0:108 0:5 5:21 5:7 8:18 8:12 12:13 13:18 19:21 21:25 25:68 25:34 25:27 28:31 32:34 34:56 56:68 56:58 59:65 66:68 68:108 68:81 68:70 71:78 79:81 81:92 92:108 92:94 95:105 106:108|}
    tree;
  let mount = Option.get (Tree.prop tree Tree.mounted) in
  assert_snapshot
    {|Document(Element(OpenTag(StartTag,TagName,EndTag),Text,CloseTag(StartCloseTag,TagName,EndTag)),Element(OpenTag(StartTag,TagName,EndTag),Text,CloseTag(StartCloseTag,TagName,EndTag)))|}
    {|0:56 0:25 0:3 0:1 1:2 2:3 3:21 21:25 21:23 23:24 24:25 34:56 34:37 34:35 35:36 36:37 37:52 52:56 52:54 54:55 55:56|}
    mount.tree;
  assert
    (mount.overlay
    = Some [ { Range.from = 0; to_ = 5 }; { Range.from = 21; to_ = 25 };
             { Range.from = 34; to_ = 56 } ]);
  assert (Syntax_node.name (Tree.resolve_inner tree 10) = "VariableName");
  assert (Syntax_node.name (Tree.resolve_inner tree 45) = "Text");
  assert (Syntax_node.name (Tree.resolve_inner tree 88) = "CommentText")

let highlights () =
  let open Codemirror_ml_lezer_highlight.Highlight in
  let open Tags in
  let highlighter =
    Highlighter.of_tags
      [
        ([ brace ], "brace");
        ([ deref_operator ], "deref");
        ([ punctuation ], "punctuation");
        ([ variable_name ], "variable");
        ([ function_ variable_name ], "function");
        ([ property_name ], "property");
      ]
  in
  let actual = ref [] in
  highlight_tree (parse "{{ page.title | escape }}") [ highlighter ]
    ~put_style:(fun from to_ cls -> actual := (from, to_, cls) :: !actual);
  assert
    (List.rev !actual
    = [ (0, 2, "brace"); (3, 7, "variable"); (7, 8, "deref");
        (8, 13, "property"); (14, 15, "punctuation");
        (16, 22, "function"); (23, 25, "brace") ])

let completions () =
  let open Complete.Completion in
  let text word = Utf16.to_code_units (Utf16.of_utf8 word) in
  let config () =
    {
      Complete.default_config with
      filters = [ make (text "external") ];
      properties =
        Some (fun path _ _ ->
            let label = List.map Utf16.to_utf8 path |> String.concat "/" in
            [ make (text label) ]);
    }
  in
  let completion = { for_host = (fun _ -> config ()) } in
  let extension = Language.Support.extension (liquid ~completion ()) in
  let host = { Completion_editor.apply_snippet = (fun _ _ _ ~from:_ ~to_:_ -> assert false) } in
  let check (doc, pos, activation, from, labels) =
    let state = state_for ~extension doc in
    let context =
      { state; pos; activation; view = None; aborted = (fun () -> false);
        on_abort = (fun ~on_doc_change:_ _ -> ()) }
    in
    let source =
      match Completion_editor.sources_at state ~pos with
      | [ source ] -> source.run host
      | _ -> failwith ("Unexpected completion sources for " ^ doc)
    in
    match source context with
    | Immediate (Some result) ->
        assert (result.from = from);
        assert (List.map (fun option -> option.label) result.options = List.map text labels);
        let valid_for = Option.get result.valid_for in
        assert (valid_for (text "é_1") ~from ~to_:pos state);
        assert (not (valid_for (text "a-b") ~from ~to_:pos state))
    | _ -> failwith ("No Liquid completions for " ^ doc)
  in
  List.iter check
  [
    ( {|{{ user['address'].street. }}|}, 26, Implicit, 26,
      [ "user/address/street" ] );
    ( {|{{ user[lookup].street. }}|}, 23, Implicit, 23,
      [ "user/[]/street" ] );
    ( {|{{ forloop.i }}|}, 12, Implicit, 11,
      [ "first"; "index"; "index0"; "last"; "length"; "rindex" ] );
    ( {|{{ 2 | }}|}, 7, Explicit, 7,
      [ "external"; "abs"; "append"; "at_least"; "at_most"; "capitalize"; "ceil"; "compact"; "concat"; "date"; "default"; "divided_by"; "downcase"; "escape"; "escape_once"; "first"; "floor"; "join"; "last"; "lstrip"; "map"; "minus"; "modulo"; "newline_to_br"; "plus"; "prepend"; "remove"; "remove_first"; "replace"; "replace_first"; "reverse"; "round"; "rstrip"; "size"; "slice"; "sort"; "sort_natural"; "split"; "strip"; "strip_html"; "strip_newlines"; "sum"; "times"; "truncate"; "truncatewords"; "uniq"; "upcase"; "url_decode"; "url_encode"; "where" ] );
    ( {|{% %}|}, 3, Explicit, 3,
      [ "cycle"; "comment"; "endcomment"; "raw"; "endraw"; "echo"; "increment"; "decrement"; "liquid"; "if"; "elsif"; "else"; "endif"; "unless"; "endunless"; "case"; "endcase"; "for"; "endfor"; "tablerow"; "endtablerow"; "break"; "continue"; "assign"; "capture"; "endcapture"; "render"; "include" ] );
  ]

let percent_input () =
  let state =
    Editor_state.create ~doc:(Change_set.String (Utf16.of_utf8 "{} abc"))
      ~selection:(Editor_selection.create
                    [ Selection_range.cursor 1; Selection_range.range ~anchor:3 6 ])
      ~extensions:(Extension.group
          [ Facet.of_ Editor_state.allow_multiple_selections true;
            Language.Support.extension (liquid ()) ])
      ()
  in
  let percent = Utf16.of_utf8 "%" in
  assert (Complete.close_percent_brace state ~from:2 ~to_:2 percent = None);
  assert (Complete.close_percent_brace state ~from:1 ~to_:2 percent = None);
  let tr = Option.get (Complete.close_percent_brace state ~from:1 ~to_:1 percent) in
  assert (Utf16.to_utf8 (Text.to_string (Transaction.new_doc tr)) = "{%%} %%");
  let ranges = Editor_selection.ranges (Transaction.new_selection tr) in
  assert (List.map Selection_range.head ranges = [ 2; 6 ]);
  assert (Transaction.scroll_into_view tr);
  assert (Transaction.is_user_event tr "input.type");
  let view = Editor_view.create ~state () in
  let edit =
    { Codemirror_ml_view.Domchange.replaced = { from_ = 1; to_ = 1 };
      inserted = Text.of_lines [ percent ] }
  in
  assert (Editor_view.apply_input_edit view ~new_main:None ~composition_span_after:None edit
          = Editor_view.Handled);
  let applied = Editor_view.state view in
  assert (Utf16.to_utf8 (Text.to_string (Editor_state.doc applied)) = "{%%} %%");
  assert (List.map Selection_range.head (Editor_selection.ranges (Editor_state.selection applied))
          = [ 2; 6 ]);
  assert (Editor_view.destroy view = Ok ())

let supplemental_cases =
  [
    ("UTF-16 spans and recovery after deleting a member name", incremental_recovery);
    ("Editor indentation, folding, and language data", editor_properties);
    ("Mixed parsing and metadata with a configurable base", mixed_with_base);
    ("Default HTML overlay across text, raw text, and comment boundaries", default_html_overlay);
    ("Highlight ranges in a filter expression", highlights);
    ("Liquid completion contexts and options", completions);
    ("Percent input across multiple selections", percent_input);
  ]

let run name run_case =
  try run_case () with exn -> failwith (name ^ ": " ^ Printexc.to_string exn)

let () =
  List.iter
    (fun (name, (doc, tree, spans)) ->
      run name (fun () -> assert_snapshot tree spans (parse doc)))
    upstream_cases;
  List.iter (fun (name, run_case) -> run name run_case) supplemental_cases
