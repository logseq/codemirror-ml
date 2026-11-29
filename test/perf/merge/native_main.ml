let now_ms () = Unix.gettimeofday () *. 1_000.
let () = Merge_perf.run ~allocated_bytes:Gc.allocated_bytes ~now_ms ()
