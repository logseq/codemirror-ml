let measure prepared iterations =
  View_workloads.run prepared (View_workloads.warmup_iterations iterations);
  Gc.full_major ();
  let started = Unix.gettimeofday () in
  let before = Gc.allocated_bytes () in
  View_workloads.run prepared iterations;
  let allocated = Gc.allocated_bytes () -. before in
  let elapsed = Unix.gettimeofday () -. started in
  (elapsed, allocated /. float iterations)

let () =
  let selected_case = ref None and selected_size = ref None in
  let iterations_override = ref None in
  let options =
    [
      ( "--case",
        Arg.String (fun name -> selected_case := Some name),
        "NAME Run one named workload" );
      ( "--size",
        Arg.Int (fun n -> selected_size := Some n),
        "N Run one listed size" );
      ( "--iterations",
        Arg.Int (fun n -> iterations_override := Some n),
        "N Override the batch length" );
    ]
  in
  let usage = "view_perf [--case NAME] [--size N] [--iterations N]" in
  Arg.parse options
    (fun arg -> raise (Arg.Bad ("Unexpected argument " ^ arg)))
    usage;
  let fail message =
    prerr_endline message;
    Arg.usage options usage;
    exit 2
  in
  let matches selected value =
    Option.fold ~none:true ~some:(( = ) value) selected
  in
  let workloads =
    Array.to_list View_workloads.catalog
    |> List.filter (fun (name, _) -> matches !selected_case name)
  in
  if workloads = [] then fail "Unknown workload";
  if Option.fold ~none:false ~some:(fun n -> n <= 0) !iterations_override then
    fail "--iterations must be positive";
  if
    not
      (List.exists
         (fun (_, scales) ->
           Array.exists (fun (size, _) -> matches !selected_size size) scales)
         workloads)
  then fail "--size must be a listed size for the selected workload(s)";
  print_endline
    "case,size,iterations,seconds,ops_per_second,bytes_per_op,allocation_growth_vs_smallest,allocation_samples";
  List.iter
    (fun (name, scales) ->
      let baseline = ref None in
      Array.iteri
        (fun index (size, default_iterations) ->
          if matches !selected_size size then (
            let iterations =
              Option.value !iterations_override ~default:default_iterations
            in
            let elapsed, bytes_per_op =
              measure (View_workloads.prepare name size) iterations
            in
            if index = 0 && bytes_per_op > 0. then baseline := Some bytes_per_op;
            let growth =
              match !baseline with
              | None -> ""
              | Some smallest -> Printf.sprintf "%.3f" (bytes_per_op /. smallest)
            in
            let throughput =
              if elapsed > 0. then
                Printf.sprintf "%.2f" (float iterations /. elapsed)
              else ""
            in
            Printf.printf "%s,%d,%d,%.6f,%s,%.2f,%s,\n%!" name size iterations
              elapsed throughput bytes_per_op growth))
        scales)
    workloads
