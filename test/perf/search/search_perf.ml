let () =
  print_endline "case,size,iterations,seconds,bytes_per_op";
  Array.iter
    (fun (name, scales) ->
      Array.iter (fun (size, iterations) ->
          let prepared = Search_workloads.prepare name size in
          Search_workloads.run prepared (Search_workloads.warmup_iterations iterations);
          Gc.full_major ();
          let started = Unix.gettimeofday () in
          let before = Gc.allocated_bytes () in
          Search_workloads.run prepared iterations;
          let bytes_per_op = (Gc.allocated_bytes () -. before) /. float iterations in
          let seconds = Unix.gettimeofday () -. started in
          Printf.printf "%s,%d,%d,%.6f,%.2f\n%!" name size iterations seconds bytes_per_op)
        scales)
    Search_workloads.catalog
