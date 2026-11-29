(* Ported from @codemirror/merge test/test-chunk.ts at d206cc871bf9.
   Copyright (C) 2018-2022 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   Released under the MIT license. *)

open Codemirror_merge
open Chunk
module State = Codemirror_ml_state

module Text = struct
  let of_string text = State.Text.of_string (Utf16.of_utf8 text)
  let length = State.Text.length
  let line_start doc number = (State.Text.line doc number).from
  let line_end doc number = (State.Text.line doc number).to_

  let apply doc spec =
    let set = State.Change_set.of_spec ~length:(length doc) spec in
    (State.Change_set.apply set doc, State.Change_set.desc set)

  let edit doc edits =
    let spec (from, to_, text) =
      State.Change_set.Edit
        { from; to_ = Some to_; insert = Some (String (Utf16.of_utf8 text)) }
    in
    apply doc (State.Change_set.Specs (List.map spec edits))
end

let equal label expected actual = if actual <> expected then failwith label
let count expected chunks = equal "chunk count" expected (List.length chunks)
let a_bounds chunk = (chunk.from_a, chunk.to_a)
let b_bounds chunk = (chunk.from_b, chunk.to_b)
let bounds chunk = (chunk.from_a, chunk.to_a, chunk.from_b, chunk.to_b)

let doc_a, doc_b =
  let lines_a =
    Array.init 1000 (fun index -> "line " ^ string_of_int (index + 1))
  in
  let lines_b =
    Array.concat
      [
        Array.sub lines_a 0 699;
        [| "line ??"; "line !!" |];
        Array.sub lines_a 749 251;
      ]
  in
  lines_b.(499) <- "line D";
  let doc lines =
    State.Text.of_lines (List.map Utf16.of_utf8 (Array.to_list lines))
  in
  (doc lines_a, doc lines_b)

let enumerates_changed_chunks () =
  let chunks = Chunk.build doc_a doc_b in
  count 2 chunks;
  let first = List.nth chunks 0 and second = List.nth chunks 1 in
  equal "first A bounds"
    (Text.line_start doc_a 500, Text.line_start doc_a 501)
    (a_bounds first);
  equal "first B bounds"
    (Text.line_start doc_b 500, Text.line_start doc_b 501)
    (b_bounds first);
  equal "second A bounds"
    (Text.line_start doc_a 700, Text.line_start doc_a 750)
    (a_bounds second);
  equal "second B bounds"
    (Text.line_start doc_b 700, Text.line_start doc_b 702)
    (b_bounds second);
  equal "relative change count" 2 (List.length second.changes);
  let first_change = List.nth second.changes 0 in
  let second_change = List.nth second.changes 1 in
  let open Diff in
  equal "first relative change" (5, 5, 7)
    (first_change.from_a, first_change.from_b, first_change.to_b);
  equal "second relative change"
    (Text.line_end doc_a 749 - second.from_a, 13, 15)
    (second_change.to_a, second_change.from_b, second_change.to_b)

let handles_changes_at_end_of_document () =
  let a = Text.of_string "one\n" and b = Text.of_string "one\n\n" in
  let chunk = List.hd (Chunk.build a b) in
  equal "EOF A bounds" (4, 4) (a_bounds chunk);
  equal "EOF B bounds" (4, 5) (b_bounds chunk)

let can_update_chunks_for_changes () =
  let chunks = Chunk.build doc_a doc_b in
  let a, changes = Text.edit doc_a [ (0, 0, "line NULL\n") ] in
  let chunks = Chunk.update_a chunks ~a ~b:doc_b ~changes in
  count 3 chunks;
  let first = List.nth chunks 0 and second = List.nth chunks 1 in
  equal "prefix chunk" (0, 10, 0, 0) (bounds first);
  equal "shifted chunk starts"
    (Text.line_start a 501, Text.line_start doc_b 500)
    (second.from_a, second.from_b);
  let middle = Text.line_start doc_b 600 + 1 and last = Text.length doc_b in
  let b, changes =
    Text.edit doc_b [ (middle, middle, "---"); (last, last, "\n???") ]
  in
  let chunks = Chunk.update_b chunks ~a ~b ~changes in
  count 5 chunks;
  let third = List.nth chunks 2 and fifth = List.nth chunks 4 in
  equal "middle A bounds"
    (Text.line_start a 601, Text.line_start a 602)
    (a_bounds third);
  equal "middle B bounds"
    (Text.line_start b 600, Text.line_start b 601)
    (b_bounds third);
  equal "EOF A bounds" (Text.length a - 9, Text.length a + 1) (a_bounds fifth);
  equal "EOF B bounds" (Text.length b - 13, Text.length b + 1) (b_bounds fifth)

let can_handle_deleting_updates () =
  let chunks = Chunk.build doc_a doc_b in
  let a, changes = Text.edit doc_a [ (0, 100, "") ] in
  let chunks = Chunk.update_a chunks ~a ~b:doc_b ~changes in
  count 3 chunks;
  equal "A starts" [ 0; 4283; 6083 ]
    (List.map (fun chunk -> chunk.from_a) chunks);
  equal "B starts" [ 0; 4383; 6181 ]
    (List.map (fun chunk -> chunk.from_b) chunks)

let clears_chunks_when_a_is_set_to_equal_b () =
  let a = Text.of_string "" and b = Text.of_string "foo\n" in
  let chunks = Chunk.build a b in
  let a, changes =
    Text.apply a
      (State.Change_set.Edit { from = 0; to_ = None; insert = Some (Text b) })
  in
  count 0 (Chunk.update_a chunks ~a ~b ~changes)

let drops_old_chunks_when_a_doc_is_cleared () =
  let a = Text.of_string "A\nb\nC\nd\nE"
  and b = Text.of_string "a\nb\nc\nd\ne" in
  let chunks = Chunk.build a b in
  let a, changes = Text.edit a [ (0, Text.length a, "") ] in
  let updated = Chunk.update_a chunks ~a ~b ~changes in
  count 1 updated;
  equal "B EOF sentinel" (Text.length b + 1) (List.hd updated).to_b

let works_for_changes_inside_changed_code () =
  let a = Text.of_string "A\nb\nc\nD\nE" and b = Text.of_string "A\nD\nE" in
  let chunks = Chunk.build a b in
  let a, changes = Text.edit a [ (3, 3, "!") ] in
  let updated = Chunk.update_a chunks ~a ~b ~changes in
  equal "remaining A-only chunk" [ (2, 7, 2, 2) ] (List.map bounds updated)

let handles_changes_that_overlap_with_the_start_of_chunks () =
  let big = String.make 1100 '2' in
  let doc lines = Text.of_string (String.concat "\n" lines) in
  let a = doc [ "1"; "2"; "3"; big; "5"; "6"; "7"; "8" ] in
  let b = doc [ "1"; big; "5"; "8" ] in
  let chunks = Chunk.build a b in
  let b, changes = Text.edit b [ (2, 2, "2\n3\n") ] in
  let updated = Chunk.update_b chunks ~a ~b ~changes in
  equal "remaining distant chunk"
    [ (1109, 1113, 1109, 1109) ]
    (List.map bounds updated)

let tracks_chunk_precision () =
  let repeat text count = String.concat "" (List.init count (fun _ -> text)) in
  let head = repeat "---\n" 500 in
  let a = Text.of_string (head ^ repeat "a\n" 1000) in
  let b = Text.of_string ("///" ^ head ^ "b\n") in
  let chunks = Chunk.build a b in
  count 2 chunks;
  equal "initial precision" true
    (List.for_all (fun chunk -> chunk.precise) chunks);
  let last = Text.length b in
  let b, changes = Text.edit b [ (last, last, repeat "b\n" 999) ] in
  let config = Diff.config ~scan_limit:100 () in
  let updated = Chunk.update_b ~config chunks ~a ~b ~changes in
  count 2 updated;
  equal "preserved precision" true (List.nth updated 0).precise;
  equal "fallback precision" false (List.nth updated 1).precise

let copies_unaffected_insertion_deletion_chunks_at_end_of_doc () =
  let shared =
    "\n\n" ^ String.make 896 'A' ^ "\n" ^ String.make 112 'B' ^ "\n\n\n\n\nG"
  in
  let a = Text.of_string ("AB" ^ shared) in
  let b = Text.of_string ("A" ^ shared ^ "\nH\nI\nJ") in
  let chunks = Chunk.build a b in
  count 2 chunks;
  let a, changes = Text.edit a [ (1, 1, "!") ] in
  count 2 (Chunk.update_a chunks ~a ~b ~changes)

let handles_changes_to_empty_doc () =
  let a = Text.of_string "" and b = Text.of_string "a" in
  let chunks = Chunk.build a b in
  count 1 chunks;
  let b, changes = Text.edit b [ (0, 1, "") ] in
  count 0 (Chunk.update_b chunks ~a ~b ~changes)

let drops_ranges_at_the_start_of_the_document () =
  let a = Text.of_string "\na\n" and b = Text.of_string "a\n" in
  let chunks = Chunk.build a b in
  count 1 chunks;
  let a, changes = Text.edit a [ (1, 1, "\n") ] in
  count 1 (Chunk.update_a chunks ~a ~b ~changes)

let preserves_utf16_in_incremental_updates () =
  let doc side =
    State.Text.of_lines
      [
        Utf16.of_utf8 ("left " ^ side);
        Utf16.of_utf8 (String.make 1300 'x');
        Utf16.of_units [| 91; 0xd83d; 0xde00; 124; 0xd800; 124; 122; 93 |];
        Utf16.of_utf8 (String.make 1300 'y');
        Utf16.of_utf8 ("right " ^ side);
      ]
  in
  let a, b = (doc "A", doc "B") in
  let initial = Chunk.build a b in
  let empty = State.Change_set.(desc (empty (Text.length a))) in
  equal "no-op update retains chunks" true
    (Chunk.update_a initial ~a ~b ~changes:empty == initial);
  (* Adjacent edits remove the low surrogate of the pair and replace the
     separator. The new line contains two lone high surrogates. *)
  let edit doc =
    let from = Text.line_start doc 3 in
    Text.edit doc [ (from + 2, from + 3, ""); (from + 3, from + 4, "!") ]
  in
  let a, changes = edit a in
  let after_a = Chunk.update_a initial ~a ~b ~changes in
  equal "UTF-16 bounds after A"
    [ (0, 7, 0, 7); (1308, 1316, 1308, 1317); (2617, 2625, 2618, 2626) ]
    (List.map bounds after_a);
  (match (initial, after_a) with
  | [ head; tail ], [ head_a; middle; tail_a ] ->
      let open Diff in
      equal "relative UTF-16 change"
        [ { from_a = 2; to_a = 3; from_b = 2; to_b = 4 } ]
        middle.changes;
      equal "unshifted chunk retains identity" true (head_a == head);
      equal "shifted chunk retains relative changes" true
        (tail_a.changes == tail.changes)
  | _ -> failwith "expected two original chunks and three updated chunks");
  equal "A increment matches build" (Chunk.build a b) after_a;
  let b, changes = edit b in
  let after_b = Chunk.update_b after_a ~a ~b ~changes in
  equal "UTF-16 bounds after B"
    [ (0, 7, 0, 7); (2617, 2625, 2617, 2625) ]
    (List.map bounds after_b);
  equal "B increment matches build" (Chunk.build a b) after_b

let updates_overlapping_chunks () =
  let a = Text.of_string (String.concat "" (List.init 1100 (fun _ -> "😀"))) in
  let b, changes = Text.edit a [ (10, 10, "Q"); (2100, 2100, "Y\nZ") ] in
  let after_b = Chunk.update_b (Chunk.build a a) ~a ~b ~changes in
  count 2 after_b;
  let first, second = (List.nth after_b 0, List.nth after_b 1) in
  equal "initial chunks overlap in A" true (second.from_a < first.to_a);
  let a, changes = Text.edit a [ (50, 50, "R") ] in
  let after_a = Chunk.update_a after_b ~a ~b ~changes in
  count 1 after_a;
  let chunk = List.hd after_a in
  equal "recomputed bounds" (0, 2202, 0, 2205) (bounds chunk);
  let open Diff in
  equal "pinned relative changes in overlapping chunks"
    [
      { from_a = 10; to_a = 10; from_b = 10; to_b = 11 };
      { from_a = 50; to_a = 51; from_b = 51; to_b = 51 };
      { from_a = 2101; to_a = 2101; from_b = 2101; to_b = 2104 };
    ]
    chunk.changes

let run () =
  let cases =
    [
      ("enumerates changed chunks", enumerates_changed_chunks);
      ("handles changes at end of document", handles_changes_at_end_of_document);
      ("can update chunks for changes", can_update_chunks_for_changes);
      ("can handle deleting updates", can_handle_deleting_updates);
      ( "clears chunks when a is set to equal b",
        clears_chunks_when_a_is_set_to_equal_b );
      ( "drops old chunks when a doc is cleared",
        drops_old_chunks_when_a_doc_is_cleared );
      ( "works for changes inside changed code",
        works_for_changes_inside_changed_code );
      ( "handles changes that overlap with the start of chunks",
        handles_changes_that_overlap_with_the_start_of_chunks );
      ("tracks chunk precision", tracks_chunk_precision);
      ( "properly copies over unaffected insertion/deletion chunks at end of doc",
        copies_unaffected_insertion_deletion_chunks_at_end_of_doc );
      ("correctly handles changes to empty doc", handles_changes_to_empty_doc);
      ( "properly drops ranges at the start of the document",
        drops_ranges_at_the_start_of_the_document );
      ( "preserves UTF-16 in incremental updates",
        preserves_utf16_in_incremental_updates );
      ("updates overlapping chunks", updates_overlapping_chunks);
    ]
  in
  List.iter
    (fun (name, test) ->
      try test () with exn -> failwith (name ^ ": " ^ Printexc.to_string exn))
    cases
