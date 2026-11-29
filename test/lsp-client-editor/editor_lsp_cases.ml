let () =
  List.iter
    (fun (name, test) ->
      test ();
      Printf.printf "PASS %s\n%!" name)
    (Plugin_cases.cases @ Command_cases.cases @ Completion_cases.cases
   @ Tooltip_cases.cases)
