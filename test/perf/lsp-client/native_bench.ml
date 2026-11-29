let bench label setup count =
  List.iter
    (fun (size, files) ->
      let run = setup ~size ~files in
      Gc.full_major ();
      let allocated = Gc.allocated_bytes () and start = Sys.time () in
      let payload = run count in
      let elapsed = Sys.time () -. start
      and allocated = Gc.allocated_bytes () -. allocated in
      Printf.printf
        "Native %s size=%d files=%d edits/s=%.0f allocated B/edit=%.1f payload \
         B/edit=%.1f\n"
        label size files
        (float_of_int count /. elapsed)
        (allocated /. float_of_int count)
        (float_of_int payload /. float_of_int count))
    Lsp_workload.sizes

let () =
  bench "workspace" Lsp_workload.setup Lsp_workload.iterations;
  bench "editor" Lsp_workload.setup_editor 2000
