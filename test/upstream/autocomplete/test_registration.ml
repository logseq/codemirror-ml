let registration =
  ("autocomplete works", fun () ->
      Test_completion.run_tests ();
      Test_snippet.run_tests ())

let run () = snd registration ()
