(* SPDX-License-Identifier: MIT
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others
   Ports test/test-lint.ts from CodeMirror lint f71583124fa13052d0ac1c5ead5813448a429353. *)

module Lint = Codemirror_ml_lint.Lint
open Lint

let report ?mark_class ?source ?actions severity from to_ message =
  match create ?mark_class ?source ?actions ~severity ~message { from; to_ } with
  | Ok diagnostic -> diagnostic
  | Result.Error Invalid_range -> failwith "Invalid fixture range"

let ascii_document text =
  { length = String.length text; is_line_break = (fun i -> text.[i] = '\n') }

let state ?(doc = "0123456789") diagnostics =
  replace ~document:(ascii_document doc) diagnostics

let range from to_ = { from; to_ }
let equal_range left right = left.from = right.from && left.to_ = right.to_
let equal_severity left right = severity_weight left = severity_weight right

let equal_kind left right =
  match (left, right) with
  | Point, Point -> true
  | Mark left, Mark right ->
      Bool.equal left.inclusive_end right.inclusive_end && List.equal String.equal left.classes right.classes
  | Point, Mark _ | Mark _, Point -> false

(* Models a single ChangeSet section. Boundary and deletion behavior is taken
   from ChangeDesc.mapPos. [inserted] is a count of UTF-16 code units. *)
let edit_description ~from ~to_ ~inserted =
  let map_pos assoc pos =
    if pos < from then pos
    else if pos < to_ then
      if pos = from || assoc = Before then from else from + inserted
    else if pos = from && assoc = Before then from
    else pos + inserted - (to_ - from)
  in
  let track_deleted assoc pos =
    if from < pos && pos < to_ then None else Some (map_pos assoc pos)
  in
  let touches_range span =
    if from > span.to_ || to_ < span.from then Untouched
    else if from < span.from && to_ > span.to_ then Covered
    else Touched
  in
  { map_pos; track_deleted; touches_range }

let edit ~from ~to_ ~inserted = map (edit_description ~from ~to_ ~inserted)

let snapshot lint =
  let found = ref [] in
  iter lint (fun { diagnostic; current = { from; to_ } } ->
      found := (from, to_, diagnostic.severity, diagnostic.message) :: !found);
  List.rev !found

let equal_snapshot =
  List.equal (fun (from, to_, severity, message) (other_from, other_to, other_severity, other_message) ->
      from = other_from && to_ = other_to && equal_severity severity other_severity
      && String.equal message other_message)

let check_snapshot stored expected = assert (equal_snapshot (snapshot stored) expected)

let stores_diagnostics () =
  let stored = state [ report Warning 0 1 "warning"; report Lint.Error 3 4 "error" ] in
  check_snapshot stored [ 0, 1, Warning, "warning"; 3, 4, Lint.Error, "error" ]

let maps_diagnostics () =
  let stored =
    state [ report Lint.Error 0 2 "before"; report Warning 3 4 "warning"; report Lint.Error 5 7 "after" ]
    |> edit ~from:2 ~to_:5 ~inserted:0
  in
  check_snapshot stored [ 0, 2, Lint.Error, "before"; 2, 4, Lint.Error, "after" ]

let excludes_new_text_at_boundaries () =
  let stored =
    state [ report Lint.Error 0 2 "before"; report Lint.Error 2 4 "after" ]
    |> edit ~from:2 ~to_:2 ~inserted:1
  in
  check_snapshot stored [ 0, 2, Lint.Error, "before"; 3, 5, Lint.Error, "after" ]

let overlapping_diagnostics () =
  let stored =
    state
      [ report Lint.Error 3 4 "c"; report Warning 0 5 "a"; report Lint.Error 0 5 "b"; report Warning 4 8 "d" ]
  in
  check_snapshot stored [ 3, 4, Lint.Error, "c"; 0, 5, Warning, "a"; 0, 5, Lint.Error, "b"; 4, 8, Warning, "d" ]

let empty_diagnostics () =
  let stored =
    state
      [ report Lint.Error 2 2 "b"; report Lint.Error 2 2 "c"; report Warning 0 5 "a"; report Warning 5 5 "d" ]
  in
  check_snapshot stored [ 2, 2, Lint.Error, "b"; 2, 2, Lint.Error, "c"; 0, 5, Warning, "a"; 5, 5, Warning, "d" ]

let nonoverlapping_decorations () =
  let stored =
    state
      [ report Warning 0 5 "a"; report Lint.Error 0 5 "b"; report Lint.Error 3 4 "c"; report Warning 4 8 "d" ]
  in
  let decoration marker = (marker.span.from, marker.span.to_, severity_name marker.strength) in
  let equal (from, to_, name) (other_from, other_to, other_name) =
    Int.equal from other_from && Int.equal to_ other_to && String.equal name other_name
  in
  assert
    (List.equal equal (List.map decoration (markers stored))
       [ 0, 3, "error"; 3, 4, "error"; 4, 5, "error"; 5, 8, "warning" ])

let empty_and_newline_widgets () =
  let stored =
    state ~doc:"a\nb\n\ncd"
      [ report Warning 0 0 "a"; report Lint.Error 1 2 "b"; report Lint.Error 3 5 "c"; report Warning 6 6 "d" ]
  in
  let decoration marker =
    (marker.span.from, marker.span.to_, equal_kind marker.kind Point)
  in
  let equal (from, to_, point) (other_from, other_to, other_point) =
    Int.equal from other_from && Int.equal to_ other_to && Bool.equal point other_point
  in
  assert
    (List.equal equal (List.map decoration (markers stored))
       [ 0, 0, true; 1, 1, true; 3, 3, true; 6, 6, true ])

let stable_identity_and_filtered_classes () =
  let same = report ~mark_class:"base two" Hint 0 3 "same" in
  let twin = report ~mark_class:"base two" Hint 0 3 "same" in
  let info = report ~mark_class:"" Info 0 3 "info" in
  let warning = report ~mark_class:"warn" Warning 0 3 "warn" in
  let hidden = report ~mark_class:"hide" Lint.Error 0 3 "hidden" in
  let marker_filter diagnostics =
    List.filter (fun diagnostic -> not (equal_id diagnostic.id hidden.id)) diagnostics
    |> List.rev
  in
  let stored =
    replace ~marker_filter ~document:(ascii_document "abc") [ same; same; twin; info; warning; hidden ]
  in
  assert (not (equal_id same.id twin.id));
  assert (diagnostic_count stored = 1);
  (match markers stored with
  | [ marker ] ->
      let classes = [ "warn"; "base two"; "base two"; "base two" ] in
      assert (equal_kind marker.kind (Mark { inclusive_end = false; classes }));
      assert (equal_severity marker.strength Warning);
      let actual = List.map (fun d -> d.id) marker.members in
      assert (List.for_all2 equal_id actual [ warning.id; info.id; twin.id; same.id; same.id ])
  | _ -> failwith "Unexpected filtered marker");
  check_snapshot stored [ 0, 3, Warning, "warn"; 0, 3, Info, "info"; 0, 3, Hint, "same"; 0, 3, Hint, "same" ]

let mapped_actions () =
  let action : (string * range) list ref action =
    { name = "Fix"; button_class = Some "fix"; apply = (fun view span -> view := ("Fix", span) :: !view) }
  in
  let original = report ~source:"checker" ~actions:[ action ] Warning 2 4 "message" in
  let twin = report ~source:"checker" ~actions:[ action ] Warning 2 4 "message" in
  let first = state [ original ] |> edit ~from:1 ~to_:1 ~inserted:2 in
  let moved = first |> edit ~from:5 ~to_:5 ~inserted:1 in
  let missing lint id index =
    match resolve_action lint id ~index with None -> () | Some _ -> failwith "Unexpected action"
  in
  let view = ref [] in
  (match resolve_action moved original.id ~index:0 with
  | Some (action, current) ->
      assert (String.equal action.name "Fix" && Option.equal String.equal action.button_class (Some "fix"));
      action.apply view current
  | None -> failwith "Missing mapped action");
  assert (List.equal (fun (a, a_span) (b, b_span) -> String.equal a b && equal_range a_span b_span)
            !view [ "Fix", range 4 7 ]);
  (match find ~id:original.id moved with
  | Some { diagnostic; current } ->
      assert (equal_id diagnostic.id original.id);
      assert (equal_range diagnostic.original (range 2 4));
      assert (Option.equal String.equal diagnostic.source (Some "checker") && equal_range current (range 4 7))
  | None -> failwith "Missing diagnostic");
  missing moved original.id (-1);
  missing moved original.id 1;
  let replaced = moved |> edit ~from:4 ~to_:7 ~inserted:1 in
  assert (Option.equal equal_range (Option.map snd (resolve_action replaced original.id ~index:0))
            (Some (range 4 5)));
  missing (moved |> edit ~from:4 ~to_:7 ~inserted:0) original.id 0;
  missing (moved |> edit ~from:3 ~to_:8 ~inserted:1) original.id 0;
  missing (state [ twin ]) original.id 0;
  check_snapshot first [ 4, 6, Warning, "message" ];
  check_snapshot moved [ 4, 7, Warning, "message" ]

let points_track_deletion () =
  let start = report Warning 2 2 "start" in
  let inside = report Warning 3 3 "inside" in
  let finish = report Warning 4 4 "end" in
  let stored = state [ start; inside; finish ] |> edit ~from:2 ~to_:4 ~inserted:1 in
  check_snapshot stored [ 2, 2, Warning, "start"; 3, 3, Warning, "end" ];
  assert (Option.is_none (find ~id:inside.id stored))

let mapped_overlap_seam () =
  let action : unit action = { name = "Fix"; button_class = None; apply = (fun () _ -> ()) } in
  let long = report ~actions:[ action ] Warning 0 6 "long" in
  let point = report Lint.Error 2 2 "point" in
  let stored = state [ long; point ] |> edit ~from:2 ~to_:2 ~inserted:1 in
  assert (diagnostic_count stored = 3);
  let equal marker (span, kind, strength) =
    equal_range marker.span span && equal_kind marker.kind kind && equal_severity marker.strength strength
  in
  assert
    (List.for_all2 equal (markers stored)
       [ range 0 3, Mark { inclusive_end = true; classes = [] }, Warning;
         range 2 2, Point, Lint.Error;
         range 3 7, Mark { inclusive_end = false; classes = [] }, Warning ]);
  check_snapshot stored [ 2, 2, Lint.Error, "point"; 0, 7, Warning, "long" ];
  (* The later layer is visited last by RangeSet.between. The action's
     endpoint can therefore differ from the iterator's endpoint. *)
  assert (Option.equal equal_range (Option.map snd (resolve_action stored long.id ~index:0)) (Some (range 0 2)))

let coincident_mapped_points () =
  let stored =
    state [ report Warning 0 0 "first"; report Warning 0 5 "long"; report Warning 2 2 "second" ]
    |> edit ~from:0 ~to_:2 ~inserted:0
  in
  check_snapshot stored [ 0, 0, Warning, "second"; 0, 0, Warning, "first"; 0, 3, Warning, "long" ]

let clipped_end_of_document () =
  let clipped = report Warning 2 10 "clipped" in
  let eof = report Warning 5 5 "eof" in
  let beyond = report Warning 7 8 "beyond" in
  let stored = state ~doc:"abcde" [ clipped; eof; beyond ] in
  check_snapshot stored [ 2, 5, Warning, "clipped" ];
  assert
    (Option.equal equal_range (Option.map (fun resolved -> resolved.diagnostic.original) (find stored))
       (Some (range 2 10)));
  check_snapshot (state ~doc:"abcde" [ report Warning 5 7 "clipped point"; beyond ])
    [ 5, 5, Warning, "clipped point" ];
  assert (diagnostic_count (state ~doc:"" [ report Hint 0 0 "empty doc" ]) = 1)

let newline_widget_threshold () =
  let doc = String.make 9 '\n' ^ "x" ^ String.make 10 '\n' in
  let stored = state ~doc [ report Warning 0 9 "nine"; report Warning 10 20 "ten" ] in
  let equal marker (span, kind) = equal_range marker.span span && equal_kind marker.kind kind in
  assert
    (List.for_all2 equal (markers stored) [ range 0 0, Point; range 10 20, Mark { inclusive_end = false; classes = [] } ])

let utf16_offsets_and_lone_surrogates () =
  let units = [| 0xd83d; 0xde00; 0xd800; 0x000a; 0xdc00 |] in
  let document = { length = Array.length units; is_line_break = (fun i -> units.(i) = 0x000a) } in
  let lone_high_message = "\237\160\128" in
  let stored =
    replace ~document
      [ report Warning 1 2 "second unit"; report Warning 2 3 lone_high_message;
        report Warning 3 4 "newline"; report Warning 4 5 "lone low" ]
    |> edit ~from:0 ~to_:0 ~inserted:2
  in
  check_snapshot stored
    [ 3, 4, Warning, "second unit"; 4, 5, Warning, lone_high_message; 5, 5, Warning, "newline";
      6, 7, Warning, "lone low" ]

let navigation () =
  let stored =
    state [ report Warning 0 5 "a"; report Lint.Error 3 4 "b"; report Warning 4 8 "c" ]
  in
  let next_range selection = Option.map (fun resolved -> resolved.current) (next ~selection stored) in
  assert (Option.equal equal_range (next_range (range 3 4)) (Some (range 4 5)));
  assert (Option.equal equal_range (next_range (range 5 8)) (Some (range 0 5)));
  assert (Option.equal equal_range (previous ~selection:(range 4 5) stored) (Some (range 3 4)));
  assert (Option.equal equal_range (previous ~selection:(range 0 0) stored) (Some (range 5 8)));
  let single = state [ report Hint 0 5 "only" ] in
  assert (Option.is_none (next ~selection:(range 0 5) single));
  assert (Option.is_none (previous ~selection:(range 0 5) single))

let localized_mapping () =
  let amount = 4096 in
  let reports = List.init amount (fun i -> report Info (2 * i) ((2 * i) + 1) "item") in
  let document = { length = amount * 2; is_line_break = (fun _ -> false) } in
  let stored = replace ~document reports in
  let shifted =
    let edit = edit_description ~from:1 ~to_:1 ~inserted:1 in
    let positions = ref 0 and regions = ref 0 in
    let map_pos assoc pos =
      incr positions;
      edit.map_pos assoc pos
    in
    let touches_range span =
      incr regions;
      edit.touches_range span
    in
    let shifted = map { edit with map_pos; touches_range } stored in
    assert (!positions < 600 && !regions < 24);
    shifted
  in
  let last lint after =
    Option.map (fun selected -> selected.current) (find ~after lint)
  in
  assert (diagnostic_count shifted = amount);
  assert (Option.equal equal_range (last stored 8191) (Some (range 8190 8191)));
  assert (Option.equal equal_range (last shifted 8192) (Some (range 8191 8192)));
  let shifted_again = shifted |> edit ~from:8190 ~to_:8190 ~inserted:1 in
  assert (Option.equal equal_range (last shifted_again 8193) (Some (range 8192 8193)));
  let covered = shifted |> edit ~from:1 ~to_:8193 ~inserted:0 in
  assert (diagnostic_count covered = 1);
  check_snapshot covered [ 0, 1, Info, "item" ]

let upstream_cases =
  [ "can store diagnostics", stores_diagnostics;
    "can map diagnostics through changes", maps_diagnostics;
    "doesn't include new text in diagnostics", excludes_new_text_at_boundaries;
    "properly stores overlapping diagnostics", overlapping_diagnostics;
    "properly stores empty diagnostics", empty_diagnostics;
    "doesn't create overlapping decorations", nonoverlapping_decorations;
    "creates widgets for empty and newline-only ranges", empty_and_newline_widgets ]

let supplemental_cases =
  [ "stable identity and filtered classes", stable_identity_and_filtered_classes;
    "mapped actions", mapped_actions;
    "points track deletion", points_track_deletion;
    "mapped overlap seam", mapped_overlap_seam;
    "coincident mapped points", coincident_mapped_points;
    "clipped end of document", clipped_end_of_document;
    "newline widget threshold", newline_widget_threshold;
    "UTF-16 offsets and lone surrogates", utf16_offsets_and_lone_surrogates;
    "navigation", navigation;
    "localized mapping", localized_mapping ]

let run () =
  List.iter
    (fun (name, run) -> try run () with exn -> failwith (name ^ ": " ^ Printexc.to_string exn))
    (upstream_cases @ supplemental_cases);
  Printf.printf "Lint: %d upstream + %d supplemental cases passed\n"
    (List.length upstream_cases) (List.length supplemental_cases)
