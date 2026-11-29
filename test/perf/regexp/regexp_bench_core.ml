module R = Codemirror_regexp

let subject size =
  Array.init size (fun i -> if i mod 1024 = 10 then 0x78 else 0x61)
  |> R.Utf16.of_code_units

let run ~now ~collect ~measure_allocations ~memory_label =
  let regexp =
    match R.compile ~flags:"gu" (R.Utf16.of_code_units [| 0x78 |]) with
    | Ok regexp -> regexp
    | Error _ -> failwith "benchmark regexp did not compile"
  in
  let first_match text =
    match fst (R.exec regexp text) with
    | Some matched when (R.span matched).start = 10 -> 1
    | _ -> failwith "benchmark received an unexpected match"
  in
  let measure label ~units ~iterations run =
    let repeat () =
      let matches = ref 0 in
      for _ = 1 to iterations do
        matches := !matches + run ()
      done;
      !matches
    in
    collect ();
    let start = now () in
    let matches = repeat () in
    let elapsed = now () -. start in
    collect ();
    let bytes = measure_allocations (fun () -> ignore (repeat ())) in
    let mib_per_second = float_of_int (units * iterations) /. 1048576. /. elapsed in
    Printf.printf "%s: %.1f Mi code units/s, %.0f %s/op, %d matches\n%!"
      label mib_per_second (bytes /. float_of_int iterations) memory_label matches
  in
  List.iter
    (fun size ->
      let text = subject size in
      ignore (first_match text);
      measure (Printf.sprintf "cached scan of %d code units" size) ~units:size
        ~iterations:32 (fun () -> Seq.length (R.find_all regexp text));
      let start = size / 2 in
      measure (Printf.sprintf "fresh 256-unit view of %d code units" size)
        ~units:256 ~iterations:4000 (fun () ->
          R.Utf16.sub text ~start ~stop:(start + 256) |> first_match))
    [ 1 lsl 20; 4 lsl 20 ]
