open Codemirror_merge
module State = Codemirror_ml_state
module View = Codemirror_ml_view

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

let fixture_units line_count =
  Array.init
    ((line_count * line_width) - 1)
    (fun pos ->
      if pos mod line_width = line_width - 1 then 10
      else Char.code 'a' + (pos lxor (pos lsr 8) mod 26))

let other_edits line_count =
  [
    ((10 * line_width) + 11, '!'); (((line_count - 11) * line_width) + 11, '?');
  ]

let update_edits line_count =
  List.map
    (fun relative_line ->
      ((((line_count / 2) + relative_line) * line_width) + 11, '#'))
    [ -101; 0; 93 ]

let adapter_fixture line_count =
  let units = fixture_units line_count in
  let changed edits =
    let copy = Array.copy units in
    List.iter (fun (pos, char) -> copy.(pos) <- Char.code char) edits;
    Utf16.of_units copy
  in
  let a = Utf16.of_units units in
  let b = changed (other_edits line_count) in
  let previous = Compute.build a b in
  let workloads =
    List.map
      (fun ((pos, _) as edit) ->
        let range : Chunk.changed_range =
          { from_old = pos; to_old = pos + 1; from_new = pos; to_new = pos + 1 }
        in
        let changes =
          Chunk.change_desc ~old_length:(Utf16.length a)
            ~iter_changed_ranges:(fun visit -> visit range)
        in
        let a = changed [ edit ] in
        ( (fun () -> Compute.update_a previous ~a ~b ~changes),
          fun () -> Compute.build a b ))
      (update_edits line_count)
  in
  (Utf16.length b, previous, workloads)

let state_fixture line_count =
  let a = State.Text.of_string (Utf16.of_units (fixture_units line_count)) in
  let apply edits =
    let spec (from, char) =
      State.Change_set.Edit
        {
          from;
          to_ = Some (from + 1);
          insert = Some (String (Utf16.of_utf8 (String.make 1 char)));
        }
    in
    let edits = State.Change_set.Specs (List.map spec edits) in
    let set = State.Change_set.of_spec ~length:(State.Text.length a) edits in
    (State.Change_set.apply set a, State.Change_set.desc set)
  in
  let b, _ = apply (other_edits line_count) in
  let previous = Chunk.build a b in
  let workloads =
    List.map
      (fun edit ->
        let a, changes = apply [ edit ] in
        ( (fun () -> Chunk.update_a previous ~a ~b ~changes),
          fun () -> Chunk.build a b ))
      (update_edits line_count)
  in
  (State.Text.length b, previous, workloads)

let require condition message = if not condition then failwith message

let verify ~slice_counts previous (update, build) =
  Text.reset ();
  let updated = update () in
  let volume = !Text.sliced_units in
  if slice_counts then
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

let measure ?allocated_bytes ~now_ms ~slice_counts name iterations operation =
  Text.reset ();
  let allocated_before = Option.map (fun bytes -> bytes ()) allocated_bytes in
  let started = now_ms () in
  for _ = 1 to iterations do
    ignore (operation ())
  done;
  let elapsed = now_ms () -. started in
  let allocated_after = Option.map (fun bytes -> bytes ()) allocated_bytes in
  let repetitions = float_of_int iterations in
  Printf.printf "%-8s %9.1f ops/s  %9.2f us/op" name
    (repetitions *. 1_000. /. elapsed)
    (elapsed *. 1_000. /. repetitions);
  if slice_counts then
    Printf.printf "  %7.0f UTF-16 units/op  %.1f slices/op"
      (float_of_int !Text.sliced_units /. repetitions)
      (float_of_int !Text.slice_calls /. repetitions);
  (match (allocated_before, allocated_after) with
  | Some before, Some after ->
      Printf.printf "  %.0f allocated bytes/op"
        ((after -. before) /. repetitions)
  | _ -> ());
  Printf.printf "\n%!"

let run_fixture ?allocated_bytes ~now_ms ~slice_counts name fixture =
  List.concat_map
    (fun line_count ->
      let length, previous, workloads = fixture line_count in
      let volumes = List.map (verify ~slice_counts previous) workloads in
      let update, build = List.nth workloads 1 in
      Printf.printf "%s, %d UTF-16 units per document, one-unit replacement\n"
        name length;
      measure ?allocated_bytes ~now_ms ~slice_counts "update_a"
        update_iterations update;
      measure ?allocated_bytes ~now_ms ~slice_counts "build" build_iterations
        build;
      volumes)
    [ 2_000; 20_000 ]

let check_long_line ?allocated_bytes ~now_ms width =
  let a =
    State.Text.of_lines
      [
        Utf16.of_utf8 "head";
        Utf16.of_utf8 (String.make width 'x');
        Utf16.of_utf8 "tail";
      ]
  in
  let from = 5 + (width / 2) in
  let spec =
    State.Change_set.Edit
      {
        from;
        to_ = Some (from + 1);
        insert = Some (String (Utf16.of_utf8 "!"));
      }
  in
  let set = State.Change_set.of_spec ~length:(State.Text.length a) spec in
  let b = State.Change_set.apply set a in
  let changes = State.Change_set.desc set in
  let previous = Chunk.build a a in
  let update () = Chunk.update_b previous ~a ~b ~changes in
  (match update () with
  | [ chunk ] ->
      require
        (chunk.from_a = 5
        && chunk.to_a = width + 6
        && chunk.from_b = 5
        && chunk.to_b = width + 6)
        "incremental chunk bounds must cover the entire long line"
  | _ -> failwith "expected one chunk for the long line");
  require
    (update () = Chunk.build a b)
    "long-line incremental and full builds disagreed";
  (match allocated_bytes with
  | None -> ()
  | Some bytes ->
      let before = bytes () in
      ignore (update ());
      let allocated = bytes () -. before in
      require (allocated < 65_536.)
        "incremental update allocated more than 64 KiB for a local long-line \
         edit");
  Printf.printf "State.Text, %d-unit line, one-unit replacement\n" width;
  measure ?allocated_bytes ~now_ms ~slice_counts:false "update_b"
    update_iterations update

let check_editor_diff_window () =
  let line_count = 20_000 in
  let original =
    State.Text.of_string (Utf16.of_units (fixture_units line_count))
  in
  let replacement (from, char) =
    State.Change_set.Edit
      {
        from;
        to_ = Some (from + 1);
        insert = Some (String (Utf16.of_utf8 (String.make 1 char)));
      }
  in
  let edited =
    let changes =
      State.Change_set.of_spec
        ~length:(State.Text.length original)
        (State.Change_set.Specs (List.map replacement (other_edits line_count)))
    in
    State.Change_set.apply changes original
  in
  let total_units = ref 0 in
  let override a b =
    total_units := !total_units + Utf16.length a + Utf16.length b;
    (Diff.diff a b).changes
  in
  let diff_config = Diff.config ~override () in
  let edit = replacement (List.nth (update_edits line_count) 1) in
  let check name view =
    let chunks () =
      match Merge_state.get_chunks (View.Editor_view.state view) with
      | Some (chunks, Some B) -> chunks
      | _ -> failwith (name ^ " missing comparison")
    in
    let before = chunks () in
    total_units := 0;
    (match
       View.Editor_view.dispatch_specs view
         [ State.Transaction.spec ~changes:edit () ]
     with
    | Ok () -> ()
    | Error _ -> failwith (name ^ " failed to dispatch localized edit"));
    require
      (!total_units > 0 && !total_units <= 4_002)
      (Printf.sprintf "%s used %d diff input units for a local edit" name
         !total_units);
    (match (before, chunks ()) with
    | [ first; last ], [ first_after; _; last_after ] ->
        require
          (first == first_after && last == last_after)
          (name ^ " lost the identity of unaffected chunks")
    | _ -> failwith (name ^ " did not install the expected chunks"));
    Printf.printf "%s localized dispatch: %d UTF-16 diff input units\n%!" name
      !total_units
  in
  let unified =
    View.Editor_view.create ~doc:(State.Change_set.Text edited)
      ~extensions:
        (Unified.unified_merge_view ~original:(State.Change_set.Text original)
           ~diff_config ())
      ()
  in
  Fun.protect
    ~finally:(fun () -> ignore (View.Editor_view.destroy unified))
    (fun () -> check "Unified Merge" unified);
  let config = Merge_view.config ~diff_config () in
  let editor doc =
    Merge_view.editor_config ~doc:(State.Change_set.Text doc) ()
  in
  let split =
    Merge_view.create ~config ~a:(editor original) ~b:(editor edited) ()
  in
  Fun.protect
    ~finally:(fun () -> Merge_view.destroy split)
    (fun () -> check "Split Merge" (Merge_view.b split))

let run ?allocated_bytes ~now_ms () =
  ignore
    (run_fixture ?allocated_bytes ~now_ms ~slice_counts:false "State.Text"
       state_fixture);
  let volumes =
    run_fixture ?allocated_bytes ~now_ms ~slice_counts:true
      "Instrumented adapter" adapter_fixture
  in
  let volume = List.hd volumes in
  require
    (List.for_all (( = ) volume) volumes)
    "local slice volume changed across edit positions or document sizes";
  Printf.printf
    "State.Text and instrumented checks passed at all six edit positions.\n%!";
  List.iter (check_long_line ?allocated_bytes ~now_ms) [ 32_768; 1_048_576 ];
  check_editor_diff_window ()
