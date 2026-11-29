open Lezer_common
open Lezer_lr
open Static_support

let isolate_name = function
  | Node_prop.Ltr -> "ltr"
  | Node_prop.Rtl -> "rtl"
  | Node_prop.Auto -> "auto"

let snapshot tree =
  let lines = ref [] and depth = ref 0 in
  Tree_cursor.iterate
    ~enter:(fun cursor ->
      let node_type = Tree_cursor.node_type cursor in
      let list_prop prop = Option.map (String.concat ",") (Node_type.prop node_type prop) in
      let props =
        [
          ("closedBy", list_prop Node_prop.closed_by);
          ("openedBy", list_prop Node_prop.opened_by);
          ("group", list_prop Node_prop.group);
          ("isolate", Option.map isolate_name (Node_type.prop node_type Node_prop.isolate));
          ("highlight", Option.map (String.concat ",") (highlight_tags cursor));
        ]
        |> List.filter_map (fun (key, value) -> Option.map (fun v -> key ^ "=" ^ v) value)
      in
      let flags =
        String.concat ""
          [
            (if Node_type.is_top node_type then "t" else "");
            (if Node_type.is_skipped node_type then "s" else "");
            (if Node_type.is_error node_type then "e" else "");
          ]
      in
      let fields =
        [
          string_of_int !depth;
          string_of_int (Node_type.id node_type);
          string_of_int (Tree_cursor.from cursor);
          string_of_int (Tree_cursor.to_ cursor);
          (if flags = "" then "-" else flags);
          Tree_cursor.name cursor;
        ]
      in
      lines := String.concat " " (fields @ props) :: !lines;
      incr depth;
      true)
    ~leave:(fun _ -> decr depth)
    (Tree.cursor tree);
  assert (!depth = 0);
  List.rev !lines

let check_tree label expected actual =
  let rec compare_lines line expected actual =
    match (expected, actual) with
    | [], [] -> ()
    | wanted :: rest, got :: tail when String.equal wanted got ->
        compare_lines (line + 1) rest tail
    | _ ->
        let head = function [] -> "<end of tree>" | value :: _ -> value in
        failwith
          (Printf.sprintf "%s, node %d\nexpected: %s\nactual:   %s"
             label line (head expected) (head actual))
  in
  compare_lines 1 expected (snapshot actual)

let check_strict label parser input case =
  let result =
    try Ok (Parse.parse (Parse.configure ~strict:true parser) input)
    with Parse.Syntax_error pos -> Error pos
  in
  match (case.strict_error, result) with
  | None, Ok tree -> check_tree (label ^ " strict") case.golden tree
  | Some expected, Error actual when expected = actual -> ()
  | None, Error actual ->
      failwith (Printf.sprintf "%s: strict parsing failed at %d" label actual)
  | Some expected, Error actual ->
      failwith
        (Printf.sprintf "%s: expected strict failure at %d, got %d" label expected actual)
  | Some expected, Ok _ ->
      failwith (Printf.sprintf "%s: expected strict failure at %d" label expected)

let materialized_nodes tree =
  let nodes = ref [] in
  Tree_cursor.iterate
    ~enter:(fun cursor ->
      Option.iter (fun node -> nodes := node :: !nodes) (Tree_cursor.tree cursor);
      true)
    (Tree.cursor tree);
  !nodes

let check_edit label parser old_text old_tree { from; to_; replacement; changed_golden } =
  let text_slice from to_ = Input.Text.slice old_text ~from ~to_ |> Input.Text.to_wtf8 in
  let updated_text =
    text_slice 0 from ^ replacement ^ text_slice to_ (Input.Text.length old_text)
  in
  let updated_input = Input.of_text (Input.Text.of_utf8 updated_text) in
  let fresh = Parse.parse (Parse.configure ~strict:true parser) updated_input in
  check_tree (label ^ " edited fresh parse") changed_golden fresh;
  let to_b = from + Input.Text.length (Input.Text.of_utf8 replacement) in
  let fragments =
    Fragment.apply_changes ~min_gap:0 (Fragment.add_tree old_tree)
      [ { from_a = from; to_a = to_; from_b = from; to_b } ]
  in
  let reparsed = Parse.parse ~fragments parser updated_input in
  check_tree (label ^ " incremental") changed_golden reparsed;
  let before = materialized_nodes old_tree in
  let after = materialized_nodes reparsed in
  if not (List.exists (fun node -> List.exists (( == ) node) before) after) then
    failwith (label ^ ": no unchanged tree was reused")

let check_case asset raw case =
  let label = asset ^ " / " ^ case.name in
  let buffer_length = Option.map (fun _ -> 0) case.edit in
  let parser = Parse.configure ?top:case.top ?buffer_length raw in
  let text = Input.Text.of_utf8 case.doc in
  let input = Input.of_text text in
  let tree = Parse.parse parser input in
  check_tree label case.golden tree;
  check_strict label parser input case;
  Option.iter (check_edit label parser text tree) case.edit

let () =
  Static_fixtures.fixtures ()
  |> List.iter (fun (asset, spec, cases) ->
         match Parse.deserialize spec with
         | Error message -> failwith (asset ^ ": " ^ message)
         | Ok parser -> List.iter (check_case asset parser) cases)
