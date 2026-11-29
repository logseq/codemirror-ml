open Codemirror_perf

external now : unit -> float = "codemirror_perf_monotonic_now"

let word_bytes = float_of_int (Sys.word_size / 8)

let allocated_bytes () =
  let minor, promoted, major = Gc.counters () in
  (minor +. major -. promoted) *. word_bytes

let live_bytes root =
  Gc.full_major ();
  let stats = Gc.stat () in
  ignore (Sys.opaque_identity root);
  float_of_int stats.live_words *. word_bytes

let () =
  Bench.main ~argv:Sys.argv
    {
      backend = "native";
      now;
      allocated_bytes = Some allocated_bytes;
      heap_probe = Some { live_bytes };
    }
    Codemirror_perf_cases.all
