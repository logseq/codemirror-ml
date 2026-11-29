open Lezer_common

let check_string message expected actual =
  if expected <> actual then
    failwith
      (Printf.sprintf "%s\nExpected: %s\nActual:   %s" message expected actual)

let tree_spans tree =
  let positions = Buffer.create 128 in
  Tree.iterate tree ~enter:(fun node ->
      if Buffer.length positions > 0 then Buffer.add_char positions ' ';
      Printf.bprintf positions "%d:%d" (Tree_cursor.from node)
        (Tree_cursor.to_ node);
      true);
  Buffer.contents positions

let check_tree expected_tree expected_positions tree =
  check_string "C++ tree" expected_tree (Tree.to_string tree);
  check_string "C++ UTF-16 spans" expected_positions (tree_spans tree)

let with_title title check =
  try check () with exn -> failwith (title ^ ": " ^ Printexc.to_string exn)

let parse ?fragments parser text =
  Lezer_lr.Parse.parse ?fragments parser
    (Input.of_text (Input.Text.of_wtf8 text))

(* Supplemental references from the pinned C++ JavaScript parser. *)
let raw_string_prefixes () =
  [
    ( {|const char* a = R"(a)"; auto b = LR"_(b)_"; auto c = uR"=(c)="; auto d = UR"-(d)-"; auto e = u8R"🚀(e)🚀";|},
      "Program(Declaration(const,PrimitiveType,InitDeclarator(PointerDeclarator(Identifier),RawString)),Declaration(auto,InitDeclarator(Identifier,RawString)),Declaration(auto,InitDeclarator(Identifier,RawString)),Declaration(auto,InitDeclarator(Identifier,RawString)),Declaration(auto,InitDeclarator(Identifier,RawString)))",
      "0:106 0:23 0:5 6:10 10:22 10:13 12:13 16:22 24:43 24:28 29:42 29:30 \
       33:42 44:63 44:48 49:62 49:50 53:62 64:83 64:68 69:82 69:70 73:82 \
       84:106 84:88 89:105 89:90 93:105" );
    ( {|auto x = R"bad delimiter(x)bad delimiter";|},
      "Program(Declaration(auto,InitDeclarator(Identifier,Identifier),⚠),ExpressionStatement(String))",
      "0:42 0:10 0:4 5:10 5:6 9:10 10:10 10:42 10:41" );
  ]
  |> List.iter (fun (source, shape, spans) ->
      parse Lezer_cpp.parser source |> check_tree shape spans)

let incremental_raw_string_recovery () =
  let valid = {|auto s = u8R"🚀(x)🛰")🚀";|} in
  let broken = {|auto s = u8R"🚀(x)🛰")🛰";|} in
  let parser = Lezer_cpp.parser in
  parse parser valid
  |> check_tree
       "Program(Declaration(auto,InitDeclarator(Identifier,RawString)))"
       "0:26 0:26 0:4 5:25 5:6 9:25";
  parse parser broken
  |> check_tree
       "Program(Declaration(auto,InitDeclarator(Identifier,RawString),⚠))"
       "0:26 0:26 0:4 5:26 5:6 9:26 26:26";
  let prefix =
    "void stable() {\n"
    ^ String.concat "" (List.init 512 (fun _ -> "  run();\n"))
    ^ "}\n"
  in
  let from = String.length prefix + 22 in
  let chunks text = prefix ^ text in
  let rec large_subtrees tree found =
    if Tree.length tree <= 1024 then found
    else
      Array.fold_left
        (fun found (_, child) ->
          match child with
          | Tree.Node subtree -> large_subtrees subtree found
          | Tree.Buffer _ -> found)
        (tree :: found) (Tree.children tree)
  in
  let reparse previous source =
    let fragments =
      Fragment.apply_changes
        (Fragment.add_tree previous)
        [ { from_a = from; to_a = from + 2; from_b = from; to_b = from + 2 } ]
    in
    let edited = parse ~fragments parser source in
    let fresh = parse parser source in
    check_tree (Tree.to_string fresh) (tree_spans fresh) edited;
    (* An open fragment rebuilds some ancestors even in the JavaScript
       parser, but the unchanged body reuses large subtrees. *)
    let old_subtrees = large_subtrees previous [] in
    let new_subtrees = large_subtrees edited [] in
    if
      not
        (List.exists
           (fun old -> List.exists (( == ) old) new_subtrees)
           old_subtrees)
    then failwith "No large C++ subtree was reused";
    edited
  in
  let initial = parse parser (chunks valid) in
  let broken_tree = reparse initial (chunks broken) in
  ignore (reparse broken_tree (chunks valid))

let supplemental_cpp_parser_cases =
  [
    ( "C++ reference: raw string prefixes and invalid delimiter",
      raw_string_prefixes );
    ( "C++ reference: UTF-16 raw string delimiter edit, recovery and reuse",
      incremental_raw_string_recovery );
  ]

let () =
  let parser = Lezer_cpp.parser in
  let strict = Lezer_lr.Parse.configure ~strict:true parser in
  List.iter
    (fun (title, (text, is_strict, shape, spans)) ->
      with_title title (fun () ->
          parse (if is_strict then strict else parser) text
          |> check_tree shape spans))
    Cpp_grammar_data.upstream_cpp_cases;
  Printf.printf "%d pinned Lezer C++ cases passed\n%!"
    (List.length Cpp_grammar_data.upstream_cpp_cases);
  List.iter
    (fun (title, check) -> with_title title check)
    supplemental_cpp_parser_cases;
  Printf.printf "%d supplemental C++ parser cases passed\n%!"
    (List.length supplemental_cpp_parser_cases)
