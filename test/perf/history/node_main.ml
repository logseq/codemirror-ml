type memory
external now_ms : unit -> float = "now" [@@mel.scope "performance"]
external collect : unit -> unit = "gc" [@@mel.scope "global"]
external memory_usage : unit -> memory = "memoryUsage" [@@mel.scope "process"]
external heap_used : memory -> float = "heapUsed" [@@mel.get]
let retained_bytes () = heap_used (memory_usage ())
let () = History_perf.Bench.run ~now_ms ~collect ~retained_bytes ()
