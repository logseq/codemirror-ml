let () =
  Autocomplete_fixtures.Test_completion.run_tests ();
  Autocomplete_fixtures.Test_completion_match.run_tests ();
  Autocomplete_fixtures.Test_snippet.run_tests ()
