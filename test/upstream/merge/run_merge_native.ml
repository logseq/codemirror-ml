let () = Run_merge.run ~now_ms:(fun () -> Unix.gettimeofday () *. 1_000.)
