let () =
  let allocated_bytes () = None in
  Autocomplete_perf.Bench.run ~allocated_bytes;
  Autocomplete_perf.Bench_filter.run ~allocated_bytes
