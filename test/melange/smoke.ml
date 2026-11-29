module type Library = sig end

let () =
  let libraries : (module Library) list =
    [
      (module Codemirror_ml_core);
      (module Codemirror_ml_view_model);
      (module Codemirror_ml_melange);
    ]
  in
  ignore libraries;
  print_endline "codemirror-ml Melange smoke passed"
