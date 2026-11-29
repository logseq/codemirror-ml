let run ~now_ms =
  Test_diff.run ~now_ms;
  Test_chunk.run ();
  print_endline
    "merge chunk: 12 upstream fixtures + 2 UTF-16 incremental tests passed";
  Test_merge_view_common.run ();
  Test_split_view.run ();
  print_endline "merge views: 4 split source-derived contracts passed";
  Test_unified_view.run ()
