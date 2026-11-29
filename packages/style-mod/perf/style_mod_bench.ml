open Style_mod

let make index =
  match
    create [ (".rule-" ^ string_of_int index, Some [ ("color", Value "red") ]) ]
  with
  | Ok style -> style
  | Error _ -> failwith "invalid benchmark style"

let allocated_bytes =
  match Sys.backend_type with
  | Native | Bytecode -> Gc.allocated_bytes
  | Other _ -> fun () -> 0.

let measure ~size ~iterations name action =
  let start = Sys.time () in
  let bytes = allocated_bytes () in
  for i = 1 to iterations do
    action i
  done;
  let bytes = allocated_bytes () -. bytes in
  let elapsed = Sys.time () -. start in
  Printf.printf "n=%d  %-15s  %10.1f mounts/s" size name
    (float iterations /. elapsed);
  match Sys.backend_type with
  | Native | Bytecode ->
      Printf.printf "  %12.1f B/mount\n" (bytes /. float iterations)
  | Other _ -> print_newline ()

let bench size =
  let styles = List.init size make in
  let first = [ List.hd styles ] in
  let reversed = List.rev styles in
  let registry = Registry.create () in
  ignore (Registry.mount registry styles);
  measure ~size ~iterations:200_000 "prefix no-op" (fun _ ->
      if (Registry.mount registry first).css_text <> None then
        failwith "unchanged prefix");
  measure ~size ~iterations:1_000 "full no-op" (fun _ ->
      if (Registry.mount registry styles).css_text <> None then
        failwith "unchanged registry");
  measure ~size ~iterations:250 "reverse order" (fun i ->
      match
        (Registry.mount registry (if i mod 2 = 0 then styles else reversed))
          .css_text
      with
      | Some _ -> ()
      | None -> failwith "expected reordered CSS")

let () = List.iter bench [ 1_000; 10_000 ]
