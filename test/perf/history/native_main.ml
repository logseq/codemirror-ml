let now_ms () = Unix.gettimeofday () *. 1_000.
let retained_bytes () = float (Gc.stat ()).live_words *. float (Sys.word_size / 8)
let () = History_perf.Bench.run ~now_ms ~collect:Gc.full_major
    ~allocated_bytes:Gc.allocated_bytes ~retained_bytes ()
