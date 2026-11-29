open Lezer_common

let check_case parser source expected_tree expected_spans =
  let input = Input.of_text (Input.Text.of_wtf8 source) in
  let tree = Lezer_lr.Parse.parse parser input in
  let shape = Tree.to_string tree in
  if shape <> expected_tree then
    failwith (Printf.sprintf "Expected tree %s, got %s" expected_tree shape);
  let spans = Buffer.create (String.length expected_spans) in
  Tree.iterate tree ~enter:(fun node ->
      if Buffer.length spans > 0 then Buffer.add_char spans ' ';
      Printf.bprintf spans "%d:%d" (Tree_cursor.from node) (Tree_cursor.to_ node);
      true);
  let spans = Buffer.contents spans in
  if spans <> expected_spans then
    failwith (Printf.sprintf "Expected span sequence %s, got %s" expected_spans spans)

let () =
  let parser = Lezer_rust.parser in
  let strict_parser = Lezer_lr.Parse.configure ~strict:true parser in
  let cases = Rust_cases_data.rust_cases in
  if List.length cases <> 217 then failwith "Unexpected Rust registration count";
  List.iter
    (fun (title, (source, strict, tree, spans)) ->
      try check_case (if strict then strict_parser else parser) source tree spans
      with exn -> failwith (title ^ ": " ^ Printexc.to_string exn))
    cases;
  Printf.printf "%d pinned @lezer/rust parser cases passed\n%!" (List.length cases)
