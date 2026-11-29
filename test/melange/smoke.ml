module type Library = sig end

let () =
  let libraries : (module Library) list =
    [
      (module Codemirror_ml_state);
      (module Codemirror_ml_view);
      (module Codemirror_ml_melange);
    ]
  in
  ignore libraries;
  print_endline "codemirror-ml Melange smoke passed"
