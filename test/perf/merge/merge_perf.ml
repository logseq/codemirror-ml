open Codemirror_merge

let line_width = 41
let update_iterations = 2_000
let build_iterations = 12

module Text = struct
  type t = Utf16.t

  let slice_calls = ref 0
  let sliced_units = ref 0

  let reset () =
    slice_calls := 0;
    sliced_units := 0

  let length = Utf16.length

  let line_at doc pos =
    let from = pos - (pos mod line_width) in
    (from, min (length doc) (from + line_width - 1))

  let slice doc ~from ~to_ =
    let length = to_ - from in
    incr slice_calls;
    sliced_units := !sliced_units + length;
    Utf16.sub doc ~start:from ~length
end

module Compute = Chunk.Make (Text)

let fixture line_count =
  let units =
    Array.init
      ((line_count * line_width) - 1)
      (fun pos ->
        if pos mod line_width = line_width - 1 then 10
        else Char.code 'a' + (pos lxor (pos lsr 8) mod 26))
  in
  let changed offsets =
    let copy = Array.copy units in
    List.iter (fun (pos, char) -> copy.(pos) <- Char.code char) offsets;
    Utf16.of_units copy
  in
  let a = Utf16.of_units units in
  let b =
    changed
      [
        ((10 * line_width) + 11, '!');
        (((line_count - 11) * line_width) + 11, '?');
      ]
  in
  let previous = Compute.build a b in
  let edits =
    List.map
      (fun relative_line ->
        let pos = (((line_count / 2) + relative_line) * line_width) + 11 in
        let range : Chunk.changed_range =
          { from_old = pos; to_old = pos + 1; from_new = pos; to_new = pos + 1 }
        in
        let changes =
          Chunk.change_desc ~old_length:(Utf16.length a)
            ~iter_changed_ranges:(fun visit -> visit range)
        in
        (changed [ (pos, '#') ], changes))
      [ -101; 0; 93 ]
  in
  (b, previous, edits)

let require condition message = if not condition then failwith message

let verify ~update ~build previous =
  Text.reset ();
  let updated = update () in
  let volume = !Text.sliced_units in
  require
    (volume > 0 && volume <= 4_002)
    "isolated one-unit edit exceeded the two-document 1,000-unit window";
  (match (previous, updated) with
  | [ first; last ], [ first_after; _; last_after ] ->
      require
        (first == first_after && last == last_after)
        "unaffected chunks must retain physical identity"
  | _ -> failwith "expected two unaffected chunks and one new chunk");
  require (updated = build ()) "incremental and full builds disagreed";
  volume

let measure ?allocated_bytes ~now_ms name iterations operation =
  Text.reset ();
  let allocated_before = Option.map (fun bytes -> bytes ()) allocated_bytes in
  let started = now_ms () in
  for _ = 1 to iterations do
    ignore (operation ())
  done;
  let elapsed = now_ms () -. started in
  let allocated_after = Option.map (fun bytes -> bytes ()) allocated_bytes in
  let repetitions = float_of_int iterations in
  Printf.printf
    "%-8s %9.1f ops/s  %9.2f us/op  %7.0f UTF-16 units/op  %.1f slices/op" name
    (repetitions *. 1_000. /. elapsed)
    (elapsed *. 1_000. /. repetitions)
    (float_of_int !Text.sliced_units /. repetitions)
    (float_of_int !Text.slice_calls /. repetitions);
  (match (allocated_before, allocated_after) with
  | Some before, Some after ->
      Printf.printf "  %.0f allocated bytes/op"
        ((after -. before) /. repetitions)
  | _ -> ());
  Printf.printf "\n%!"

let run ?allocated_bytes ~now_ms () =
  let volumes =
    List.concat_map
      (fun line_count ->
        let b, previous, edits = fixture line_count in
        let workloads =
          List.map
            (fun (a, changes) ->
              let update () = Compute.update_a previous ~a ~b ~changes in
              let build () = Compute.build a b in
              (update, build))
            edits
        in
        let volumes =
          List.map
            (fun (update, build) -> verify ~update ~build previous)
            workloads
        in
        let update, build = List.nth workloads 1 in
        Printf.printf "%d UTF-16 units per document, one-unit replacement\n"
          (Utf16.length b);
        measure ?allocated_bytes ~now_ms "update_a" update_iterations update;
        measure ?allocated_bytes ~now_ms "build" build_iterations build;
        volumes)
      [ 2_000; 20_000 ]
  in
  let volume = List.hd volumes in
  require
    (List.for_all (( = ) volume) volumes)
    "local slice volume changed across edit positions or document sizes";
  Printf.printf "Checks passed for three edit positions at both sizes.\n%!"
