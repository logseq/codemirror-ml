(* Adapted from CodeMirror State 6.7.6 (test/test-rangeset.ts), MIT licensed.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. *)

open Codemirror_ml_state
module Set = Range_set
module Cursor = Set.Cursor
module Diagnostics = Set.For_testing

type value = { name : string option; pos : int option }

let value_kind = Range_value.create_kind ~equal:(fun a b -> a.name = b.name)

let mk ?start_side ?end_side ?(point = false) ?name ?pos from to_ =
  let empty = from = to_ in
  let end_side =
    match (end_side, start_side) with
    | Some side, _ | None, Some side -> side
    | None, None -> if empty then 1 else -1
  in
  let start_side = Option.value ~default:1 start_side in
  let name = match name with Some "" -> None | name -> name in
  let value =
    Range_value.create ~kind:value_kind ~start_side ~end_side
      ~point:(empty || point) { name; pos }
  in
  Range.create ~from ~to_ value

let mark from to_ name = mk ~name from to_
let at ?start_side ?name pos = mk ?start_side ?name pos pos

let compare_from (a : value Range.t) (b : value Range.t) =
  Int.compare a.from b.from

let changes edits =
  let collect (from, to_, width) =
    let insert =
      if width = 0 then []
      else
        let text = Utf16.of_utf8 (String.make width 'x') in
        [
          Change_set.Edit
            { from; to_ = Some to_; insert = Some (Change_set.String text) };
        ]
    in
    let remove =
      if from < to_ then
        [ Change_set.Edit { from; to_ = Some to_; insert = None } ]
      else []
    in
    insert @ remove
  in
  Change_set.desc
    (Change_set.of_spec ~length:5100
       (Change_set.Specs (List.concat_map collect edits)))

let small_ranges = List.init 5000 (fun i -> mk ~pos:i i (i + 1 + (i mod 4)))
let set0 = lazy (Set.of_ranges small_ranges)
let base () = Lazy.force set0

let with_long_ranges () =
  Set.of_ranges
    (List.stable_sort compare_from
       (small_ranges @ [ mk ~pos:1000 1000 4000; mk ~pos:2000 2000 3000 ]))

let check_set set =
  let count = ref 0 in
  Set.between set ~from:0 ~to_:(Set.length set) (fun from _ value ->
      incr count;
      Option.iter
        (fun pos -> assert (from = pos))
        (Range_value.payload value).pos;
      true);
  assert (!count = Set.size set)

let assert_sorted_error ranges =
  match Set.of_ranges ranges with
  | _ -> failwith "Expected a sorted-range error"
  | exception Invalid_argument message ->
      let word = "sorted" in
      let width = String.length word in
      let rec contains i =
        i + width <= String.length message
        && (String.sub message i width = word || contains (i + 1))
      in
      assert (contains 0)

let rec collect cursor acc f =
  match Cursor.current cursor with
  | None -> List.rev acc
  | Some range ->
      let item = f range in
      Cursor.next cursor;
      collect cursor (item :: acc) f

let test_map ranges edits expected =
  let mapped = Set.map (Set.of_ranges ranges) (changes edits) in
  assert (
    collect (Set.iter mapped) [] (fun range -> (range.from, range.to_))
    = expected)

let top_chunk_count set = List.length (Diagnostics.top_chunks set)

let test_compare ?edits ?filter ?(add = []) ?prepare set expected =
  let text_diff = changes (Option.value ~default:[] edits) in
  let updated = if Option.is_some edits then Set.map set text_diff else set in
  let updated = Set.update ~add ?filter updated in
  let on_chunk_access =
    match prepare with Some f -> f updated | None -> ignore
  in
  let ranges = ref [] in
  let add_range from to_ =
    match !ranges with
    | prev_to :: rest when prev_to = from -> ranges := to_ :: rest
    | rest -> ranges := to_ :: from :: rest
  in
  Diagnostics.compare ~on_chunk_access ~old_sets:[ set ] ~new_sets:[ updated ]
    ~text_diff
    {
      compare_range = (fun from to_ _ _ -> add_range from to_);
      compare_point = (fun from to_ _ _ -> add_range from to_);
      bound_change = None;
    };
  assert (List.rev !ranges = expected)

let named_values values =
  String.concat "/"
    (List.filter_map
       (fun value ->
         match (Range_value.payload value).name with
         | None when Range_value.point value -> Some "POINT"
         | name -> name)
       values)

let test_spans sets from to_ expected =
  let spans = ref [] in
  let span from to_ active _ =
    let name = named_values active in
    let label = if name = "" then "" else "=" ^ name in
    spans := (string_of_int (to_ - from) ^ label) :: !spans
  in
  let point from to_ value _ _ _ =
    let width = if to_ > from then string_of_int (to_ - from) ^ "=" else "" in
    let name =
      match (Range_value.payload value).name with
      | None -> "ø"
      | Some name -> "[" ^ name ^ "]"
    in
    spans := (width ^ name) :: !spans
  in
  ignore (Set.spans sets ~from ~to_ { span; point });
  assert (String.concat " " (List.rev !spans) = expected)

let cases : (string * (unit -> unit)) list =
  [
    ( "RangeSet divides a set into chunks and layers",
      fun () ->
        let set = with_long_ranges () in
        assert (Set.size set = 5002);
        assert (top_chunk_count set > 1);
        assert (Set.size (Diagnostics.next_layer set) > 0);
        check_set set );
    ( "RangeSet complains about misordered ranges",
      fun () ->
        assert_sorted_error [ mk 8 9; mk 7 10 ];
        assert_sorted_error [ at ~start_side:1 1; at ~start_side:(-1) 1 ] );
    ( "RangeSet update can add ranges",
      fun () ->
        let set = Set.update ~add:[ mk ~pos:4000 4000 4000 ] (base ()) in
        assert (Set.size set = 5001);
        assert (
          Diagnostics.same_chunk
            (List.hd (Diagnostics.top_chunks set))
            (List.hd (Diagnostics.top_chunks (base ())))) );
    ( "RangeSet update can add a large amount of ranges",
      fun () ->
        let ranges = List.init 2000 (fun i -> at (i * 2)) in
        let set = Set.update ~add:ranges (base ()) in
        assert (Set.size set = 2000 + Set.size (base ()));
        check_set set );
    ( "RangeSet update can filter ranges",
      fun () ->
        let set = Set.update ~filter:(fun from _ _ -> from >= 2500) (base ()) in
        assert (Set.size set = 2500);
        assert (top_chunk_count set < top_chunk_count (base ()));
        check_set set );
    ( "RangeSet update can filter all over",
      fun () ->
        let set =
          Set.update ~filter:(fun from _ _ -> from mod 200 >= 100) (base ())
        in
        assert (Set.size set = 2500);
        check_set set );
    ( "RangeSet update collapses the chunks when removing almost all ranges",
      fun () ->
        let set =
          Set.update
            ~filter:(fun from _ _ -> from = 500 || from = 501)
            (base ())
        in
        assert (Set.size set = 2);
        assert (top_chunk_count set = 1) );
    ( "RangeSet update calls filter on precisely those ranges touching the \
       filter range",
      fun () ->
        let ranges = List.init 1000 (fun i -> mk ~pos:i i (i + 1)) in
        let called = ref [] in
        let filter from to_ _ =
          called := (from, to_) :: !called;
          true
        in
        ignore
          (Set.update ~filter ~filter_from:400 ~filter_to:600
             (Set.of_ranges ranges));
        assert (List.length !called = 202);
        assert (List.rev !called = List.init 202 (fun j -> (399 + j, 400 + j)))
    );
    ( "RangeSet update returns the empty set when filter removes everything",
      fun () ->
        assert (Set.update ~filter:(fun _ _ _ -> false) (base ()) == Set.empty)
    );
    ( "RangeSet map can map through changes",
      fun () ->
        test_map
          [ at 1; at 4; at 10 ]
          [ (0, 0, 1); (2, 3, 0); (8, 8, 20) ]
          [ (2, 2); (4, 4); (30, 30) ] );
    ( "RangeSet map takes inclusivity into account",
      fun () ->
        test_map
          [ mk ~start_side:(-1) ~end_side:1 1 2 ]
          [ (1, 1, 2); (2, 2, 2) ]
          [ (1, 6) ] );
    ( "RangeSet map uses side to determine mapping of points",
      fun () ->
        test_map
          [
            mk ~start_side:(-1) ~end_side:(-1) 1 1;
            mk ~start_side:1 ~end_side:1 1 1;
          ]
          [ (1, 1, 2) ]
          [ (1, 1); (3, 3) ] );
    ( "RangeSet map defaults to exclusive on both sides",
      fun () -> test_map [ mk 1 2 ] [ (1, 1, 2); (4, 4, 2) ] [ (3, 4) ] );
    ( "RangeSet map drops point ranges",
      fun () -> test_map [ mk 1 2 ] [ (1, 2, 0); (1, 1, 1) ] [] );
    ( "RangeSet map drops ranges in deleted regions",
      fun () -> test_map [ mk 1 2; at 3 ] [ (0, 4, 0) ] [] );
    ( "RangeSet map shrinks ranges",
      fun () ->
        test_map
          [ mk 2 4; mk 2 8; mk 6 8 ]
          [ (3, 7, 0) ]
          [ (2, 3); (2, 4); (3, 4) ] );
    ( "RangeSet map leaves point ranges on change boundaries",
      fun () -> test_map [ at 2; at 4 ] [ (2, 4, 6) ] [ (2, 2); (8, 8) ] );
    ( "RangeSet map can collapse chunks",
      fun () ->
        let smaller = Set.map (base ()) (changes [ (30, 4500, 0) ]) in
        assert (top_chunk_count smaller < top_chunk_count (base ()));
        assert (Set.map smaller (changes [ (0, 1000, 0) ]) == Set.empty) );
    ( "RangeSet map rearranges points that change order",
      fun () ->
        let set =
          Set.of_ranges
            [ at ~name:"a" ~start_side:1 1; at ~name:"b" ~start_side:(-1) 2 ]
        in
        let cursor = Set.iter (Set.map set (changes [ (1, 2, 0) ])) in
        let check name =
          let range = Option.get (Cursor.current cursor) in
          assert (range.from = 1);
          assert ((Range_value.payload range.value).name = Some name);
          Cursor.next cursor
        in
        check "b";
        check "a";
        assert (Option.is_none (Cursor.current cursor)) );
    ( "RangeSet map spills ranges that overlap",
      fun () ->
        let set =
          Set.of_ranges
            [ mk ~name:"a" ~end_side:1 0 1; mk ~name:"b" ~start_side:(-1) 2 3 ]
        in
        let set = Set.map set (changes [ (1, 2, 0) ]) in
        let set = Set.map set (changes [ (1, 1, 1) ]) in
        assert (Diagnostics.next_layer set != Set.empty) );
    ( "RangeSet map spills ranges that mapping puts out of order",
      fun () ->
        test_map
          [
            mk ~start_side:(-1) ~end_side:1 0 1;
            mk ~start_side:(-1) ~end_side:1 2 3;
            at ~start_side:(-2) 4;
          ]
          [ (0, 4, 0) ]
          [ (0, 0); (0, 0); (0, 0) ] );
    ( "RangeSet map rearranges a point that moves before several others",
      fun () ->
        let set =
          Set.of_ranges
            [
              at ~name:"a" ~start_side:0 1;
              at ~name:"b" ~start_side:1 1;
              at ~name:"c" ~start_side:1 1;
              at ~name:"d" ~start_side:0 7;
            ]
        in
        let mapped = Set.map set (changes [ (1, 7, 0) ]) in
        let names =
          collect (Set.iter mapped) [] (fun range ->
              assert (range.from = 1);
              assert (range.to_ = 1);
              (Range_value.payload range.value).name)
        in
        assert (names = [ Some "a"; Some "d"; Some "b"; Some "c" ]) );
    ( "RangeSet map keeps chunk offsets relative when reordering points",
      fun () ->
        test_map
          [
            at ~start_side:0 10;
            at ~start_side:1 10;
            at ~start_side:1 10;
            at ~start_side:0 16;
          ]
          [ (10, 16, 0) ]
          [ (10, 10); (10, 10); (10, 10); (10, 10) ] );
    ( "RangeSet map keeps a point after a range that starts before it",
      fun () ->
        test_map
          [
            mk ~start_side:(-1) ~end_side:1 0 10;
            mk ~start_side:(-1) ~end_side:1 12 20;
            at ~start_side:0 25;
          ]
          [ (15, 25, 0) ]
          [ (0, 10); (12, 15); (15, 15) ] );
    ( "RangeSet compare notices added ranges",
      fun () ->
        test_compare
          ~add:[ mark 3 9 "b"; mark 106 107 "b" ]
          (Set.of_ranges [ mark 2 4 "a"; mark 8 11 "a" ])
          [ 3; 9; 106; 107 ] );
    ( "RangeSet compare notices deleted ranges",
      fun () ->
        test_compare
          ~filter:(fun from _ _ -> from <> 5 && from <> 20)
          (Set.of_ranges
             [ mark 4 6 "a"; mark 5 7 "b"; mark 6 8 "c"; mark 20 30 "d" ])
          [ 5; 7; 20; 30 ] );
    ( "RangeSet compare recognizes identical ranges",
      fun () ->
        test_compare
          ~add:[ mark 10 40 "a" ]
          ~filter:(fun _ _ _ -> false)
          (Set.of_ranges [ mark 0 50 "a" ])
          [ 0; 10; 40; 50 ] );
    ( "RangeSet compare skips changes",
      fun () ->
        test_compare
          ~edits:[ (5, 15, 20) ]
          ~filter:(fun _ _ _ -> false)
          (Set.of_ranges [ mark 0 20 "a" ])
          [ 0; 5; 25; 30 ] );
    ( "RangeSet compare ignores identical sub-nodes",
      fun () ->
        let set =
          Set.of_ranges (List.init 1000 (fun i -> mark i (i + 1) "a"))
        in
        let prepare updated =
          let shared = List.hd (Diagnostics.top_chunks updated) in
          assert (
            Diagnostics.same_chunk shared (List.hd (Diagnostics.top_chunks set)));
          fun id -> if Diagnostics.same_chunk id shared then failwith "NO TOUCH"
        in
        test_compare
          ~edits:[ (900, 1000, 0) ]
          ~add:[ mark 850 860 "b" ]
          ~prepare set [ 850; 860 ] );
    ( "RangeSet compare ignores changes in points",
      fun () ->
        let ranges =
          mk ~point:true 3 997
          :: List.init 500 (fun i -> mark (i * 2) ((i * 2) + 1) "a")
        in
        let set = Set.of_ranges (List.stable_sort compare_from ranges) in
        test_compare ~edits:[ (300, 500, 100) ] set [] );
    ( "RangeSet compare notices adding a point",
      fun () ->
        test_compare
          ~add:[ mk ~point:true 40 80 ]
          (Set.of_ranges [ mk ~point:true 3 50 ])
          [ 50; 80 ] );
    ( "RangeSet compare notices removing a point",
      fun () ->
        test_compare
          ~filter:(fun _ _ _ -> false)
          (Set.of_ranges [ mk ~point:true 3 50 ])
          [ 3; 50 ] );
    ( "RangeSet compare can handle multiple changes",
      fun () ->
        let ranges =
          List.init 100 (fun i ->
              let from = i * 2 in
              let to_ = from + 1 + ((from + 49) / 50) in
              mark from to_ (Printf.sprintf "%d-%d" from to_))
        in
        test_compare
          ~edits:[ (0, 0, 50); (50, 100, 0); (150, 200, 0) ]
          ~filter:(fun from _ _ -> from mod 50 > 0)
          (Set.of_ranges ranges)
          [ 50; 51; 100; 103; 148; 153 ] );
    ( "RangeSet compare reports point decorations with different cover",
      fun () ->
        let set =
          Set.of_ranges
            [
              mk ~start_side:1 ~end_side:(-1) 0 4;
              mk ~point:true ~start_side:(-1) ~end_side:1 1 3;
            ]
        in
        test_compare ~edits:[ (2, 4, 0) ] set [ 1; 2 ] );
    ( "RangeSet spans separates the range in covering spans",
      fun () ->
        let set =
          Set.of_ranges [ mark 3 8 "one"; mark 5 8 "two"; mark 10 12 "three" ]
        in
        test_spans [ set ] 0 15 "3 2=one 3=two/one 2 2=three 3" );
    ( "RangeSet spans can retrieve a limited range",
      fun () ->
        let ranges =
          mark 0 200 "wide"
          :: List.init 100 (fun i ->
              mark (i * 2) ((i * 2) + 2) ("span" ^ string_of_int i))
        in
        test_spans
          [ Set.of_ranges ranges ]
          20 26 "2=span10/wide 2=span11/wide 2=span12/wide" );
    ( "RangeSet spans reads from multiple sets at once",
      fun () ->
        let one =
          Set.of_ranges [ mark 2 3 "x"; mark 5 10 "y"; mark 10 12 "z" ]
        in
        let two = Set.of_ranges [ mark 0 6 "a"; mark 10 12 "b" ] in
        test_spans [ one; two ] 0 12 "2=a 1=x/a 2=a 1=y/a 4=y 2=z/b" );
    ( "RangeSet spans orders active ranges by origin set",
      fun () ->
        let one = Set.of_ranges [ mark 2 10 "a"; mark 20 30 "a" ] in
        let two =
          Set.of_ranges [ mark 3 4 "b"; mark 8 12 "b"; mark 18 22 "b" ]
        in
        let three = Set.of_ranges [ mark 0 25 "c" ] in
        test_spans [ one; two; three ] 0 25
          "2=c 1=a/c 1=a/b/c 4=a/c 2=a/b/c 2=b/c 6=c 2=b/c 2=a/b/c 3=a/c" );
    ( "RangeSet spans doesn't get confused by same-place points",
      fun () ->
        let set =
          Set.of_ranges [ at ~name:"a" 1; at ~name:"b" 1; at ~name:"c" 1 ]
        in
        test_spans [ set ] 0 2 "1 [a] [b] [c] 1" );
    ( "RangeSet spans properly resyncs active ranges after points",
      fun () ->
        let set =
          Set.of_ranges
            [
              mark 0 20 "r1";
              mark 1 10 "r2";
              mk ~name:"p" ~point:true 3 12;
              mark 4 8 "r3";
              mark 5 20 "r4";
            ]
        in
        test_spans [ set ] 0 20 "1=r1 2=r2/r1 9=[p] 8=r4/r1" );
    ( "RangeSet spans doesn't split spans on ignored ranges",
      fun () ->
        let set =
          Set.of_ranges [ mark 0 10 "a"; mk ~name:"b" ~point:true 20 30 ]
        in
        let ranges = ref [] in
        let add from to_ = ranges := to_ :: from :: !ranges in
        ignore
          (Set.spans ~min_point_size:0 [ set ] ~from:0 ~to_:30
             {
               span = (fun from to_ _ _ -> add from to_);
               point = (fun from to_ _ _ _ _ -> add from to_);
             });
        assert (List.rev !ranges = [ 0; 20; 20; 30 ]) );
    ( "RangeSet spans omits points that are covered by the previous point",
      fun () ->
        let points = ref 0 in
        let set =
          Set.of_ranges [ mk ~point:true 0 4; mark 1 5 "a"; mk ~point:true 2 4 ]
        in
        ignore
          (Set.spans [ set ] ~from:0 ~to_:10
             {
               span = (fun _ _ _ _ -> ());
               point = (fun _ _ _ _ _ _ -> incr points);
             });
        assert (!points = 1) );
    ( "RangeSet spans puts smaller spans inside bigger ones with the same rank",
      fun () ->
        let set =
          Set.of_ranges
            [ mark 0 3 "x"; mark 0 1 "a"; mark 1 2 "b"; mark 2 3 "c" ]
        in
        test_spans [ set ] 0 3 "1=a/x 1=b/x 1=c/x" );
    ( "RangeSet iter iterates over ranges",
      fun () ->
        let count = ref 0 in
        let cursor = Set.iter (with_long_ranges ()) in
        while Option.is_some (Cursor.current cursor) do
          let range = Option.get (Cursor.current cursor) in
          let expected =
            if !count > 2001 then !count - 2
            else if !count > 1000 then !count - 1
            else !count
          in
          assert (range.from = expected);
          incr count;
          Cursor.next cursor
        done;
        assert (!count = 5002) );
    ( "RangeSet iter can iterate over a subset",
      fun () ->
        let cursor = Set.iter ~from:1000 (base ()) in
        let rec scan count =
          match Cursor.current cursor with
          | Some range when range.from <= 2000 ->
              assert (range.to_ = range.from + 1 + (range.from mod 4));
              Cursor.next cursor;
              scan (count + 1)
          | _ -> assert (count = 1003)
        in
        scan 0 );
    ( "RangeSet between iterates over ranges",
      fun () ->
        let found = ref 0 in
        Set.between (base ()) ~from:100 ~to_:200 (fun from to_ _ ->
            assert (to_ = from + 1 + (from mod 4));
            assert (to_ >= 100);
            assert (from <= 200);
            incr found;
            true);
        assert (!found = 103) );
    ( "RangeSet between returns ranges in a zero-length set",
      fun () ->
        let found = ref [] in
        Set.between
          (Set.of_ranges [ mk 0 0 ])
          ~from:0 ~to_:0
          (fun from to_ _ ->
            found := to_ :: from :: !found;
            true);
        assert (List.rev !found = [ 0; 0 ]) );
  ]
