let () =
  List.iter
    (fun (size, files) ->
      let run = Lsp_workload.setup ~size ~files in
      let count = Lsp_workload.iterations in
      Gc.full_major ();
      let allocated = Gc.allocated_bytes () and start = Sys.time () in
      let payload = run count in
      let elapsed = Sys.time () -. start
      and allocated = Gc.allocated_bytes () -. allocated in
      Printf.printf
        "Native size=%d files=%d edits/s=%.0f allocated B/edit=%.1f payload \
         B/edit=%.1f\n"
        size files
        (float_of_int count /. elapsed)
        (allocated /. float_of_int count)
        (float_of_int payload /. float_of_int count))
    Lsp_workload.sizes
