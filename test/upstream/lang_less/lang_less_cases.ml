(* Port of @codemirror/lang-less test/test-parse-error.ts at
   a07c8335e6094ec8ebf297c37d27f1fdbfacfc9c.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_lang_less
open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common

let parser = Language.Lr_language.parser less_language
let strict = Lezer_lr.Parse.configure ~strict:true parser

let parse_strict doc =
  ignore (Lezer_lr.Parse.parse strict (Input.of_text (Input.Text.of_utf8 doc)))

let test_parse_error_cases =
  [
    ( "Less parsing // Variables",
      fun () ->
        parse_strict
          {|// Variables
@link-color:        #428bca; // sea blue
@link-color-hover:  darken(@link-color, 10%);

// Usage
a,
.link {
  color: @link-color;
}
a:hover {
  color: @link-color-hover;
}
.widget {
  color: #fff;
  background: @link-color;
}|} );
    ( "Less parsing @property: color;",
      fun () ->
        parse_strict
          {|@property: color;

.widget {
  @{property}: #0ee;
  background-@{property}: #999;
}|} );
    ( "Less parsing @primary:  green;",
      fun () ->
        parse_strict
          {|@primary:  green;
@secondary: blue;

.section {
  @color: primary;

  .element {
    color: @@color;
  }
}|} );
    ( "Less parsing // Properties as variables",
      fun () ->
        parse_strict
          {|// Properties as variables
.widget {
  color: #efefef;
  background-color: $color;
}
|} );
    ( "Less parsing // Parent selector join",
      fun () ->
        parse_strict
          {|// Parent selector join
.button {
  &-ok {
    background-image: url("ok.png");
  }
}|} );
    ( "Less parsing .a:extend(.b) {}",
      fun () ->
        parse_strict
          {|.a:extend(.b) {}

// the above block does the same thing as the below block
.a {
  &:extend(.b);
}|} );
    ( "Less parsing pre:hover,",
      fun () ->
        parse_strict
          {|pre:hover,
.some-class {
  &:extend(div pre);
}|} );
    ( "Less parsing :nth-child(1n+3) {",
      fun () ->
        parse_strict
          {|:nth-child(1n+3) {
  color: blue;
}
.child:extend(:nth-child(n+3)) {}|} );
    ( "Less parsing // Merge",
      fun () ->
        parse_strict
          {|// Merge
.mixin() {
  box-shadow+: inset 0 0 10px #555;
}
.myclass {
  .mixin();
  box-shadow+_: 0 0 20px black;
}|} );
    ( "Less parsing // Guarded namespace",
      fun () ->
        parse_strict
          {|// Guarded namespace
#namespace when (@mode = huge) {
  .mixin() { /* */ }
}

#namespace {
  .mixin() when (@mode = huge) { /* */ }
}|} );
    ( "Less parsing .foo (@bg: #f5f5f5; @color: #900) {",
      fun () ->
        parse_strict
          {|.foo (@bg: #f5f5f5; @color: #900) {
  background: @bg;
  color: @color;
}
.unimportant {
  .foo();
}
.important {
  .foo() !important;
}|} );
    ( "Less parsing // Named parameters",
      fun () ->
        parse_strict
          {|// Named parameters
.mixin(@color: black; @margin: 10px; @padding: 20px) {
  color: @color;
  margin: @margin;
  padding: @padding;
}
.class1 {
  .mixin(@margin: 20px; @color: #33acfe);
}
.class2 {
  .mixin(#efca44; @padding: 40px);
}|} );
    ( "Less parsing .mixin(...) {}",
      fun () ->
        parse_strict
          {|.mixin(...) {}
.mixin() {}
.mixin(@a: 1) {}
.mixin(@a: 1, ...) {}
.mixin(@a, ...) {}
.mixin(@b...) {}|} );
    ( "Less parsing // Mixin guards",
      fun () ->
        parse_strict
          {|// Mixin guards
.mixin(@a) when (lightness(@a) >= 50%) {
  background-color: black;
}
.mixin(@a) when (lightness(@a) < 50%) {
  background-color: white;
}
.mixin(@a) {
  color: @a;
}|} );
    ( "Less parsing // Logic ops",
      fun () ->
        parse_strict
          {|// Logic ops
.mixin(@a) when (isnumber(@a)) and not (@a > 0) { }|} );
    ( "Less parsing // Aliasing",
      fun () ->
        parse_strict
          {|// Aliasing
#theme.dark.navbar {
  .colors(light) {
    primary: purple;
  }
  .colors(dark) {
    primary: black;
    secondary: grey;
  }
}

.navbar {
  @colors: #theme.dark.navbar.colors(dark);
  background: @colors[primary];
  border: 1px solid @colors[secondary];
}|} );
    ( "Less parsing // Variable calls",
      fun () ->
        parse_strict
          {|// Variable calls
#library() {
  .colors() {
    background: green;
  }
}
.box {
  @alias: #library.colors();
  @alias();
}|} );
    ( "Less parsing // declare detached ruleset",
      fun () ->
        parse_strict
          ({|// declare detached ruleset
@detached-ruleset: { background: red; }; // semi-colon is optional in 3.5.0+

// use detached ruleset
.top {
    @detached-ruleset();|} ^ " \n}") );
    ( "Less parsing @import (less) \"foo.css\";",
      fun () ->
        parse_strict
          {|@import (less) "foo.css";|} );
    ( "Less parsing @plugin \"my-plugin\";",
      fun () ->
        parse_strict
          {|@plugin "my-plugin";|} );
    ( "Less parsing // Detached without semi",
      fun () ->
        parse_strict
          {|// Detached without semi
@name: { font-face: sad; }
div { line-height: 2 }
|} );
  ]

let doc =
  {|// 💡
.a .b {
  width:
    calc(10px + 3%);
  content: ~"💡";
}|}

let language = Language.Lr_language.language less_language

let create_state ?(doc = doc) ?(extension = Extension.empty) () =
  Editor_state.create ~doc:(Change_set.String (Utf16.of_utf8 doc))
    ~extensions:
      (Extension.group
         [
           Language.Support.extension (less ());
           Facet.of_ Language.parse_clock (fun () -> 0.);
           extension;
         ])
    ()

let check_tree expected_shape expected_spans tree =
  let actual = Tree.to_string tree in
  if actual <> expected_shape then
    failwith (Printf.sprintf "expected tree %s\nactual tree %s" expected_shape actual);
  let spans = ref [] in
  Tree.iterate tree ~enter:(fun node ->
      spans :=
        (Tree_cursor.name node, Tree_cursor.from node, Tree_cursor.to_ node)
        :: !spans;
      true);
  assert (List.rev !spans = expected_spans)

(* Pinned reference values from @codemirror/lang-less 6.0.2 with @lezer/lr 1.4.13. *)
let reference_parse () =
  let state = create_state () in
  check_tree
    {|StyleSheet(LineComment,RuleSet(DescendantSelector(ClassSelector(ClassName),ClassSelector(ClassName)),Block("{",Declaration(PropertyName,":",CallExpression(ValueName,ArgList("(",BinaryExpression(NumberLiteral(Unit),BinOp,NumberLiteral(Unit)),")"))),";",Declaration(PropertyName,":",Escape),";","}")))|}
    [
      ("StyleSheet", 0, 63);
      ("LineComment", 0, 5);
      ("RuleSet", 6, 63);
      ("DescendantSelector", 6, 11);
      ("ClassSelector", 6, 8);
      ("ClassName", 7, 8);
      ("ClassSelector", 9, 11);
      ("ClassName", 10, 11);
      ("Block", 12, 63);
      ("{", 12, 13);
      ("Declaration", 16, 42);
      ("PropertyName", 16, 21);
      (":", 21, 22);
      ("CallExpression", 27, 42);
      ("ValueName", 27, 31);
      ("ArgList", 31, 42);
      ("(", 31, 32);
      ("BinaryExpression", 32, 41);
      ("NumberLiteral", 32, 36);
      ("Unit", 34, 36);
      ("BinOp", 37, 38);
      ("NumberLiteral", 39, 41);
      ("Unit", 40, 41);
      (")", 41, 42);
      (";", 42, 43);
      ("Declaration", 46, 60);
      ("PropertyName", 46, 53);
      (":", 53, 54);
      ("Escape", 55, 60);
      (";", 60, 61);
      ("}", 62, 63);
    ]
    (Language.syntax_tree state)

let reference_edit_recovery () =
  let state = create_state () in
  let changes = Change_set.Edit { from = 41; to_ = Some 42; insert = None } in
  let updated =
    Editor_state.update state [ Transaction.spec ~changes () ]
    |> Transaction.state
  in
  check_tree
    {|StyleSheet(LineComment,RuleSet(DescendantSelector(ClassSelector(ClassName),ClassSelector(ClassName)),Block("{",Declaration(PropertyName,":",CallExpression(ValueName,ArgList("(",BinaryExpression(NumberLiteral(Unit),BinOp,NumberLiteral(Unit)),⚠))),";",Declaration(PropertyName,":",Escape),";","}")))|}
    [
      ("StyleSheet", 0, 62);
      ("LineComment", 0, 5);
      ("RuleSet", 6, 62);
      ("DescendantSelector", 6, 11);
      ("ClassSelector", 6, 8);
      ("ClassName", 7, 8);
      ("ClassSelector", 9, 11);
      ("ClassName", 10, 11);
      ("Block", 12, 62);
      ("{", 12, 13);
      ("Declaration", 16, 41);
      ("PropertyName", 16, 21);
      (":", 21, 22);
      ("CallExpression", 27, 41);
      ("ValueName", 27, 31);
      ("ArgList", 31, 41);
      ("(", 31, 32);
      ("BinaryExpression", 32, 41);
      ("NumberLiteral", 32, 36);
      ("Unit", 34, 36);
      ("BinOp", 37, 38);
      ("NumberLiteral", 39, 41);
      ("Unit", 40, 41);
      ("⚠", 41, 41);
      (";", 41, 42);
      ("Declaration", 45, 59);
      ("PropertyName", 45, 52);
      (":", 52, 53);
      ("Escape", 54, 59);
      (";", 59, 60);
      ("}", 61, 62);
    ]
    (Language.syntax_tree updated)

let check_highlights tree =
  let open Codemirror_ml_lezer_highlight.Highlight in
  let highlighter =
    Highlighter.of_tags
      [
        ([ Tags.class_name ], "class");
        ([ Tags.block_comment ], "comment");
        ([ Tags.property_name ], "property");
        ([ Tags.atom ], "atom");
        ([ Tags.arithmetic_operator ], "operation");
        ([ Tags.unit ], "unit");
        ([ Tags.number ], "number");
        ([ Tags.special Tags.string ], "escape");
        ([ Tags.string ], "string");
        ([ Tags.brace ], "brace");
      ]
  in
  let spans = ref [] in
  highlight_tree tree [ highlighter ] ~put_style:(fun from to_ style ->
      spans := (from, to_, style) :: !spans);
  assert (
    List.rev !spans =
    [
      (0, 5, "comment");
      (7, 8, "class");
      (10, 11, "class");
      (12, 13, "brace");
      (16, 21, "property");
      (27, 31, "atom");
      (32, 34, "number");
      (34, 36, "unit");
      (37, 38, "operation");
      (39, 40, "number");
      (40, 41, "unit");
      (46, 53, "property");
      (55, 60, "escape");
      (62, 63, "brace");
    ])

let editor_api () =
  let state = create_state () in
  let language_data key = Editor_state.language_data_at state key 9 in
  let text = Utf16.of_utf8 in
  let line n = Text.line_bounds (Editor_state.doc state) n in
  assert (Language.name language = "less");
  assert (Language.is_active_at language state 9);
  let open Language.Data in
  assert (
    language_data comment_tokens
    = [
        {
          line = Some (text "//");
          block = Some { opening = text "/*"; closing = text "*/" };
        };
      ]);
  assert (List.map Utf16.to_utf8 (language_data word_chars) = [ "@-" ]);
  assert (language_data close_brackets = []);
  (match language_data Indent.indent_on_input_rule with
  | [ matches ] ->
      assert (matches (text " \t}"));
      assert (not (matches (text "} ")));
      assert (not (matches (text "x}")))
  | _ -> failwith "expected one Less indent-on-input rule");
  assert (
    List.map (fun n -> Indent.get_indentation_at state (line n).from)
      [ 1; 2; 3; 4; 5; 6 ]
    = List.map Option.some [ 0; 0; 2; 4; 2; 0 ]);
  let block_line = line 2 in
  assert (
    Fold.foldable state ~line_start:block_line.from ~line_end:block_line.to_
    = Some { Range.from = 13; to_ = 62 });
  check_highlights (Language.syntax_tree state)

let reference_completion () =
  let open Codemirror_ml_autocomplete in
  let text value = Utf16.to_code_units (Utf16.of_utf8 value) in
  let host : (unit, unit) Editor.host =
    { apply_snippet = (fun _ _ _ ~from:_ ~to_:_ -> assert false) }
  in
  let complete ?pos ?extension doc =
    let state = create_state ~doc ?extension () in
    let pos = Option.value pos ~default:(Text.length (Editor_state.doc state)) in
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
    match Editor.sources_at state ~pos with
    | [ source ] when source == less_completion_source ->
        (match source.run host context with
        | Immediate result -> result
        | Async _ -> failwith "expected synchronous Less completion")
    | _ -> failwith "expected one Less completion source"
  in
  let check_variable doc from label valid_prefix =
    match complete doc with
    | Some { from = actual_from; to_ = None; options = [ option ]; valid_for = Some valid; _ } ->
        assert (actual_from = from);
        assert (option.label = text label);
        assert (option.kind = Some (text "variable"));
        let state = create_state ~doc () in
        let prefix = text valid_prefix in
        assert (valid prefix ~from ~to_:(from + Array.length prefix) state);
        assert (not (valid (text "@hi") ~from ~to_:(from + 3) state))
    | _ -> failwith "expected the pinned Less variable completion"
  in
  check_variable "// 💡\n@highlight: red;\n.test { color: @hi" 38 "@highlight" "--hi";
  check_variable ".test { --accent: red; color: var(--ac" 34 "--accent" "--ac";
  (match complete "// 💡\n.test { color: re" with
  | Some { from = 21; to_ = None; options; _ } ->
      assert (List.length options = 561);
      assert (List.exists
        (fun (option : (unit, unit) Completion.t) ->
          option.label = text "red" && option.kind = Some (text "constant"))
        options)
  | _ -> failwith "expected the pinned Less value completions");
  assert (Option.is_none (complete {|.test { color: "foo"|}));
  let extension =
    Codemirror_ml_lang_css.property_names (fun () ->
        Some [ "color"; "backgroundColor"; "cssText" ])
  in
  match complete ~pos:13 ~extension ".test { color: red; }" with
  | Some { from = 8; to_ = None; options; _ } ->
      let properties =
        List.map
          (fun (option : (unit, unit) Completion.t) ->
            (option.label, option.kind, option.apply))
          options
      in
      let expected name =
        (text name, Some (text "property"), Completion.Insert_text (text (name ^ ": ")))
      in
      assert (properties = List.map expected [ "background-color"; "color" ])
  | _ -> failwith "expected pinned property completions from the shared provider"

let supplemental_cases =
  [
    ("Less reference: production tree and UTF-16 spans", reference_parse);
    ("Less reference: edited recovery tree and UTF-16 spans", reference_edit_recovery);
    ("Less API: language data, indentation, folding and highlights", editor_api);
    ("Less API: variable, value and property completions through State", reference_completion);
  ]

let run cases =
  List.iter
    (fun (name, run) ->
      try run () with exn -> failwith (name ^ ": " ^ Printexc.to_string exn))
    cases

let () =
  run test_parse_error_cases;
  run supplemental_cases
