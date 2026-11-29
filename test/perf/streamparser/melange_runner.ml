module Bench = Streamparser_bench

let settings = (Bench.small, Bench.large, Bench.repeats, Bench.samples, Bench.max_time_ratio)

let workloads length =
  Bench.workloads length
  |> List.map (fun (name, workload) -> (name, fun () -> Bench.run workload))
  |> Array.of_list
