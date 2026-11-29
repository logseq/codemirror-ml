let run ~now_ms =
  Test_diff.run ~now_ms;
  Test_chunk.run ();
  print_endline "merge chunk: 12 tests passed"
