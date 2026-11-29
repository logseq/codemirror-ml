open Codemirror_unicode

let utf8 value = Result.get_ok (Utf16.of_utf8 value)

let measure name ~units ~iterations work =
  ignore (Sys.opaque_identity (work ()));
  Gc.full_major ();
  let start_bytes = Gc.allocated_bytes () in
  let start_time = Sys.time () in
  for _ = 1 to iterations do
    ignore (Sys.opaque_identity (work ()))
  done;
  let seconds = Sys.time () -. start_time in
  let bytes = Gc.allocated_bytes () -. start_bytes in
  let units = float_of_int units *. float_of_int iterations in
  Printf.printf "%-37s %10.2f M units/s %9.2f B/unit\n%!" name
    (units /. seconds /. 1e6)
    (bytes /. units)

let measure_indicators length =
  let text =
    Result.get_ok
      (Utf16.init
         ((length * 2) + 1)
         (fun i -> if i mod 2 = 0 then 0xd83c else 0xdde6))
  in
  let walk () =
    let text = Utf16.sub text 0 (length * 2) in
    let rec loop pos =
      if pos = Utf16.length text then pos
      else loop (Grapheme.find_cluster_break text pos)
    in
    loop 0
  in
  measure
    (Printf.sprintf "Grapheme RI run of %d" length)
    ~units:length ~iterations:(2_000_000 / length) walk

let () =
  let ascii_length = 1_048_576 in
  let ascii = utf8 (String.make ascii_length 'a') in
  let index = ref 0 in
  let next_offset () =
    index := (!index + 251) mod (ascii_length - 32);
    !index
  in
  measure "Utf16.get on 1 Mi-unit text" ~units:1 ~iterations:5_000_000
    (fun () -> Utf16.get ascii (next_offset ()));
  measure "Utf16.sub (32 units on 1 Mi)" ~units:1 ~iterations:5_000_000
    (fun () -> Utf16.sub ascii (next_offset ()) 32);
  measure_indicators 10_000;
  measure_indicators 40_000;
  let source = String.concat "" (List.init 32_768 (fun _ -> "AΣ’ Kṩﬀ가😀")) in
  let text = utf8 source in
  let units = Utf16.length text in
  measure "NFKD (mixed text)" ~units ~iterations:10 (fun () ->
      Normalize.nfkd text);
  measure "Lowercase (mixed text)" ~units ~iterations:10 (fun () ->
      Case.to_lowercase text);
  measure "Lowercase (already lowercase ASCII)" ~units:ascii_length
    ~iterations:20 (fun () -> Case.to_lowercase ascii);
  measure "UTF-8 to UTF-16 (mixed text)" ~units:(String.length source)
    ~iterations:20 (fun () -> Utf16.of_utf8 source);
  measure "UTF-16 to UTF-8 (mixed text)" ~units ~iterations:20 (fun () ->
      Utf16.to_utf8 text)
