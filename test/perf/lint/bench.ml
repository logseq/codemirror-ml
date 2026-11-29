open Codemirror_ml_lint.Lint

let measure ~allocated_bytes ~name ~iterations run =
  for _ = 1 to 3 do ignore (run ()) done;
  let bytes_before = allocated_bytes () in
  let started = Sys.time () in
  let checksum = ref 0 in
  for _ = 1 to iterations do
    checksum := !checksum + run ()
  done;
  let elapsed = Sys.time () -. started in
  Printf.printf "%s: %.0f ops/s" name (float_of_int iterations /. elapsed);
  (match bytes_before, allocated_bytes () with
   | Some before, Some after ->
     Printf.printf ", %.0f allocated bytes/op" ((after -. before) /. float_of_int iterations)
   | _ -> ());
  Printf.printf ", checksum %d\n%!" !checksum

let diagnostic from to_ =
  match create ~severity:Warning ~message:"warning" { from; to_ } with
  | Ok diagnostic -> diagnostic
  | Result.Error Invalid_range -> failwith "invalid diagnostic workload"

let document = { length = 10_000_000; is_line_break = (fun _ -> false) }

let local_insert count =
  let reports = List.init count (fun index -> diagnostic (index * 4) (index * 4 + 2)) in
  let stored = replace ~document reports in
  let at = (count / 2 * 4) + 1 in
  let positions = ref 0 and touches = ref 0 in
  let map_pos side pos =
    incr positions;
    if pos > at || (pos = at && side = After) then pos + 1 else pos
  in
  let touches_range { from; to_ } =
    incr touches;
    if from <= at && at <= to_ then Touched else Untouched
  in
  let change = { map_pos; touches_range; track_deleted = (fun side pos -> Some (map_pos side pos)) } in
  let run () = diagnostic_count (map change stored) in
  if run () <> count || !positions > 550 || !touches > 24 then
    failwith "localized lint mapping exceeded its expected footprint";
  Printf.printf "local insert over %d markers: %d position mappings, %d range queries\n%!"
    count !positions !touches;
  run

let dense_iter count =
  let reports = List.init count (fun index -> diagnostic index (count + index + 1)) in
  let stored = replace ~document reports in
  fun () ->
    let checksum = ref 0 in
    iter stored (fun { current; _ } -> checksum := !checksum + current.to_ - current.from);
    !checksum

let run ~allocated_bytes =
  measure ~allocated_bytes ~name:"map one insertion (4,096 markers)" ~iterations:1_000
    (local_insert 4_096);
  measure ~allocated_bytes ~name:"map one insertion (32,768 markers)" ~iterations:1_000
    (local_insert 32_768);
  measure ~allocated_bytes ~name:"iterate 512 densely overlapping diagnostics" ~iterations:10
    (dense_iter 512)
