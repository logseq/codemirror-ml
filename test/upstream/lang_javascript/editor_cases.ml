(* Adapted from @codemirror/lang-javascript 6.2.5, test/test-indent.ts and
   test/test-syntax.ts, a202a000e8d3d107d1c340db933d9f09a828308a.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common
module Node = Syntax_node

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

let run ~javascript ~jsx =
  List.iter
    (fun (title, (use_jsx, code)) ->
      let language = if use_jsx then jsx else javascript in
      run title (fun () -> check_indentation language code))
    indentation_cases;
  List.iter (fun (title, check) -> run title (fun () -> check javascript)) syntax_cases;
  Printf.printf "JavaScript pinned cases passed (%d indentation, %d syntax)\n"
    (List.length indentation_cases) (List.length syntax_cases)

let () =
  let module Js = Codemirror_ml_lang_javascript in
  run
    ~javascript:(Language.Lr_language.language Js.javascript_language)
    ~jsx:(Language.Support.language (Js.javascript ~jsx:true ()))
