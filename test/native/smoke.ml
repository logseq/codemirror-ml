module type Library = sig end

let run_native () =
  let libraries : (module Library) list =
    [
      (module Codemirror_ml_core);
      (module Codemirror_ml_view_model);
      (module Codemirror_ml_native);
    ]
  in
  ignore libraries;
  Alcotest.(check bool) "native executable" true (Sys.backend_type = Sys.Native)

let () =
  Alcotest.run "codemirror-ml native"
    [ ("scaffold", [ Alcotest.test_case "Load libraries" `Quick run_native ]) ]
