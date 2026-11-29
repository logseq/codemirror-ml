external now_ms : unit -> float = "now" [@@mel.scope "performance"]
external collect : unit -> unit = "gc"
external start_sampling : unit -> unit = "cmRegexpBenchStartSampling"
external stop_sampling : unit -> float = "cmRegexpBenchStopSampling"

let measure_allocations run =
  start_sampling ();
  run ();
  stop_sampling ()

let () =
  print_endline "Melange (Node)";
  Regexp_bench_core.run
    ~now:(fun () -> now_ms () /. 1000.)
    ~collect ~measure_allocations ~memory_label:"V8 sampled allocation bytes"
