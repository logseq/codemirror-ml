let () = Lint_perf.Bench.run ~allocated_bytes:(fun () -> Some (Gc.allocated_bytes ()))
