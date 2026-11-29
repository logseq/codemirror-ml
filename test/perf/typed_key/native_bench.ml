let measure label operations run =
  Gc.full_major ();
  let start_bytes = Gc.allocated_bytes () in
  let start_time = Unix.gettimeofday () in
  let result = run () in
  let elapsed = Unix.gettimeofday () -. start_time in
  let bytes = Gc.allocated_bytes () -. start_bytes in
  Printf.printf "%s %d ops %.0f ops/s %.2f allocated B/op\n%!" label operations
    (float operations /. elapsed)
    (bytes /. float operations);
  result

let () =
  let count, repeats =
    match Array.to_list Sys.argv with
    | [ _; count; repeats ] -> (int_of_string count, int_of_string repeats)
    | [ _ ] -> (100_000, 20)
    | _ -> failwith "Usage: native_bench [keys repeats]"
  in
  if count < 1 || repeats < 1 || count > max_int / repeats then
    invalid_arg "keys and repeats must give a positive operation count";
  let keys = measure "create" count (fun () -> Workload.create count) in
  let values = Workload.pack keys in
  let operations = count * repeats in
  let hits =
    measure "hit" operations (fun () -> Workload.hit keys values repeats)
  in
  let misses =
    measure "miss" operations (fun () -> Workload.miss values repeats)
  in
  if hits <> operations || misses <> operations then
    failwith "Unexpected typed key operation count"
