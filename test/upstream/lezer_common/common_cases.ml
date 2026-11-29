let () =
  if Array.to_list Sys.argv |> List.mem "--benchmark" then
    Tree_cases.benchmark ()
  else (
    Tree_cases.run ();
    Mix_cases.run ();
    Parse_test.run ~make_tree:(fun length ->
        Lezer_common.Tree.make Lezer_common.Node_type.none [||] ~length);
    Invariants.run ())
