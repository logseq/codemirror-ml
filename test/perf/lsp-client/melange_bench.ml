external now : unit -> float = "now" [@@mel.scope "performance"]
external gc : unit -> unit = "gc" [@@mel.scope "globalThis"]
external start_sampling : unit -> unit = "cmBenchStartSampling"
external stop_sampling : unit -> float = "cmBenchStopSampling"

let () =
  List.iter
    (fun (size, files) ->
      let run = Lsp_workload.setup ~size ~files in
      let count = Lsp_workload.iterations in
      gc ();
      let start = now () in
      let payload = run count in
      let elapsed = (now () -. start) /. 1000. in
      gc ();
      start_sampling ();
      ignore (run count);
      let allocated = stop_sampling () in
      Printf.printf
        "Melange size=%d files=%d edits/s=%.0f sampled B/edit=%.1f payload \
         B/edit=%.1f\n"
        size files
        (float_of_int count /. elapsed)
        (allocated /. float_of_int count)
        (float_of_int payload /. float_of_int count))
    Lsp_workload.sizes
