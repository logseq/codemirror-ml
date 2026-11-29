open Lezer_common

let check_cases parser cases =
  let strict_parser = Lezer_lr.Parse.configure ~strict:true parser in
  List.iter
    (fun (name, (text, strict, expected_tree, expected_positions)) ->
      let parser = if strict then strict_parser else parser in
      let tree = Lezer_lr.Parse.parse parser (Input.of_text (Input.Text.of_wtf8 text)) in
      let actual_tree = Tree.to_string tree in
      if actual_tree <> expected_tree then
        failwith (Printf.sprintf "%s: expected %s, got %s" name expected_tree actual_tree);
      let positions = Buffer.create (String.length expected_positions) in
      Tree.iterate tree ~enter:(fun node ->
          if Buffer.length positions > 0 then Buffer.add_char positions ' ';
          Printf.bprintf positions "%d:%d" (Tree_cursor.from node)
            (Tree_cursor.to_ node);
          true);
      let actual_positions = Buffer.contents positions in
      if actual_positions <> expected_positions then
        failwith
          (Printf.sprintf "%s: expected positions %s, got %s" name
             expected_positions actual_positions))
    cases

let check_workspace_grammars () =
  let parser = Lezer_lr.Parse.configure ~strict:true Lezer_grammar.parser in
  List.iter
    (fun (name, text) ->
      try
        ignore (Lezer_lr.Parse.parse parser (Input.of_text (Input.Text.of_wtf8 text)))
      with Lezer_lr.Parse.Syntax_error pos ->
        failwith (Printf.sprintf "%s: syntax error at %d" name pos))
    Grammar_data.workspace_grammars

let () =
  List.iter
    (fun (name, parser, cases) ->
      check_cases parser cases;
      let count = List.length cases in
      Printf.printf "%d/%d pinned %s parser cases passed\n%!"
        count count name)
    [
      ("@lezer/json", Lezer_json.parser, Grammar_data.json);
      ("@lezer/java", Lezer_java.parser, Grammar_data.java);
      ("@lezer/lezer", Lezer_grammar.parser, Grammar_data.lezer);
    ];
  check_workspace_grammars ();
  Printf.printf "%d pinned sibling grammar strict parses passed\n%!"
    (List.length Grammar_data.workspace_grammars)
