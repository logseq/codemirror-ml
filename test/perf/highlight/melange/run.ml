external now_ms : unit -> float = "now" [@@mel.scope "performance"]

let () = Highlight_perf.run ~now_ms ()
