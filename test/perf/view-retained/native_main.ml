module Workload = View_retained_perf.Workload

let () =
  let mode = Sys.argv.(1) in
  let run = Workload.prepare mode in
  Gc.full_major ();
  let bytes = Gc.allocated_bytes () in
  let start = Unix.gettimeofday () in
  let shared = run () in
  let elapsed = (Unix.gettimeofday () -. start) *. 1_000. in
  let allocated = Gc.allocated_bytes () -. bytes in
  Printf.printf
    "native %s: %d updates, %.2f ms, %.0f allocated bytes, %d shared root tiles\n"
    mode Workload.updates elapsed allocated shared
