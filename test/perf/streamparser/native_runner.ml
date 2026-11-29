module Bench = Streamparser_bench

let measure length workload =
  Bench.run workload;
  let samples =
    Array.init Bench.samples (fun _ ->
        let before = Gc.allocated_bytes () in
        let start = Unix.gettimeofday () in
        Bench.run workload;
        let elapsed = Unix.gettimeofday () -. start in
        (elapsed, Gc.allocated_bytes () -. before))
  in
  Array.sort compare samples;
  let (elapsed, bytes) = samples.(Bench.samples / 2) in
  let throughput = float (length * Bench.repeats) /. elapsed /. 1_000_000. in
  (elapsed, throughput, bytes /. float Bench.repeats)

let () =
  List.iter2
    (fun (name, small) (_, large) ->
      let base, base_rate, base_bytes = measure Bench.small small in
      let big, big_rate, big_bytes = measure Bench.large large in
      let ratio = big /. base in
      Printf.printf
        "Native %s: %.1f / %.1f M code units/s, %.0f / %.0f allocated bytes per run, %.2fx time\n%!"
        name base_rate big_rate base_bytes big_bytes ratio;
      if ratio > Bench.max_time_ratio then failwith ("nonlinear scaling: " ^ name);
      if big_bytes > (12. *. base_bytes) +. 4096. then
        failwith ("nonlinear allocation: " ^ name))
    (Bench.workloads Bench.small) (Bench.workloads Bench.large)
