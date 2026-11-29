let measure_allocations run =
  let before = Gc.allocated_bytes () in
  run ();
  Gc.allocated_bytes () -. before

let () =
  print_endline "Native";
  Regexp_bench_core.run ~now:Unix.gettimeofday ~collect:Gc.full_major
    ~measure_allocations ~memory_label:"OCaml bytes allocated"
