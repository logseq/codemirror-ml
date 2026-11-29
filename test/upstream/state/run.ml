let run cases =
  let failures =
    List.filter_map
      (fun (name, check) ->
        match check () with
        | () ->
            Printf.printf "PASS %s\n%!" name;
            None
        | exception exn ->
            Printf.eprintf "FAIL %s: %s\n%!" name (Printexc.to_string exn);
            Some name)
      cases
  in
  let total = List.length cases in
  let failed = List.length failures in
  Printf.printf "%d/%d State tests passed\n%!" (total - failed) total;
  if failed <> 0 then failwith "State conformance tests failed"

let all () =
  run
    (List.concat
       [ Test_text.cases; Test_change.cases; Test_selection.cases; Test_range_set.cases;
         Test_char_category.cases; Test_facet.cases; Test_editor_state.cases;
         Test_config.cases ])
