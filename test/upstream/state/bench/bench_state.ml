open Codemirror_ml_state

let edits = 10_000

let bench_text ~lines =
  let line = Utf16.of_utf8 "the quick brown fox jumps over the lazy dog" in
  let original = Text.of_lines (List.init lines (fun _ -> line)) in
  let insert = Text.of_lines [ Utf16.of_utf8 "X" ] in
  let document = ref original in
  Gc.full_major ();
  let allocated_before = Gc.allocated_bytes () in
  let start = Unix.gettimeofday () in
  for edit = 0 to edits - 1 do
    let number = 1 + ((edit * 997) mod lines) in
    let line = Text.line !document number in
    let from = line.from + 8 in
    document := Text.replace !document ~from ~to_:(from + 1) insert
  done;
  let seconds = Unix.gettimeofday () -. start in
  let bytes = Gc.allocated_bytes () -. allocated_before in
  assert (Text.length !document = Text.length original);
  assert (Text.lines !document = Text.lines original);
  assert (not (Text.equal !document original));
  Printf.printf "Text editing | %d lines | %d edits | %.2f us/edit | %.0f bytes/edit\n%!"
    lines edits (1e6 *. seconds /. float edits) (bytes /. float edits)

let bench_compose ~edits_per_set =
  let length = 4 * edits_per_set in
  let insert = Change_set.String (Utf16.of_utf8 "X") in
  let changes shift =
    let specs =
      List.init edits_per_set (fun index ->
          let from = (4 * index) + shift in
          Change_set.Edit { from; to_ = Some (from + 1); insert = Some insert })
    in
    Change_set.of_spec ~length (Change_set.Specs specs)
  in
  let first = changes 0 and second = changes 2 in
  let iterations = 40 in
  let result = ref first in
  Gc.full_major ();
  let allocated_before = Gc.allocated_bytes () in
  let start = Unix.gettimeofday () in
  for _ = 1 to iterations do
    result := Change_set.compose first second
  done;
  let seconds = Unix.gettimeofday () -. start in
  let bytes = Gc.allocated_bytes () -. allocated_before in
  assert (Change_set.length !result = length);
  assert (Change_set.new_length !result = length);
  let processed_edits = float (2 * edits_per_set * iterations) in
  Printf.printf "Change composition | %d edits/set | %d iterations | %.2f us/edit | %.0f bytes/edit\n%!"
    edits_per_set iterations (1e6 *. seconds /. processed_edits) (bytes /. processed_edits)

let bench_split_long_line ~length =
  let original = Text.of_lines [ Utf16.of_utf8 (String.make length 'a') ] in
  let count = 256 in
  let insert = Change_set.String (Utf16.of_utf8 "\n") in
  let changes =
    List.init count (fun index ->
        let from = (index + 1) * (length / (count + 1)) in
        Change_set.Edit { from; to_ = None; insert = Some insert })
    |> fun specs -> Change_set.of_spec ~length (Change_set.Specs specs)
  in
  Gc.full_major ();
  let allocated_before = Gc.allocated_bytes () in
  let start = Unix.gettimeofday () in
  let result = Change_set.apply changes original in
  let seconds = Unix.gettimeofday () -. start in
  let bytes = Gc.allocated_bytes () -. allocated_before in
  assert (Text.length result = length + count);
  assert (Text.lines result = count + 1);
  Printf.printf "Split long line | %d units | %d edits | %.2f us/edit | %.0f bytes/edit\n%!"
    length count (1e6 *. seconds /. float count) (bytes /. float count)

let bench_facet_cache () =
  let computed = ref 0 and combined = ref 0 in
  let parity = Facet.define ~combine:(fun values ->
      incr combined;
      match values with [] -> 0 | value :: _ -> value)
      ~compare:Int.equal () in
  let document =
    Facet.compute parity [ Facet.doc ] (fun state ->
        incr computed;
        Text.length (Editor_state.doc state) mod 2)
  in
  let state = Editor_state.create ~extensions:document () in
  let empty = Transaction.spec () in
  let edit =
    Transaction.spec
      ~changes:(Change_set.Edit
          { from = 0; to_ = None; insert = Some (Change_set.String (Utf16.of_utf8 "ab")) })
      ()
  in
  let update state spec = Transaction.state (Editor_state.update state [spec]) in
  let edits = 1_000 in
  let state = ref state in
  for _ = 1 to edits do
    state := update !state empty;
    state := update !state edit
  done;
  assert (!computed = edits + 1);
  assert (!combined = 2);
  assert (Editor_state.facet !state parity = 0);
  Printf.printf "Facet cache | %d updates | %d provider evaluations | %d combinations including default\n%!"
    (edits * 2) !computed !combined

let bench_overlapping_ranges ~count =
  let value = Range_value.create () in
  let ranges = List.init count (fun from -> Range.create ~from ~to_:count value) in
  Gc.full_major ();
  let allocated_before = Gc.allocated_bytes () in
  let start = Unix.gettimeofday () in
  let set = Range_set.of_ranges ranges in
  let seconds = Unix.gettimeofday () -. start in
  let bytes = Gc.allocated_bytes () -. allocated_before in
  assert (Range_set.size set = count);
  Printf.printf "Overlapping ranges | %d ranges | %.2f us/range | %.0f bytes/range\n%!"
    count (1e6 *. seconds /. float count) (bytes /. float count)

let () =
  bench_text ~lines:4_096;
  bench_text ~lines:65_536;
  bench_compose ~edits_per_set:1_024;
  bench_compose ~edits_per_set:8_192;
  bench_split_long_line ~length:65_536;
  bench_split_long_line ~length:524_288;
  bench_overlapping_ranges ~count:1_024;
  bench_overlapping_ranges ~count:8_192;
  bench_facet_cache ()
