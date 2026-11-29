open Lezer_common
module Parse = Lezer_lr.Parse
module Highlight = Codemirror_ml_lezer_highlight.Highlight

let parser = Lezer_javascript.parser
let input text = Input.of_text (Input.Text.of_wtf8 text)

let positions tree =
  let buffer = Buffer.create 128 in
  let cursor = Tree.cursor tree in
  let rec append () =
    if Buffer.length buffer > 0 then Buffer.add_char buffer ' ';
    Printf.bprintf buffer "%d:%d" (Tree_cursor.from cursor)
      (Tree_cursor.to_ cursor);
    if Tree_cursor.next cursor then append ()
  in
  append ();
  Buffer.contents buffer

let assert_string title description expected actual =
  if actual <> expected then
    failwith
      (Printf.sprintf "%s: expected %s %s, got %s" title description expected
         actual)

let check_tree title configured text expected_tree expected_positions =
  let tree =
    try Parse.parse configured (input text)
    with Parse.Syntax_error offset ->
      failwith (Printf.sprintf "%s: syntax error at %d" title offset)
  in
  assert_string title "tree" expected_tree (Tree.to_string tree);
  assert_string title "UTF-16 positions" expected_positions (positions tree)

let check_case (title, strict, dialect, text, expected_tree, expected_positions) =
  let configured = Parse.configure ?dialect ~strict parser in
  check_tree title configured text expected_tree expected_positions

let check_highlighting () =
  let tree =
    Parse.parse
      (Parse.configure ~dialect:"ts jsx" ~strict:true parser)
      (input Javascript_data.highlight_text)
  in
  let spans = ref [] in
  Highlight.highlight_tree tree [ Highlight.Highlighter.class_ ]
    ~put_style:(fun from to_ css -> spans := (from, to_, css) :: !spans);
  if List.rev !spans <> Javascript_data.highlights then
    failwith "JavaScript reference highlighting spans differ"

let counted_input text =
  let text = Input.Text.of_utf8 text in
  let accesses = ref 0 in
  let length = Input.Text.length text in
  let read ~from ~to_ =
    incr accesses;
    Input.Text.slice text ~from ~to_
  in
  let chunk ~from = read ~from ~to_:(min length (from + 256)) in
  (Input.create ~length ~line_chunks:false ~chunk ~read, accesses)

let check_incremental () =
  let line = "const item = 1\n" in
  let line_length = String.length line in
  let original = String.concat "" (List.init 2000 (fun _ -> line)) in
  let from_a = (1000 * line_length) + String.length "const item = " in
  let to_a = from_a + 1 in
  let updated =
    String.sub original 0 from_a ^ "20"
    ^ String.sub original to_a (String.length original - to_a)
  in
  let old_tree = Parse.parse parser (input original) in
  let reusable_pos = (50 * line_length) + 8 in
  let reuse_marker = Tree.Node_weak_map.create () in
  Tree.Node_weak_map.set reuse_marker (Tree.resolve old_tree reusable_pos) ();
  let fragments =
    Fragment.apply_changes (Fragment.add_tree old_tree)
      [ { from_a; to_a; from_b = from_a; to_b = from_a + 2 } ]
  in
  let incremental_input, incremental_accesses = counted_input updated in
  let fresh_input, fresh_accesses = counted_input updated in
  let incremental = Parse.parse ~fragments parser incremental_input in
  let fresh = Parse.parse parser fresh_input in
  assert_string "Incremental JavaScript" "tree" (Tree.to_string fresh)
    (Tree.to_string incremental);
  assert_string "Incremental JavaScript" "UTF-16 positions" (positions fresh)
    (positions incremental);
  if
    Tree.Node_weak_map.get reuse_marker (Tree.resolve incremental reusable_pos)
    <> Some ()
  then failwith "Incremental JavaScript failed to reuse unchanged tree storage";
  if !incremental_accesses >= !fresh_accesses then
    failwith "Incremental JavaScript did not reduce source accesses";
  Printf.printf "Incremental source accesses: %d, fresh: %d\n%!"
    !incremental_accesses !fresh_accesses

let () =
  List.iter check_case Javascript_data.cases;
  let count = List.length Javascript_data.cases in
  Printf.printf "%d/%d pinned Lezer JavaScript cases passed\n%!" count count;
  List.iter
    (fun (top, text, expected, expected_positions) ->
      let configured = Parse.configure ~top ~strict:true parser in
      check_tree top configured text expected expected_positions)
    Javascript_data.top_rules;
  check_highlighting ();
  check_incremental ();
  Printf.printf "Lezer JavaScript top rules, highlighting and incremental reuse passed\n%!"
