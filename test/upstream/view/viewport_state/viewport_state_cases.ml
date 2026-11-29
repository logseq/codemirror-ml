let run () =
  List.iter
    (fun (name, run) ->
      try run () with exn -> failwith (name ^ ": " ^ Printexc.to_string exn))
    (Upstream_cases.tests @ Supplemental_cases.tests)
