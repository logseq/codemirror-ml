(* Parser registrations from pinned @lezer/go and supplemental reference
   output from @lezer/go 1.0.1. See ../../../lezer/go/LICENSE. *)

open Lezer_common

let parse ?fragments parser source =
  Lezer_lr.Parse.parse ?fragments parser (Input.of_text (Input.Text.of_wtf8 source))

let spans tree =
  let positions = Buffer.create 256 in
  Tree.iterate tree ~enter:(fun cursor ->
      if Buffer.length positions > 0 then Buffer.add_char positions ' ';
      Printf.bprintf positions "%d:%d" (Tree_cursor.from cursor) (Tree_cursor.to_ cursor);
      true);
  Buffer.contents positions

let equal label expected actual =
  if actual <> expected then
    failwith (Printf.sprintf "%s: expected %s, got %s" label expected actual)

let check_tree tree expected_tree expected_spans =
  equal "tree" expected_tree (Tree.to_string tree);
  equal "UTF-16 node spans" expected_spans (spans tree)

let check_upstream (source, strict, expected_tree, expected_spans) =
  let parser =
    if strict then Lezer_lr.Parse.configure ~strict:true Lezer_go.parser
    else Lezer_go.parser
  in
  check_tree (parse parser source) expected_tree expected_spans

let check_highlights () =
  let source =
    {|package pé
// 🚀
type R struct { X string }
func run() { run(); var p *R; p.X = "雪🚀" }
|}
  in
  let open Codemirror_ml_lezer_highlight.Highlight in
  let open Tags in
  let selected =
    [
      (module_keyword, "moduleKeyword");
      (definition_keyword, "definitionKeyword");
      (definition type_name, "typeDef");
      (function_ (definition variable_name), "functionDef");
      (function_ variable_name, "call");
      (variable_name, "variable");
      (definition variable_name, "definition");
      (property_name, "property");
      (modifier, "modifier");
      (string, "string");
      (line_comment, "lineComment");
    ]
  in
  let bindings = List.map (fun (tag, class_) -> ([ tag ], class_)) selected in
  let highlighter = Highlighter.make ~style:(tag_class_highlighter bindings) () in
  let tree = parse Lezer_go.parser source in
  let input = Input.Text.of_utf8 source in
  let spans = ref [] in
  highlight_tree tree [ highlighter ] ~put_style:(fun from to_ style ->
      let text = Input.Text.slice input ~from ~to_ |> Input.Text.to_wtf8 in
      spans := (from, to_, style, text) :: !spans);
  let expected =
    [
      (0, 7, "moduleKeyword", "package");
      (8, 10, "definition", "pé");
      (11, 16, "lineComment", "// 🚀");
      (17, 21, "definitionKeyword", "type");
      (22, 23, "typeDef", "R");
      (24, 30, "definitionKeyword", "struct");
      (33, 34, "property", "X");
      (44, 48, "definitionKeyword", "func");
      (49, 52, "functionDef", "run");
      (57, 60, "call", "run");
      (64, 67, "definitionKeyword", "var");
      (68, 69, "definition", "p");
      (70, 71, "modifier", "*");
      (74, 75, "variable", "p");
      (76, 77, "property", "X");
      (80, 85, "string", "\"雪🚀\"");
    ]
  in
  if List.rev !spans <> expected then failwith "Unexpected Go highlight tags or spans"

let check_incremental () =
  let original = "package pé\nvar x = \"🚀\"\nvar y = x\n" in
  let after = "package pé\nvar x = (\nvar y = x\n" in
  let parse_edit parser suffix =
    let old_tree = parse parser (original ^ suffix) in
    let fragments =
      Fragment.apply_changes (Fragment.add_tree old_tree)
        [ { from_a = 19; to_a = 23; from_b = 19; to_b = 20 } ]
    in
    (old_tree, parse ~fragments parser (after ^ suffix))
  in
  let _, recovered = parse_edit Lezer_go.parser "" in
  let expected_tree =
    {|SourceFile(PackageClause(package,DefName),VarDecl(var,VarSpec(DefName,"=",Conversion(ParenthesizedType("(",⚠),⚠))),⚠,VarDecl(var,VarSpec(DefName,"=",VariableName)))|}
  in
  let expected_spans =
    "0:31 0:10 0:7 8:10 11:21 11:14 15:21 15:16 17:18 19:21 19:21 19:20 21:21 21:21 21:21 21:30 21:24 25:30 25:26 27:28 29:30"
  in
  check_tree recovered expected_tree expected_spans;
  let parser = Lezer_lr.Parse.configure ~buffer_length:0 Lezer_go.parser in
  let suffix = String.concat "" (List.init 600 (Printf.sprintf "func f%d() { return }\n")) in
  let before, incremental = parse_edit parser suffix in
  let fresh = parse parser (after ^ suffix) in
  check_tree incremental (Tree.to_string fresh) (spans fresh);
  let last_function tree =
    Tree.top_node tree |> Syntax_node.last_child |> Option.get |> Syntax_node.tree
  in
  match last_function before, last_function incremental with
  | Some before, Some incremental when before == incremental -> ()
  | _ -> failwith "Incremental Go parse failed to reuse the last unchanged declaration"

let supplemental_cases =
  [
    ("Go parser reference: contextual highlights at UTF-16 offsets", check_highlights);
    ("Go parser reference: edited recovery and unchanged declaration reuse", check_incremental);
  ]

let run check (name, test) =
  try check test with exn -> failwith (name ^ ": " ^ Printexc.to_string exn)

let () =
  let cases = Go_grammar_data.go_grammar_cases in
  List.iter (run check_upstream) cases;
  List.iter (run (fun test -> test ())) supplemental_cases;
  Printf.printf "%d/%d pinned @lezer/go parser cases and %d supplemental cases passed\n"
    (List.length cases) (List.length cases) (List.length supplemental_cases)
