open Lezer_common

let word = function
  | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true
  | _ -> false

let fixture_tree tree =
  let buffer = Buffer.create 128 in
  let rec add_node node =
    Buffer.add_string buffer (Syntax_node.name node);
    add_children '(' (Syntax_node.first_child node)
  and add_children prefix = function
    | None -> if prefix = ',' then Buffer.add_char buffer ')'
    | Some node ->
        let prefix =
          if String.for_all word (Syntax_node.name node) then (
            Buffer.add_char buffer prefix;
            add_node node;
            ',')
          else prefix
        in
        add_children prefix (Syntax_node.next_sibling node)
  in
  add_node (Tree.top_node tree);
  Buffer.contents buffer

let normalize_spec spec =
  let buffer = Buffer.create (String.length spec) in
  String.iter
    (function
      | ' ' | '\t' | '\n' | '\r' -> () | ch -> Buffer.add_char buffer ch)
    spec;
  Buffer.contents buffer

let spans tree =
  let positions = Buffer.create 128 in
  let cursor = Tree.cursor tree in
  let next = ref true in
  while !next do
    if Buffer.length positions > 0 then Buffer.add_char positions ' ';
    Printf.bprintf positions "%d:%d" (Tree_cursor.from cursor)
      (Tree_cursor.to_ cursor);
    next := Tree_cursor.next cursor
  done;
  Buffer.contents positions

let check_tree name expected_tree expected_positions tree =
  let equal label expected actual =
    if expected <> actual then
      failwith
        (Printf.sprintf "%s: expected %s %s, got %s" name label expected actual)
  in
  equal "tree" expected_tree (Tree.to_string tree);
  equal "positions" expected_positions (spans tree)

let incremental_recovery () =
  let title = "YAML reference: UTF-16 close-bracket deletion and recovery" in
  let parser = Lezer_lr.Parse.configure ~buffer_length:0 Lezer_yaml.parser in
  let input source = Input.of_text (Input.Text.of_utf8 source) in
  let original = "🔧: [one, two]\n" and edited = "🔧: [one, two\n" in
  let prefix =
    String.concat ""
      (List.init 1024 (fun index ->
           Printf.sprintf "key-%04d: [one, two]\n" index))
  in
  let prefix_length = String.length prefix in
  let source = input (prefix ^ original) in
  let initial = Lezer_lr.Parse.parse parser source in
  let from = prefix_length + 13 in
  let fragments =
    Fragment.apply_changes
      (Fragment.add_tree initial)
      [ { from_a = from; to_a = from + 1; from_b = from; to_b = from } ]
  in
  let edited_input = input (prefix ^ edited) in
  let fresh = Lezer_lr.Parse.parse parser edited_input in
  let incremental = Lezer_lr.Parse.parse ~fragments parser edited_input in
  check_tree title (Tree.to_string fresh) (spans fresh) incremental;
  check_tree title
    {|Stream(Document(BlockMapping(Pair(Key(Literal),":",FlowSequence("[",Item(Literal),",",Item(FlowMapping(Pair(Key(Literal),⚠))),⚠)))))|}
    "0:14 0:14 0:14 0:14 0:2 0:2 2:3 4:14 4:5 5:8 5:8 8:9 10:14 10:14 10:14 \
     10:14 10:13 14:14 14:14"
    (Lezer_lr.Parse.parse parser (input edited));
  let previous_node tree =
    Tree.resolve ~side:Right tree 24 |> Syntax_node.tree
  in
  match (previous_node initial, previous_node incremental) with
  | Some before, Some after when before == after -> ()
  | _ -> failwith (title ^ ": unchanged syntax was not reused")

let () =
  let parser = Lezer_yaml.parser in
  let strict_parser = Lezer_lr.Parse.configure ~strict:true parser in
  let known_failures = ref 0 in
  List.iter
    (fun ( title,
           ( source,
             strict,
             expected_spec,
             failure,
             expected_tree,
             expected_positions ) ) ->
      let parser = if strict then strict_parser else parser in
      let input = Input.of_text (Input.Text.of_wtf8 source) in
      let tree =
        try Lezer_lr.Parse.parse parser input
        with Lezer_lr.Parse.Syntax_error pos ->
          failwith (Printf.sprintf "%s: syntax error at %d" title pos)
      in
      check_tree title expected_tree expected_positions tree;
      let expected = normalize_spec expected_spec in
      let actual = fixture_tree tree in
      match failure with
      | None ->
          if actual <> expected then
            failwith
              (Printf.sprintf "%s: upstream expected %s, got %s" title expected
                 actual)
      | Some message ->
          if actual = expected then
            failwith (title ^ ": upstream assertion unexpectedly passed");
          incr known_failures;
          Printf.printf "Pinned upstream assertion failure: %s: %s\n%!" title
            message)
    Yaml_grammar_data.upstream_cases;
  let count = List.length Yaml_grammar_data.upstream_cases in
  Printf.printf
    "%d/%d pinned @lezer/yaml reference trees and spans matched; %d/%d fixture \
     assertions passed (%d pinned upstream failures)\n\
     %!"
    count count (count - !known_failures) count !known_failures;
  incremental_recovery ();
  Printf.printf "1/1 supplemental raw YAML incremental recovery case passed\n%!"
