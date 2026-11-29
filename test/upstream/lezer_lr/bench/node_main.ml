external now : unit -> float = "now" [@@mel.scope "performance"]
external start_sampling : unit -> unit = "cmLrBenchStartSampling"
external stop_sampling : unit -> float = "cmLrBenchStopSampling"

let allocated run =
  start_sampling ();
  run ();
  stop_sampling ()

let () =
  Lr_work.run
    ~now:(fun () -> now () /. 1000.)
    ~allocated ~allocation_label:"V8 sampled allocation"
