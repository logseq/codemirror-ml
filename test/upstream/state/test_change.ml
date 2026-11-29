(* Ported from @codemirror/state 6.7.6 (test/test-change.ts).
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others

   Permission is hereby granted, free of charge, to any person obtaining a copy
   of this software and associated documentation files (the "Software"), to deal
   in the Software without restriction, including without limitation the rights
   to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
   copies of the Software, and to permit persons to whom the Software is
   furnished to do so, subject to the following conditions:

   The above copyright notice and this permission notice shall be included in
   all copies or substantial portions of the Software.

   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
   FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
   THE SOFTWARE. *)

open Codemirror_ml_state
open Change_desc

let assert_string actual expected =
  if not (String.equal actual expected) then
    failwith (Printf.sprintf "Expected %S, got %S" expected actual)

let assert_throws f =
  match f () with
  | exception Invalid_argument _ -> ()
  | _ -> failwith "Expected Invalid_argument"

let desc spec =
  let rec fields = function
    | [] -> []
    | section :: rest ->
        let length, inserted =
          match String.split_on_char ':' section with
          | [ length ] -> (int_of_string length, -1)
          | [ length; inserted ] ->
              (int_of_string length, int_of_string inserted)
          | _ -> failwith "Malformed test change description"
        in
        Json.Int length :: Json.Int inserted :: fields rest
  in
  let sections = if spec = "" then [] else String.split_on_char ' ' spec in
  Change_desc.of_json (Json.Array (fields sections))

let comp first rest expected =
  let composed =
    List.fold_left
      (fun acc spec -> Change_desc.compose acc (desc spec))
      (desc first) rest
  in
  assert_string (Change_desc.to_string composed) expected

let map_desc ~before first second expected =
  let mapped = Change_desc.map (desc first) ~before (desc second) in
  assert_string (Change_desc.to_string mapped) expected

let over = map_desc ~before:false
let under = map_desc ~before:true
let ordinary pos expected = (pos, None, Change_desc.Simple, Some expected)

let assoc pos expected association =
  (pos, Some association, Change_desc.Simple, Some expected)

let tracked pos expected mode = (pos, None, mode, expected)

let pos_map spec cases =
  let desc = desc spec in
  List.iter
    (fun (pos, assoc, mode, expected) ->
      let actual =
        match mode with
        | Change_desc.Simple -> Some (Change_desc.map_pos desc ?assoc pos)
        | mode ->
            Change_desc.map_pos_tracked desc
              ~assoc:(Option.value assoc ~default:(-1))
              ~mode pos
      in
      if actual <> expected then
        failwith
          (Printf.sprintf "Incorrect position mapping at %d through %S" pos spec))
    cases

let utf16 = Utf16.of_utf8
let doc text = Text.of_lines [ utf16 text ]
let as_string text = Utf16.to_utf8 (Text.slice_string text ())
let doc10 = doc "0123456789"

let edit ?to_ ?insert from =
  let insert = Option.map (fun text -> Change_set.String (utf16 text)) insert in
  Change_set.Edit { from; to_; insert }

let set length edits = Change_set.of_spec ~length (Change_set.Specs edits)
let apply changes text = as_string (Change_set.apply changes text)

let map_set ?before first second =
  Change_set.map first ?before (Change_set.desc second)

let compose = Change_set.compose
let r random n = Random.State.int random (max 1 n)

let random_string random length =
  String.init length (fun _ -> Stdlib.Char.chr (97 + r random 26))

let random_edit random length =
  if length = 0 || r random 3 = 0 then
    let insert = random_string random (r random 5 + 1) in
    (r random length, None, Some insert)
  else
    let from = r random (length - 1) in
    let to_ = min (from + r random 5 + 1) length in
    let insert =
      if r random 2 = 0 then Some (random_string random (r random 2 + 1))
      else None
    in
    (from, Some to_, insert)

let random_set random length count =
  let edits =
    List.init count (fun _ ->
        let from, to_, insert = random_edit random length in
        edit from ?to_ ?insert)
  in
  set length edits

let repeat ~seed count f =
  let random = Random.State.make [| seed |] in
  for iteration = 0 to count - 1 do
    try f random iteration
    with exn ->
      failwith
        (Printf.sprintf "Seed %d, iteration %d: %s" seed iteration
           (Printexc.to_string exn))
  done

let cases : (string * (unit -> unit)) list =
  [
    ( "ChangeDesc composition can compose unrelated changes",
      fun () -> comp "5 0:2" [ "1 2:0 4" ] "1 2:0 2 0:2" );
    ( "ChangeDesc composition cancels insertions with deletions",
      fun () -> comp "2 0:2 2" [ "2 2:0 2" ] "4" );
    ( "ChangeDesc composition joins adjacent insertions",
      fun () -> comp "2 0:2 2" [ "4 0:3 2" ] "2 0:5 2" );
    ( "ChangeDesc composition joins adjacent deletions",
      fun () -> comp "2 5:0" [ "1 1:0" ] "1 6:0" );
    ( "ChangeDesc composition allows a delete to shadow multiple operations",
      fun () -> comp "2 2:0 0:3" [ "5:0" ] "4:0" );
    ( "ChangeDesc composition can handle empty sets",
      fun () -> comp "" [ "0:8"; "8:0"; "" ] "" );
    ( "ChangeDesc composition can join multiple replaces",
      fun () ->
        comp "2 2:2 2:2 2" [ "1 2:2 2:2 2:2 1" ] "1 6:6 1";
        comp "1 2:2 2:2 2:2 1" [ "2 2:2 2:2 2" ] "1 6:6 1";
        comp "1 2:3 3:2 1" [ "2 3:1 2" ] "1 5:3 1" );
    ( "ChangeDesc composition throws for inconsistent lengths",
      fun () ->
        assert_throws (fun () ->
            Change_desc.compose (desc "2 0:2") (desc "1 0:1"));
        assert_throws (fun () ->
            Change_desc.compose (desc "2 0:2") (desc "30 0:1"));
        assert_throws (fun () ->
            Change_desc.compose (desc "2 2:0 0:3") (desc "7:0")) );
    ( "ChangeDesc mapping can map over an insertion",
      fun () -> over "4 0:1" "0:3 4" "7 0:1" );
    ( "ChangeDesc mapping can map over a deletion",
      fun () -> over "4 0:1" "2:0 2" "2 0:1" );
    ( "ChangeDesc mapping orders insertions",
      fun () ->
        over "2 0:1 2" "2 0:1 2" "3 0:1 2";
        under "2 0:1 2" "2 0:1 2" "2 0:1 3" );
    ( "ChangeDesc mapping can map a deletion over an overlapping replace",
      fun () ->
        over "2 2:0" "2 1:2 1" "4 1:0";
        under "2 2:0" "2 1:2 1" "4 1:0" );
    ( "ChangeDesc mapping can handle changes after",
      fun () -> over "0:1 2:0 8" "6 1:0 0:5 3" "0:1 2:0 12" );
    ( "ChangeDesc mapping joins deletions",
      fun () -> over "5:0 2 3:0 2" "4 4:0 4" "6:0 2" );
    ( "ChangeDesc mapping keeps insertions in deletions",
      fun () ->
        under "2 0:1 2" "4:0" "0:1";
        over "4 0:1 4" "2 4:0 2" "2 0:1 2" );
    ( "ChangeDesc mapping keeps replacements",
      fun () ->
        over "2 2:2 2" "0:2 6" "4 2:2 2";
        over "2 2:2 2" "3:0 3" "1:2 2";
        over "1 4:4 1" "3 0:2 3" "1 2:4 2 2:0 1";
        over "1 4:4 1" "2 2:0 2" "1 2:4 1";
        over "2 2:2 2" "3 2:0 1" "2 1:2 1" );
    ( "ChangeDesc mapping doesn't join replacements",
      fun () -> over "2:2 2 2:2" "2 2:0 2" "2:2 2:2" );
    ( "ChangeDesc mapping drops duplicate deletion",
      fun () ->
        under "2 2:0 2" "2 2:0 2" "4";
        over "2 2:0 2" "2 2:0 2" "4" );
    ( "ChangeDesc mapping handles overlapping replaces",
      fun () ->
        over "1 1:2 1" "1 1:1 1" "2 0:2 1";
        under "1 1:2 1" "1 1:1 1" "1 0:2 2";
        over "1 1:2 2" "1 2:1 1" "1 0:2 2";
        over "2 1:2 1" "1 2:1 1" "2 0:2 1";
        over "2:1 1" "1 2:2" "1:1 2";
        over "1 2:1" "2:2 1" "2 1:1" );
    ( "ChangeDesc mapPos maps through an insertion",
      fun () ->
        pos_map "4 0:2 4"
          [
            ordinary 0 0; ordinary 4 4; assoc 4 6 1; ordinary 5 7; ordinary 8 10;
          ] );
    ( "ChangeDesc mapPos maps through deletion",
      fun () ->
        pos_map "4 4:0 4"
          [
            ordinary 0 0;
            ordinary 4 4;
            tracked 4 (Some 4) Track_del;
            tracked 4 (Some 4) Track_before;
            tracked 4 None Track_after;
            ordinary 5 4;
            tracked 5 None Track_del;
            tracked 5 None Track_before;
            tracked 5 None Track_after;
            ordinary 7 4;
            ordinary 8 4;
            tracked 8 (Some 4) Track_del;
            tracked 8 None Track_before;
            tracked 8 (Some 4) Track_after;
            ordinary 9 5;
            ordinary 12 8;
          ] );
    ( "ChangeDesc mapPos maps through multiple insertions",
      fun () ->
        pos_map "0:2 2 0:2 2 0:2"
          [
            ordinary 0 0;
            assoc 0 2 1;
            ordinary 1 3;
            ordinary 2 4;
            assoc 2 6 1;
            ordinary 3 7;
            ordinary 4 8;
            assoc 4 10 1;
          ] );
    ( "ChangeDesc mapPos maps through multiple deletions",
      fun () ->
        pos_map "2:0 2 2:0 2 2:0"
          [
            ordinary 0 0;
            ordinary 1 0;
            ordinary 2 0;
            ordinary 3 1;
            ordinary 4 2;
            ordinary 5 2;
            ordinary 6 2;
            ordinary 7 3;
            ordinary 8 4;
            ordinary 9 4;
            ordinary 10 4;
          ] );
    ( "ChangeDesc mapPos maps through mixed edits",
      fun () ->
        pos_map "2 0:2 2:0 0:2 2 2:0 0:2"
          [
            ordinary 0 0;
            ordinary 2 2;
            assoc 2 4 1;
            ordinary 3 4;
            ordinary 4 4;
            assoc 4 6 1;
            ordinary 5 7;
            ordinary 6 8;
            ordinary 7 8;
            ordinary 8 8;
            assoc 8 10 1;
          ] );
    ( "ChangeDesc mapPos stays on its own side of replacements",
      fun () ->
        pos_map "2 2:2 2"
          [
            assoc 2 2 1;
            assoc 2 2 (-1);
            tracked 2 (Some 2) Track_del;
            tracked 2 (Some 2) Track_before;
            tracked 2 None Track_after;
            assoc 3 2 (-1);
            assoc 3 4 1;
            tracked 3 None Track_del;
            tracked 3 None Track_before;
            tracked 3 None Track_after;
            assoc 4 4 1;
            assoc 4 4 (-1);
            tracked 4 (Some 4) Track_del;
            tracked 4 None Track_before;
            tracked 4 (Some 4) Track_after;
          ] );
    ( "ChangeDesc mapPos maps through insertions around replacements",
      fun () ->
        pos_map "0:1 2:2 0:1"
          [
            assoc 0 0 (-1);
            assoc 0 1 1;
            assoc 1 1 (-1);
            assoc 1 3 1;
            assoc 2 3 (-1);
            assoc 2 4 1;
          ] );
    ( "ChangeDesc mapPos stays in between replacements",
      fun () -> pos_map "2:2 2:2" [ assoc 2 2 (-1); assoc 2 2 1 ] );
    ( "ChangeSet can create change sets",
      fun () ->
        let check edits expected =
          assert_string (Change_set.to_string (set 10 edits)) expected
        in
        check [ edit ~insert:"hi" 5 ] "5 0:2 5";
        check [ edit ~to_:7 5 ] "5 2:0 3";
        check
          [
            edit ~insert:"hi" 5;
            edit ~insert:"ok" 5;
            edit ~to_:3 0;
            edit ~to_:6 4;
            edit ~insert:"boo" 8;
          ]
          "3:0 1 1:0 0:4 1:0 2 0:3 2" );
    ( "ChangeSet can apply change sets",
      fun () ->
        assert_string
          (apply (set 10 [ edit ~insert:"ok" 2 ]) doc10)
          "01ok23456789";
        assert_string (apply (set 10 [ edit ~to_:9 1 ]) doc10) "09";
        assert_string
          (apply (set 10 [ edit ~to_:8 2; edit ~insert:"hi" 1 ]) doc10)
          "0hi189" );
    ( "ChangeSet can apply composed sets",
      fun () ->
        let a = set 10 [ edit ~insert:"ABCD" 8 ] in
        let b = set 14 [ edit ~to_:11 8 ] in
        assert_string (apply (compose a b) doc10) "01234567D89";
        let a = set 10 [ edit ~insert:"hi" 2; edit ~insert:"ok" 8 ] in
        let b =
          set 14 [ edit ~insert:"!" 4; edit ~to_:8 6; edit ~insert:"?" 12 ]
        in
        assert_string (apply (compose a b) doc10) "01hi!2367ok?89" );
    ( "ChangeSet can clip inserted strings on compose",
      fun () ->
        let a = set 10 [ edit ~insert:"abc" 2; edit ~insert:"def" 4 ] in
        let b = set 16 [ edit ~to_:8 4 ] in
        assert_string (apply (compose a b) doc10) "01abef456789" );
    ( "ChangeSet can apply mapped sets",
      fun () ->
        let a = set 10 [ edit ~insert:"hi" 5; edit ~to_:10 8 ] in
        let b = set 10 [ edit ~insert:"ok" 10; edit ~to_:7 6 ] in
        assert_string (apply (compose a (map_set b a)) doc10) "01234hi57ok" );
    ( "ChangeSet can apply inverted sets",
      fun () ->
        let a = set 10 [ edit ~insert:"hi" 5; edit ~to_:10 8 ] in
        assert_string
          (apply (Change_set.invert a doc10) (Change_set.apply a doc10))
          (as_string doc10) );
    ( "ChangeSet can be iterated",
      fun () ->
        let changes = set 10 [ edit ~insert:"ok" 4; edit ~to_:8 6 ] in
        let edits = ref [] in
        Change_set.iter_changes changes (fun from_a to_a from_b to_b inserted ->
            edits := (from_a, to_a, from_b, to_b, as_string inserted) :: !edits);
        assert (List.rev !edits = [ (4, 4, 4, 6, "ok"); (6, 8, 8, 8, "") ]);
        let gaps = ref [] in
        Change_set.iter_gaps changes (fun from_a from_b length ->
            gaps := (from_a, from_b, length) :: !gaps);
        assert (List.rev !gaps = [ (0, 0, 4); (4, 6, 2); (8, 8, 2) ]) );
    ( "ChangeSet mapping before produces the same result as mapping the other \
       after",
      fun () ->
        repeat ~seed:1 100 (fun random iteration ->
            let size = r random 20 and count = (iteration / 10) + 1 in
            let a = random_set random size count in
            let b = random_set random size count in
            let a_over_b = map_set ~before:true a b in
            let b_over_a = map_set ~before:false b a in
            let doc = doc (random_string random size) in
            assert_string
              (apply (compose a b_over_a) doc)
              (apply (compose b a_over_b) doc)) );
    ( "ChangeSet mapping still converges when mapping through multiple changes",
      fun () ->
        repeat ~seed:2 100 (fun random iteration ->
            let size = r random 20 and count = (iteration / 10) + 1 in
            let a = random_set random size count in
            let b = random_set random (Change_set.new_length a) count in
            let c = random_set random size count in
            let c_over_a = map_set c a in
            let c_over_ab = map_set c_over_a b in
            let a_over_c = map_set ~before:true a c in
            let b_over_ca = map_set ~before:true b c_over_a in
            let doc = doc (random_string random size) in
            assert_string
              (apply (compose (compose a b) c_over_ab) doc)
              (apply (compose (compose c a_over_c) b_over_ca) doc)) );
    ( "ChangeSet compose produces the same result as individual changes",
      fun () ->
        repeat ~seed:3 100 (fun random _ ->
            let size = r random 20 in
            let doc = doc (random_string random size) in
            let a = random_set random size (r random 5 + 1) in
            let b = random_set random (Change_set.new_length a) (r random 6) in
            assert_string
              (apply b (Change_set.apply a doc))
              (apply (compose a b) doc)) );
    ( "ChangeSet composing is associative",
      fun () ->
        repeat ~seed:4 100 (fun random _ ->
            let size = r random 20 in
            let doc = doc (random_string random size) in
            let a = random_set random size (r random 5 + 1) in
            let b = random_set random (Change_set.new_length a) (r random 6) in
            let c =
              random_set random (Change_set.new_length b) (r random 5 + 1)
            in
            assert_string
              (apply (compose (compose a b) c) doc)
              (apply (compose a (compose b c)) doc)) );
    ( "ChangeSet survives random sequences of changes",
      fun () ->
        repeat ~seed:5 50 (fun random _ ->
            let doc = ref doc10 and text = ref (as_string doc10) in
            let all = ref [] and inverses = ref [] in
            for _ = 1 to 50 do
              let length = Text.length !doc in
              let from, to_, insert = random_edit random length in
              let to_pos = Option.value to_ ~default:from in
              text :=
                String.sub !text 0 from
                ^ Option.value insert ~default:""
                ^ String.sub !text to_pos (length - to_pos);
              let change = set length [ edit from ?to_ ?insert ] in
              all := change :: !all;
              inverses := Change_set.invert change !doc :: !inverses;
              doc := Change_set.apply change !doc;
              assert_string (as_string !doc) !text
            done;
            let composed =
              List.fold_left compose
                (Change_set.empty (Text.length doc10))
                (List.rev !all)
            in
            assert_string (apply composed doc10) !text;
            assert_string
              (apply (Change_set.invert composed doc10) !doc)
              (as_string doc10);
            let restored =
              List.fold_left
                (fun doc inv -> Change_set.apply inv doc)
                !doc !inverses
            in
            assert_string (as_string restored) (as_string doc10)) );
    ( "ChangeSet can be serialized to JSON",
      fun () ->
        repeat ~seed:6 100 (fun random _ ->
            let size = r random 20 + 1 in
            let changes = random_set random size (r random 4) in
            let decoded = Change_set.of_json (Change_set.to_json changes) in
            assert_string
              (Change_set.to_string decoded)
              (Change_set.to_string changes)) );
    ( "Supplemental ChangeSet mapDesc preserves inserted text in JSON",
      fun () ->
        let changes = set 3 [ edit ~insert:"X" 2 ] in
        let identity = Change_set.desc (Change_set.empty 3) in
        let mapped = Change_set.map_desc changes identity in
        match Change_desc.to_json mapped with
        | Json.Array
            [
              Json.Int 2;
              Json.Array [ Json.Int 0; Json.String text ];
              Json.Int 1;
            ] ->
            assert (Utf16.equal text (utf16 "X"))
        | _ -> failwith "Expected mapped change set JSON with inserted text" );
  ]
