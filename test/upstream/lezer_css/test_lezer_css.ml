open Lezer_common
module Parse = Lezer_lr.Parse

let input text = Input.of_text (Input.Text.of_wtf8 text)

let check name expected actual =
  if expected <> actual then
    failwith (Printf.sprintf "%s: expected %s, got %s" name expected actual)

let check_tree name expected positions tree =
  check name expected (Tree.to_string tree);
  let actual = Buffer.create (String.length positions) in
  Tree.iterate tree ~enter:(fun node ->
      if Buffer.length actual > 0 then Buffer.add_char actual ' ';
      Printf.bprintf actual "%d:%d"
        (Tree.Tree_cursor.from node)
        (Tree.Tree_cursor.to_ node);
      true);
  check name positions (Buffer.contents actual)

let inline_styles () =
  let text = {|content: "😀"; width: 2rem; color: #aBcDeF|} in
  let styles = Parse.configure ~top:"Styles" ~strict:true Lezer_css.parser in
  let tree = Parse.parse styles (input text) in
  check_tree "inline styles"
    {|Styles(Declaration(PropertyName,":",StringLiteral),";",Declaration(PropertyName,":",NumberLiteral(Unit)),";",Declaration(PropertyName,":",ColorLiteral))|}
    "0:42 0:13 0:7 7:8 9:13 13:14 15:26 15:20 20:21 22:26 23:26 26:27 28:42 \
     28:33 33:34 35:42"
    tree

let edited_recovery () =
  let old_doc = ".😀 { color: var(--brand; } .ok { inset: 2px; }" in
  let doc = ".😀 { color: var(--brand); } .ok { inset: 2px; }" in
  let initial = Parse.parse Lezer_css.parser (input old_doc) in
  check_tree "before repair"
    {|StyleSheet(RuleSet(ClassSelector(".",ClassName),Block("{",Declaration(PropertyName,":",CallExpression(Callee,ArgList("(",VariableName,⚠))),";","}")),RuleSet(ClassSelector(".",ClassName),Block("{",Declaration(PropertyName,":",NumberLiteral(Unit)),";","}")))|}
    "0:47 0:27 0:3 0:1 1:3 4:27 4:5 6:24 6:11 11:12 13:24 13:16 16:24 16:17 \
     17:24 24:24 24:25 26:27 28:47 28:31 28:29 29:31 32:47 32:33 34:44 34:39 \
     39:40 41:44 42:44 44:45 46:47"
    initial;
  let fragments =
    Fragment.apply_changes ~min_gap:0
      (Fragment.add_tree initial)
      [ { from_a = 24; to_a = 24; from_b = 24; to_b = 25 } ]
  in
  let tree = Parse.parse ~fragments Lezer_css.parser (input doc) in
  check_tree "after repair"
    {|StyleSheet(RuleSet(ClassSelector(".",ClassName),Block("{",Declaration(PropertyName,":",CallExpression(Callee,ArgList("(",VariableName,")"))),";","}")),RuleSet(ClassSelector(".",ClassName),Block("{",Declaration(PropertyName,":",NumberLiteral(Unit)),";","}")))|}
    "0:48 0:28 0:3 0:1 1:3 4:28 4:5 6:25 6:11 11:12 13:25 13:16 16:25 16:17 \
     17:24 24:25 25:26 27:28 29:48 29:32 29:30 30:32 33:48 33:34 35:45 35:40 \
     40:41 42:45 43:45 45:46 47:48"
    tree

module Tree_keys = Hashtbl.Make (struct
  type t = Tree.t

  let hash = Tree.identity_hash
  let equal = ( == )
end)

let shared_length before after =
  let known = Tree_keys.create 64 in
  let rec register tree =
    Tree_keys.replace known tree ();
    for i = 0 to Tree.child_count tree - 1 do
      match Tree.child tree i with
      | _, Tree.Node child -> register child
      | _, Tree.Buffer _ -> ()
    done
  in
  let rec count tree =
    if Tree_keys.mem known tree then Tree.length tree
    else
      let total = ref 0 in
      for i = 0 to Tree.child_count tree - 1 do
        match Tree.child tree i with
        | _, Tree.Node child -> total := !total + count child
        | _, Tree.Buffer _ -> ()
      done;
      !total
  in
  register before;
  count after

let reuses_rules () =
  let head = ".😀 { color: red; }\n" in
  let tail =
    List.init 700 (fun i ->
        Printf.sprintf ".row%d > .label { width: 2rem; color: #abC; }\n" i)
    |> String.concat ""
  in
  let original = Parse.parse Lezer_css.parser (input (head ^ tail)) in
  let edited = ".😀 { color: inherit; }\n" ^ tail in
  let fragments =
    Fragment.apply_changes
      (Fragment.add_tree original)
      [ { from_a = 13; to_a = 16; from_b = 13; to_b = 20 } ]
  in
  let fresh = Parse.parse Lezer_css.parser (input edited) in
  let incremental = Parse.parse ~fragments Lezer_css.parser (input edited) in
  check "large incremental CSS shape" (Tree.to_string fresh)
    (Tree.to_string incremental);
  let shared = shared_length original incremental in
  Printf.printf "Large CSS edit reused %d/%d UTF-16 units\n%!" shared
    (Tree.length fresh);
  if shared = 0 then failwith "large CSS edit lost all unchanged tree storage"

let supplemental_cases =
  [
    ("Reference parser: inline Styles tree and UTF-16 spans", inline_styles);
    ("Reference parser: incremental UTF-16 delimiter recovery", edited_recovery);
    ("Reference parser: unchanged rules retain tree storage", reuses_rules);
  ]

let () =
  let strict = Parse.configure ~strict:true Lezer_css.parser in
  List.iter
    (fun (name, (source, is_strict, tree, positions)) ->
      let parser = if is_strict then strict else Lezer_css.parser in
      check_tree name tree positions (Parse.parse parser (input source)))
    Css_cases.upstream_cases;
  List.iter (fun (_, run) -> run ()) supplemental_cases;
  let count = List.length Css_cases.upstream_cases in
  Printf.printf
    "%d/%d pinned Lezer CSS cases and %d supplemental parser cases passed\n%!"
    count count
    (List.length supplemental_cases)
