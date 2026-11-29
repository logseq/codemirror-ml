(* Adapted from @codemirror/lang-javascript 6.2.5, test/test-indent.ts and
   test/test-syntax.ts, a202a000e8d3d107d1c340db933d9f09a828308a.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common
module Node = Syntax_node
module Js = Codemirror_ml_lang_javascript
module Completion = Codemirror_ml_autocomplete.Completion
module Autocomplete = Codemirror_ml_autocomplete.Editor
module Lint = Codemirror_ml_lint.Lint

let expect expected actual show =
  if expected <> actual then
    failwith (Printf.sprintf "Expected %s, got %s" (show expected) (show actual))

let require message = function Some value -> value | None -> failwith message

let create ?(clock = fun () -> 0.) language doc =
  Editor_state.create ~doc:(Change_set.String (Utf16.of_utf8 doc))
    ~extensions:
      (Extension.group
         [ language; Facet.of_ Language.parse_clock clock ])
    ()

let whitespace = Char_category.categorizer ~word_chars:Utf16.empty

let check_indentation language code =
  let rec skip_newlines offset =
    if offset < String.length code && code.[offset] = '\n'
    then skip_newlines (offset + 1)
    else offset
  in
  let start = skip_newlines 0 in
  let code = String.sub code start (String.length code - start) in
  let state = create (Language.extension language) code in
  let doc = Editor_state.doc state in
  for line = 1 to Text.lines doc do
    let ({ Text.from; to_; _ } : Text.line_bounds) = Text.line_bounds doc line in
    let text = Text.slice_string doc ~from ~to_ () in
    let rec leading_whitespace index =
      if index < Utf16.length text
         && whitespace (Utf16.sub text index 1) = Char_category.Space
      then leading_whitespace (index + 1)
      else index
    in
    let indentation = Indent.get_indentation_at state from in
    expect (Some (leading_whitespace 0)) indentation
      (fun value ->
        let columns = match value with Some n -> string_of_int n | None -> "null" in
        Printf.sprintf "%s (%d)" columns line)
  done

let indentation_cases =
  [
    ("javascript indentation indents argument blocks", (false, {|
foo({
  bar,
  baz
})
|}));
    ("javascript indentation indents function args", (false, {|
foo(
  bar
)|}));
    ("javascript indentation indents nested calls", (false, {|
one(
  two(
    three(
      four()
    )
  )
)|}));
    ("javascript indentation aligns lists", (false, {|
one(two,
    three({four: five,
           six: seven
          }))|}));
    ("javascript indentation indents unfinished nodes", (false, {|
if (foo &&
    |}));
    ("javascript indentation deindents else", (false, {|
if (1)
  a
else
  b
|}));
    ("javascript indentation support multiple opening calls on a line", (false, {|
foo(bar(baz(
  ugh(quux(
    blah)))))
|}));
    ("javascript indentation supports opening brackets on their own line", (false, {|
const something =
  [
    a,
    b
  ]
|}));
    ("javascript indentation handles hanging braces", (false, {|
function foo()
{
  body()
}
|}));
    ("javascript indentation indents case bodies", (false, {|
switch (1) {
  case 22:
    console.log(2)
    break
  default:
    return 2
}|}));
    ("javascript indentation indents method chains", (false, {|
return blah
  .something()
  .anotherOne(
    withArguments
  )
  .catch(x)
|}));
    ("javascript indentation indents JSON-style", (false, {|
let j = {
  foo: [
    {
      1: true,
      2: false
    },
    {},
  ],
  quux: null
}
|}));
    ("javascript indentation indents continued properties", (false, {|
let o = {
  foo: 1 + 3 +
    4,
  bar: 11
}
|}));
    ("javascript indentation doesn't get confused by continued param lists", (false, {|
function foo(a, b,
             c, d) {
  return
}
|}));
    ("javascript indentation doesn't indent below labels", (false, {|
abc:
foo()
|}));
    ("javascript indentation properly indents function expression arguments", (false, {|
foo(100, function() {
  return 2
})
|}));
    ("javascript indentation indents arrow functions", (false, {|
let x = a => {
  return 4
}
let y = a =>
  6
let x = (a,
         b) =>
  6
|}));
    ("javascript indentation indents braceless structure", (false, {|
for (;;)
  if (0)
    if (1)
      foo()
    else
      bar()
  else
    baz()
|}));
    ("javascript indentation indents JSX constructs", (true, {|
let y = <body>
  <div class="a"
    lang="it">
    What?
  </div>
  <img src={
    foo
  }/>
</body>|}));
  ]

let javascript_state ?clock language = create ?clock (Language.extension language)

let tree state =
  Language.ensure_syntax_tree ~timeout_ms:1e9 state (Text.length (Editor_state.doc state))
  |> require "Expected a complete syntax tree"

let edit state from to_ insert =
  let changes =
    Change_set.Edit { from; to_ = Some to_; insert = Some (Change_set.String (Utf16.of_utf8 insert)) }
  in
  Transaction.state (Editor_state.update state [ Transaction.spec ~changes () ])

let syntax_tree language =
  let state = javascript_state language "let state = s()" in
  let tree = tree state in
  expect "Script" (Node_type.name (Tree.node_type tree)) Fun.id;
  expect (Text.length (Editor_state.doc state)) (Tree.length tree) string_of_int;
  let def = Tree.resolve tree 6 in
  expect "VariableDefinition" (Node.name def) Fun.id;
  expect 4 (Node.from def) string_of_int;
  expect 9 (Node.to_ def) string_of_int

let updated_tree language =
  let child_name state =
    Node.child_after (Tree.top_node (tree state)) 0
    |> require "Expected a first statement" |> Node.name
  in
  let state = javascript_state language "if (2)\n  x" in
  expect "IfStatement" (child_name state) Fun.id;
  let state = edit state 0 3 "fac" in
  expect "ExpressionStatement" (child_name state) Fun.id

let rec buffer_at tree pos =
  let rec scan index =
    if index = Tree.child_count tree then None
    else
      let from, child = Tree.child tree index in
      if pos < from then None
      else
        match child with
        | Tree.Buffer buffer when pos < from + Tree_buffer.length buffer -> Some buffer
        | Tree.Node child when pos < from + Tree.length child -> buffer_at child (pos - from)
        | _ -> scan (index + 1)
  in
  scan 0

let incremental_tree language =
  let doc = Buffer.create 18_010 in
  Buffer.add_string doc "'hello';\n";
  for _ = 1 to 3000 do Buffer.add_string doc "blah;\n" done;
  (* Exhaust the first synchronous parse budget. The following ensure call
     runs to completion independently of machine speed. *)
  let first_tick = ref true in
  let clock () =
    if !first_tick then (
      first_tick := false;
      0.)
    else 25.
  in
  let state = javascript_state ~clock language (Buffer.contents doc) in
  let packed state =
    let current = tree state in
    let target = Tree.resolve current 2 in
    expect "String" (Node.name target) Fun.id;
    expect true (Option.is_none (Node.tree target)) string_of_bool;
    buffer_at current 2 |> require "Expected the buffer of the resolved node"
  in
  let original = packed state in
  let updated = packed (edit state 2000 2020 "xyz") in
  if original != updated then failwith "An unchanged packed syntax buffer was rebuilt"

let syntax_cases =
  [
    ("javascript syntax queries returns a tree", syntax_tree);
    ("javascript syntax queries keeps the tree up to date through changes", updated_tree);
    ("javascript syntax queries reuses nodes when parsing big documents", incremental_tree);
  ]

let run title f =
  try f () with exn -> failwith (title ^ ": " ^ Printexc.to_string exn)

let support_state ?jsx ?typescript doc =
  create (Language.Support.extension (Js.javascript ?jsx ?typescript ())) doc

let dialects_and_editor_data () =
  let fixtures =
    [
      ( false, false, "const value = '🚀';",
        {|Script(VariableDeclaration(const,VariableDefinition,Equals,String,";"))|},
        ("String", 14, 18) );
      ( false, true, "let n: number = 1",
        {|Script(VariableDeclaration(let,VariableDefinition,TypeAnnotation(":",TypeName),Equals,Number))|},
        ("TypeName", 7, 13) );
      ( true, false, "<div>🚀</div>",
        {|Script(ExpressionStatement(JSXElement(JSXOpenTag(JSXStartTag,JSXBuiltin(JSXIdentifier),JSXEndTag),JSXText,JSXCloseTag(JSXStartCloseTag,JSXBuiltin(JSXIdentifier),JSXEndTag))))|},
        ("JSXText", 5, 7) );
      ( true, true, "const x: number = <T>🚀</T>",
        {|Script(VariableDeclaration(const,VariableDefinition,TypeAnnotation(":",TypeName),Equals,JSXElement(JSXOpenTag(JSXStartTag,JSXIdentifier,JSXEndTag),JSXText,JSXCloseTag(JSXStartCloseTag,JSXIdentifier,JSXEndTag))))|},
        ("JSXText", 21, 23) );
    ]
  in
  List.iter
    (fun (jsx, typescript, source, shape, (node_name, from, to_)) ->
      let state = support_state ~jsx ~typescript source in
      let tree = tree state in
      expect shape (Tree.to_string tree) Fun.id;
      let node = Tree.resolve tree (from + 1) in
      expect node_name (Node.name node) Fun.id;
      expect from (Node.from node) string_of_int;
      expect to_ (Node.to_ node) string_of_int)
    fixtures;
  let jsx = support_state ~jsx:true "<div>\n🚀\n</div>" in
  let blocks =
    Editor_state.language_data_at jsx Language.Data.comment_tokens 7
    |> List.filter_map (fun (tokens : Language.Data.comment_tokens) ->
        Option.map (fun block -> Utf16.to_utf8 block.Language.Data.opening) tokens.block)
  in
  expect [ "{/*"; "/*" ] blocks (String.concat ", ");
  let brackets = Editor_state.language_data_at jsx Language.Data.close_brackets 2 in
  let brackets = List.concat_map (fun (data : Language.Data.close_brackets) -> data.brackets) brackets in
  expect [ "("; "["; "{"; "'"; "\""; "`" ] brackets (String.concat ", ");
  let words = Editor_state.language_data_at jsx Language.Data.word_chars 2 in
  expect [ "$" ] (List.map Utf16.to_utf8 words) (String.concat ", ");
  let folds =
    [
      (jsx, 5, (5, 9));
      (support_state "/* 🚀\n ok */", 5, (2, 10));
    ]
  in
  List.iter
    (fun (state, line_end, expected) ->
      let { Fold.from; to_ } =
        Fold.foldable state ~line_start:0 ~line_end |> require "Expected a fold"
      in
      expect expected (from, to_) (fun (from, to_) -> Printf.sprintf "%d-%d" from to_))
    folds

let local_completion () =
  let context state pos activation =
    {
      Completion.state; pos; activation; view = None;
      aborted = (fun () -> false);
      on_abort = (fun ~on_doc_change:_ _ -> ());
    }
  in
  let source = "let outer; function f(param) { let inner; inn" in
  let state = support_state source in
  let pos = String.length source in
  let host =
    { Autocomplete.apply_snippet = (fun _ _ _ ~from:_ ~to_:_ -> failwith "Unexpected snippet") }
  in
  let registered = Autocomplete.sources_at state ~pos in
  expect 2 (List.length registered) string_of_int;
  let snippets, local =
    match registered with [ snippets; local ] -> (snippets, local)
    | _ -> failwith "Expected snippet and local completion sources"
  in
  let read units = Utf16.of_code_units units |> Utf16.to_utf8 in
  (match local.run host (context state pos Completion.Implicit) with
  | Completion.Immediate (Some result) ->
      expect 42 result.from string_of_int;
      let labels =
        List.map (fun item -> (read item.Completion.label, Option.map read item.kind)) result.options
      in
      expect
        [ ("inner", Some "variable"); ("param", Some "variable");
          ("outer", Some "variable"); ("f", Some "function") ]
        labels (fun values -> String.concat ", " (List.map fst values))
  | _ -> failwith "Expected immediate local completions");
  let ts = support_state ~typescript:true "inter" in
  (match snippets.run host (context ts 5 Completion.Implicit) with
  | Completion.Immediate (Some result) -> expect 0 result.from string_of_int
  | _ -> failwith "Expected snippet candidates for an identifier");
  let ts_snippets = List.hd (Autocomplete.sources_at ts ~pos:5) in
  (match ts_snippets.run host (context ts 5 Completion.Implicit) with
  | Completion.Immediate (Some result) ->
      let has_interface = List.exists (fun item -> read item.Completion.label = "interface") result.options in
      expect true has_interface string_of_bool
  | _ -> failwith "Expected TypeScript snippet candidates");
  let member = support_state "const obj = foo.bar?.baz" in
  let path =
    Js.completion_path (context member 24 Completion.Implicit)
    |> require "Expected a member-completion path"
  in
  expect [ "foo"; "bar" ] (List.map Utf16.to_utf8 path.path) (String.concat ".");
  expect "baz" (Utf16.to_utf8 path.name) Fun.id;
  let comment = support_state "let outer\n// comment" in
  let context = context comment 20 Completion.Explicit in
  match (snippets.run host context, Js.local_completion_source context) with
  | Completion.Immediate None, Completion.Immediate None -> ()
  | _ -> failwith "Comments suppress both JavaScript completion sources"

let jsx_close_tags () =
  let cases =
    [
      ("<div", 4, ">", Some ("<div></div>", 5, 0));
      ("<", 1, ">", Some ("<></>", 2, 0));
      ("<div>hello<", 11, "/", Some ("<div>hello</div>", 16, -1));
      ("<><", 3, "/", Some ("<></>", 5, -1));
      ("<div</div>", 4, ">", None);
      ("<div data-x='a'>", 13, ">", None);
      ("<Foo.Bar", 8, ">", Some ("<Foo.Bar></Foo.Bar>", 9, 0));
    ]
  in
  List.iter
    (fun (doc, pos, text, expected) ->
      let state = support_state ~jsx:true doc in
      let text = Utf16.of_utf8 text in
      let default_insert () =
        let changes =
          Change_set.Edit { from = pos; to_ = None; insert = Some (Change_set.String text) }
        in
        Editor_state.update state
          [ Transaction.spec ~changes ~selection:(Editor_selection.single (pos + 1)) () ]
      in
      let actual =
        Js.auto_close_tags ~composing:false ~state ~from:pos ~to_:pos text ~default_insert
        |> Option.map (fun (base, closing) ->
            expect true (Transaction.start_state closing == Transaction.state base) string_of_bool;
            expect true (Transaction.is_user_event closing "input.complete") string_of_bool;
            let state = Transaction.state closing in
            let doc = Editor_state.slice_doc state () |> Utf16.to_utf8 in
            let main = Editor_selection.main (Editor_state.selection state) in
            (doc, Selection_range.head main, Selection_range.assoc main))
      in
      expect expected actual (function None -> "no close tag" | Some (doc, _, _) -> doc))
    cases

let eslint_source () =
  let module Eslint = Js.Eslint in
  let source = "const r = '🚀';\nvar bad = r;" in
  let default = ref None in
  let engine =
    {
      Eslint.recommended_rules = (fun () -> [ "no-var" ]);
      make_default_config = (fun config -> default := Some config; config);
      verify = (fun doc _config ->
        expect source (Utf16.to_utf8 doc) Fun.id;
        [
          {
            Eslint.position = { line = 2; column = 5 };
            end_position = Some { line = 2; column = 8 };
            message = "Rename bad";
            rule_id = Some "no-var";
            severity = Eslint.Warning;
            fix = Some { from = 20; to_ = 23; text = Utf16.of_utf8 "good" };
          };
          {
            Eslint.position = { line = 1; column = 1 };
            end_position = Some { line = 2; column = 1 };
            message = "Parsing failure";
            rule_id = None;
            severity = Eslint.Error;
            fix = None;
          };
        ]);
    }
  in
  let dispatched = ref None in
  let dispatch state spec = dispatched := Some (Editor_state.update state [ spec ]) in
  let lint = Js.es_lint engine ~state:Fun.id ~dispatch in
  let config = !default |> require "Expected an ESLint default configuration" in
  expect 2019 config.ecma_version string_of_int;
  expect Eslint.Module config.source_type (fun Eslint.Module -> "module");
  expect [ "browser"; "node"; "es6"; "es2015"; "es2017"; "es2020" ]
    config.environments (String.concat ", ");
  expect [ ("no-var", Eslint.Error) ] config.rules
    (fun rules -> String.concat ", " (List.map fst rules));
  let state = support_state source in
  let warning, point =
    match lint state with
    | Ok [ warning; point ] -> (warning, point)
    | _ -> failwith "Expected ESLint warning and point diagnostic"
  in
  let show_range ({ Lint.from; to_ } : Lint.range) = Printf.sprintf "%d-%d" from to_ in
  expect { Lint.from = 20; to_ = 23 } warning.original show_range;
  expect (Some "eslint:no-var") warning.source (Option.value ~default:"none");
  expect Lint.Warning warning.severity Lint.severity_name;
  expect { Lint.from = 0; to_ = 0 } point.original show_range;
  expect (Some "eslint") point.source (Option.value ~default:"none");
  expect Lint.Error point.severity Lint.severity_name;
  let fix =
    match warning.actions with [ action ] -> action | _ -> failwith "Expected an ESLint fix"
  in
  let edited = edit state 0 0 "  " in
  fix.apply edited { Lint.from = 22; to_ = 25 };
  let fixed = !dispatched |> require "ESLint fix did not dispatch" in
  expect true (Transaction.scroll_into_view fixed) string_of_bool;
  expect "  const r = '🚀';\nvar good = r;"
    (Transaction.state fixed |> fun state -> Editor_state.slice_doc state () |> Utf16.to_utf8)
    Fun.id

let supplemental_editor_cases =
  [
    ("JavaScript dialect trees, UTF-16 spans, language data, and folds", dialects_and_editor_data);
    ("JavaScript production snippet and local completion sources", local_completion);
    ("JavaScript JSX close-tag transactions", jsx_close_tags);
    ("JavaScript ESLint UTF-16 diagnostics and mapped fixes", eslint_source);
  ]

let run_pinned ~javascript ~jsx =
  List.iter
    (fun (title, (use_jsx, code)) ->
      let language = if use_jsx then jsx else javascript in
      run title (fun () -> check_indentation language code))
    indentation_cases;
  List.iter (fun (title, check) -> run title (fun () -> check javascript)) syntax_cases;
  Printf.printf "JavaScript pinned cases passed (%d indentation, %d syntax)\n"
    (List.length indentation_cases) (List.length syntax_cases)

let () =
  run_pinned
    ~javascript:(Language.Lr_language.language Js.javascript_language)
    ~jsx:(Language.Support.language (Js.javascript ~jsx:true ()));
  List.iter (fun (title, check) -> run title check) supplemental_editor_cases;
  Printf.printf "JavaScript supplemental editor cases passed (%d)\n"
    (List.length supplemental_editor_cases)
