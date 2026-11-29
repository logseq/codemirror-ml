let run ~now_ms =
  Test_diff.run ~now_ms;
  Test_chunk.run ();
  Test_navigation.run ();
  print_endline
    "merge chunk: 12 upstream fixtures + 2 UTF-16 incremental tests passed"
