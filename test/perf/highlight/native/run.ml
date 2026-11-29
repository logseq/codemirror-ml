let () =
  Highlight_perf.run
    ~now_ms:(fun () -> 1000. *. Unix.gettimeofday ())
    ~allocated_bytes:Gc.allocated_bytes ()
