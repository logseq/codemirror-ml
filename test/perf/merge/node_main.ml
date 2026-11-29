external now_ms : unit -> float = "now" [@@mel.scope "performance"]

let () = Merge_perf.run ~now_ms ()
