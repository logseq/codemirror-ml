let allocated run =
  let before = Gc.allocated_bytes () in
  run ();
  Gc.allocated_bytes () -. before

let () =
  Lr_work.run ~now:Unix.gettimeofday ~allocated ~allocation_label:"OCaml GC"
