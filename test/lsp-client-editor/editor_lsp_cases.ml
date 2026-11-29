let () =
  List.iter
    (fun (name, test) ->
      test ();
      Printf.printf "PASS %s\n%!" name)
    Plugin_cases.cases
