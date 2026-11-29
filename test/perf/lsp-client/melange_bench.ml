type memory_usage

external now : unit -> float = "now" [@@mel.scope "performance"]
external gc : unit -> unit = "gc" [@@mel.scope "globalThis"]

external memory_usage : unit -> memory_usage = "memoryUsage"
[@@mel.scope "process"]

external heap_used : memory_usage -> float = "heapUsed" [@@mel.get]

let () =
  List.iter
    (fun (size, files) ->
      let run = Lsp_workload.setup ~size ~files in
      let count = Lsp_workload.iterations in
      gc ();
      let heap = heap_used (memory_usage ()) and start = now () in
      let payload = run count in
      let elapsed = (now () -. start) /. 1000. in
      gc ();
      let retained = heap_used (memory_usage ()) -. heap in
      Printf.printf
        "Melange size=%d files=%d edits/s=%.0f retained heap delta B=%.0f \
         payload B/edit=%.1f\n"
        size files
        (float_of_int count /. elapsed)
        retained
        (float_of_int payload /. float_of_int count))
    Lsp_workload.sizes
