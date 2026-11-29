let run_suite label cases =
  List.iter
    (fun (name, run) ->
      try run () with exn -> failwith (name ^ ": " ^ Printexc.to_string exn))
    cases;
  Printf.printf "%s: %d passed\n" label (List.length cases)

let run () =
  run_suite "Upstream HeightMap" Test_height_map.cases;
  run_suite "View layout invariants" Height_map_invariants.cases
