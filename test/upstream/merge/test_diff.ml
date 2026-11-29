(* Port of @codemirror/merge's MIT-licensed test/test-diff.ts at
   d206cc871bf9f8bdaaa46e1030265da8bce468b5.
   Copyright (C) 2018-2022 by Marijn Haverbeke <marijn@haverbeke.berlin> and others. *)

open Codemirror_merge

let change from_a to_a from_b to_b : Diff.change =
  { from_a; to_a; from_b; to_b }

let show_changes changes =
  let show (c : Diff.change) =
    Printf.sprintf "(%d,%d,%d,%d)" c.from_a c.to_a c.from_b c.to_b
  in
  Printf.sprintf "[%s]" (String.concat "; " (List.map show changes))

let check_changes expected actual =
  if actual <> expected then
    failwith
      (Printf.sprintf "expected %s, got %s" (show_changes expected)
         (show_changes actual))

let check_precision expected actual =
  if actual <> expected then
    failwith (Printf.sprintf "expected precise=%b, got %b" expected actual)

let check_reconstruction a b changes =
  let len_a = Utf16.length a and len_b = Utf16.length b in
  let reconstructed = Array.make len_b 0 in
  let copy source start dest length =
    for i = 0 to length - 1 do
      reconstructed.(dest + i) <- Utf16.get source (start + i)
    done
  in
  let copy_unchanged from_a to_a from_b to_b =
    if to_a - from_a <> to_b - from_b then
      failwith "unchanged ranges have different lengths";
    copy a from_a from_b (to_a - from_a)
  in
  let advance (prev_a, prev_b) (c : Diff.change) =
    if
      c.from_a < prev_a || c.from_a > c.to_a || c.to_a > len_a
      || c.from_b < prev_b || c.from_b > c.to_b || c.to_b > len_b
    then failwith "unsorted or out-of-bounds change";
    copy_unchanged prev_a c.from_a prev_b c.from_b;
    copy b c.from_b c.from_b (c.to_b - c.from_b);
    (c.to_a, c.to_b)
  in
  let end_a, end_b = List.fold_left advance (0, 0) changes in
  copy_unchanged end_a len_a end_b len_b;
  if reconstructed <> Utf16.to_units b then
    failwith "changes did not reconstruct B"

let check_exact a b expected (result : Diff.result) =
  check_changes expected result.changes;
  check_reconstruction a b result.changes

(* xorshift32 with fixed seeds so native and Melange get the same corpus. *)
let random_int seed =
  let state = ref seed in
  fun bound ->
    let open Int32 in
    let x = logxor !state (shift_left !state 13) in
    let x = logxor x (shift_right_logical x 17) in
    let x = logxor x (shift_left x 5) in
    state := x;
    to_int (logand x 0x3fff_ffffl) mod bound

let random_word draw alphabet len =
  String.init len (fun _ -> alphabet.[draw (String.length alphabet)])

let check_generated seed index original changed check =
  let a = Utf16.of_utf8 original and b = Utf16.of_utf8 changed in
  try check a b
  with Failure reason ->
    failwith
      (Printf.sprintf "seed 0x%lx, case %d, A=%S, B=%S: %s" seed index original
         changed reason)

let close_to_minimal () =
  let seed = 0x5eed_1234l in
  let draw = random_int seed in
  for i = 0 to 999 do
    let len = (int_of_float (ceil (sqrt (float_of_int i))) * 5) + 5 in
    let original = random_word draw "  abcdefghij" len in
    let changed = Buffer.create len in
    let rec mutate pos kept inserted =
      if pos >= len then (kept, inserted)
      else
        let keep = min (1 + draw 10) (len - pos) in
        Buffer.add_substring changed original pos keep;
        let pos = pos + keep in
        let kept = kept + keep in
        if pos = len then (kept, inserted)
        else
          let insert = draw 5 in
          Buffer.add_string changed (String.make insert 'X');
          mutate (pos + draw 5) kept (inserted + insert)
    in
    let kept, inserted = mutate 0 0 0 in
    check_generated seed i original (Buffer.contents changed) (fun a b ->
        let { Diff.changes; _ } = Diff.diff a b in
        let deleted, added =
          List.fold_left
            (fun (deleted, added) (c : Diff.change) ->
              (deleted + c.to_a - c.from_a, added + c.to_b - c.from_b))
            (0, 0) changes
        in
        let margin = (len + 5) / 10 in
        if len - deleted < kept - margin || added > inserted + margin then
          failwith
            (Printf.sprintf
               "kept %d (expected at least %d), added %d (expected at most %d)"
               (len - deleted) (kept - margin) added (inserted + margin));
        check_reconstruction a b changes)
  done

let surrogate_pairs () =
  List.iter
    (fun (original, changed, expected) ->
      let a = Utf16.of_utf8 original and b = Utf16.of_utf8 changed in
      check_exact a b expected (Diff.diff a b))
    [
      ("🐶", "🐯", [ change 0 2 0 2 ]);
      ("👨🏽", "👩🏽", [ change 0 2 0 2 ]);
      ("👩🏼", "👩🏽", [ change 2 4 2 4 ]);
      ("🍏🍎", "🍎", [ change 0 2 0 0 ]);
      ("🍎", "🍏🍎", [ change 0 0 0 2 ]);
      ("x🍎", "x🍏🍎", [ change 1 1 1 3 ]);
      ("🍎x", "🍏🍎x", [ change 0 0 0 2 ]);
    ]

let random_input () =
  let seed = 0x5eed_5678l in
  let draw = random_int seed in
  for i = 0 to 1000 do
    (* The upstream generator's loop yields 100 units per word. *)
    let original = random_word draw "AAACGTT" 100 in
    let changed = random_word draw "AAACGTT" 100 in
    check_generated seed i original changed (fun a b ->
        check_reconstruction a b (Diff.diff a b).changes)
  done

let disjoint len =
  (Utf16.of_utf8 (String.make len 'a'), Utf16.of_utf8 (String.make len 'b'))

let check_disjoint a b precise (result : Diff.result) =
  check_exact a b [ change 0 (Utf16.length a) 0 (Utf16.length b) ] result;
  check_precision precise result.precise

let check_wall_clock ~now_ms a b config =
  let start = now_ms () in
  let result = Diff.diff ~config a b in
  let elapsed = now_ms () -. start in
  if elapsed >= 100. then failwith (Printf.sprintf "diff took %.1f ms" elapsed);
  check_disjoint a b false result

let scan_depth ~now_ms () =
  let a, b = disjoint 10_000 in
  let config = Diff.config ~scan_limit:500 () in
  check_wall_clock ~now_ms a b config

let timeout ~now_ms () =
  let a, b = disjoint 10_000 in
  let config = Diff.config ~timeout_ms:50 ~now_ms () in
  check_wall_clock ~now_ms a b config;
  let a, b = disjoint 10_000 in
  let reads = ref 0 in
  let now_ms () =
    incr reads;
    (* Start time, pre-search check, and initial depth check are on time. *)
    if !reads <= 3 then 100. else 151.
  in
  let config = Diff.config ~timeout_ms:50 ~now_ms () in
  check_disjoint a b false (Diff.diff ~config a b)

(* Interpret the pinned [A/B] fixtures as input strings and UTF-16 ranges. *)
let parse_fixture fixture =
  let len = String.length fixture in
  let a = Buffer.create len and b = Buffer.create len in
  let units text = Utf16.length (Utf16.of_utf8 text) in
  let rec parse offset pos_a pos_b changes =
    let open_at =
      match String.index_from_opt fixture offset '[' with
      | Some index -> index
      | None -> len
    in
    let shared = String.sub fixture offset (open_at - offset) in
    Buffer.add_string a shared;
    Buffer.add_string b shared;
    if open_at = len then List.rev changes
    else
      let slash = String.index_from fixture (open_at + 1) '/' in
      let close_at = String.index_from fixture (slash + 1) ']' in
      let removed = String.sub fixture (open_at + 1) (slash - open_at - 1) in
      let inserted = String.sub fixture (slash + 1) (close_at - slash - 1) in
      Buffer.add_string a removed;
      Buffer.add_string b inserted;
      let skipped = units shared in
      let from_a = pos_a + skipped and from_b = pos_b + skipped in
      let to_a = from_a + units removed and to_b = from_b + units inserted in
      parse (close_at + 1) to_a to_b (change from_a to_a from_b to_b :: changes)
  in
  let changes = parse 0 0 0 [] in
  (Utf16.of_utf8 (Buffer.contents a), Utf16.of_utf8 (Buffer.contents b), changes)

let presentable_fixtures =
  [
      ("grows changes to word start", "one [two/twi] three");
      ("grows changes to word end", "one [iwo/two] three");
      ("grows changes from both sides", "[drop/drip]");
      ("doesn't grow short insertions", "blo[/o]p");
      ("doesn't grow short deletions", "blo[o/]p");
      ("does grow long insertions", "[oaks/oaktrees]");
      ("does grow long deletions", "[oaktrees/oaks]");
      ("covers words that contain other changes", "[Threepwood/three]");
      ("aligns to the end of words", "fromA[/ + offA]");
      ("aligns to the start of words", "[offA + /]fromA");
      ("removes small unchanged ranges", "[one->two/a->b]");
      ("moves indentation after a change", "x\n[   foo/]\n   bar\n   baz");
      ("aligns insertions to line boundaries", " x,\n[/ y,]\n z,\n");
      ("aligns deletions to line boundaries", " x,\n[ y,/]\n z,\n");
  ]

let presentable_tests =
  List.map
    (fun (name, fixture) ->
      ( "presentableDiff " ^ name,
        fun () ->
          let a, b, expected = parse_fixture fixture in
          check_exact a b expected (Diff.presentable_diff a b) ))
    presentable_fixtures

let lone_surrogates () =
  List.iter
    (fun (a, b, raw, presentable) ->
      let a = Utf16.of_units a and b = Utf16.of_units b in
      check_exact a b raw (Diff.diff a b);
      check_exact a b presentable (Diff.presentable_diff a b))
    [
      ( [| 0x0078; 0xd83d; 0x0079 |],
        [| 0x0078; 0xd83d; 0x007a |],
        [ change 2 3 2 3 ],
        [ change 2 3 2 3 ] );
      ( [| 0x0078; 0xdc36; 0x0079 |],
        [| 0x0078; 0xdc37; 0x0079 |],
        [ change 1 2 1 2 ],
        [ change 1 3 1 3 ] );
    ]

let budget_boundaries () =
  let scan = Diff.config ~scan_limit:16 () in
  List.iter
    (fun (len, precise) ->
      let a, b = disjoint len in
      check_disjoint a b precise (Diff.diff ~config:scan a b))
    [ (9, true); (10, false) ];
  let a, b = disjoint 96 in
  List.iter
    (fun (time, precise) ->
      let initial = ref true in
      let now_ms () =
        if !initial then (
          initial := false;
          100.)
        else time
      in
      let config = Diff.config ~timeout_ms:50 ~now_ms () in
      check_disjoint a b precise (Diff.presentable_diff ~config a b))
    [ (150., true); (151., false) ]

let override () =
  let disjoint_a, disjoint_b = disjoint 10 in
  let limited = Diff.config ~scan_limit:16 () in
  check_disjoint disjoint_a disjoint_b false
    (Diff.diff ~config:limited disjoint_a disjoint_b);
  let a = Utf16.of_utf8 "drop" and b = Utf16.of_utf8 "drip" in
  let raw = [ change 1 3 1 3 ] in
  let calls = ref 0 in
  let override original changed =
    if
      Utf16.to_units original <> Utf16.to_units a
      || Utf16.to_units changed <> Utf16.to_units b
    then failwith "override received unexpected inputs";
    incr calls;
    raw
  in
  let now_ms () = failwith "override must bypass the timeout clock" in
  let config = Diff.config ~scan_limit:0 ~timeout_ms:1 ~now_ms ~override () in
  let overridden = Diff.diff ~config a b in
  check_exact a b raw overridden;
  check_precision true overridden.precise;
  let presented = Diff.presentable_diff ~config a b in
  check_exact a b [ change 0 4 0 4 ] presented;
  check_precision true presented.precise;
  if !calls <> 2 then failwith "expected one override call per diff";
  let normal = Diff.diff a b in
  check_exact a b [ change 2 3 2 3 ] normal;
  check_precision true normal.precise

let run ~now_ms =
  let upstream_raw =
    [
      ("diff produces close to minimal diffs", close_to_minimal);
      ("diff doesn't cut in the middle of surrogate pairs", surrogate_pairs);
      ("diff handles random input", random_input);
      ("diff can limit scan depth", scan_depth ~now_ms);
      ("diff can time out diffs", timeout ~now_ms);
    ]
  in
  let portable_contracts =
    [
      ("lone surrogates in raw and presentable diffs", lone_surrogates);
      ("inclusive scan and deadline budgets", budget_boundaries);
      ("overrides bypass budgets and have per-call precision", override);
    ]
  in
  let tests = upstream_raw @ presentable_tests @ portable_contracts in
  List.iter
    (fun (name, test) ->
      try test () with Failure reason -> failwith (name ^ ": " ^ reason))
    tests;
  Printf.printf "merge diff: %d tests passed\n%!" (List.length tests)
