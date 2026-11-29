(* Ported from CodeMirror view 6.44.2, test/test-heightmap.ts.
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225/test/test-heightmap.ts *)
open Codemirror_ml_view_model
module H = Heightmap

let doc = H.Document.of_line_lengths
let repeat count value = List.init count (fun _ -> value)
let decoration_sets = function [] -> [] | ranges -> [ Decoration.set ranges ]

let create ?(ranges = []) oracle =
  H.create ~oracle ~decorations:(decoration_sets ranges)

let widget ?side ?block estimated_height at =
  let widget = Decoration.Widget.create ~estimated_height () in
  Decoration.range (Decoration.widget ?side ?block widget) ~from:at ~to_:at

let replacement ?block ?height from to_ =
  let widget =
    Option.map
      (fun estimated_height -> Decoration.Widget.create ~estimated_height ())
      height
  in
  Decoration.range (Decoration.replace ?block ?widget ()) ~from ~to_

let change ?(ranges = []) map ~old_doc ~oracle from_a to_a from_b to_b =
  H.apply_changes map ~old_doc ~oracle ~decorations:(decoration_sets ranges)
    [ { H.from_a; to_a; from_b; to_b } ]

let measure_with_flag map ~oracle ~from heights =
  let measurements =
    List.map (fun height -> { H.height; space_before = 0. }) heights
  in
  H.measure map ~oracle ~from measurements

let measure map ~oracle ~from heights =
  fst (measure_with_flag map ~oracle ~from heights)

let expect_int label expected actual =
  if actual <> expected then
    failwith (Printf.sprintf "%s: expected %d, got %d" label expected actual)

let expect_float label expected actual =
  if actual <> expected then
    failwith
      (Printf.sprintf "%s: expected %.17g, got %.17g" label expected actual)

let expect_float_gt label threshold actual =
  if not (actual > threshold) then
    failwith
      (Printf.sprintf "%s: expected > %.17g, got %.17g" label threshold actual)

let expect_int_lt label threshold actual =
  if actual >= threshold then
    failwith (Printf.sprintf "%s: expected < %d, got %d" label threshold actual)

let expect_string label expected actual =
  if actual <> expected then
    failwith (Printf.sprintf "%s: expected %S, got %S" label expected actual)

let expect_tree expected map =
  expect_string "height map" expected (H.to_debug_string map)

let expect_extent label ~from ~to_ (block : H.block_info) =
  expect_int (label ^ ".from") from block.from;
  expect_int (label ^ ".to") to_ (H.block_end block)

let expect_same_block label (expected : H.block_info) (actual : H.block_info) =
  expect_extent label ~from:expected.from ~to_:(H.block_end expected) actual;
  expect_float (label ^ ".top") expected.top actual.top;
  expect_float (label ^ ".bottom") (H.block_bottom expected)
    (H.block_bottom actual)

let block_type (block : H.block_info) =
  match block.content with
  | H.Text _ -> "Text"
  | H.Widget_before _ -> "WidgetBefore"
  | H.Widget_after _ -> "WidgetAfter"
  | H.Widget_range _ -> "WidgetRange"
  | H.Composite _ -> "Composite"

let components label (block : H.block_info) =
  match block.content with
  | H.Composite blocks -> blocks
  | _ ->
      failwith
        (Printf.sprintf "%s: expected Composite, got %s" label
           (block_type block))

let expect_heights label expected blocks =
  let actual = List.map (fun (block : H.block_info) -> block.height) blocks in
  if actual <> expected then
    let show values =
      "[" ^ String.concat "; " (List.map (Printf.sprintf "%.17g") values) ^ "]"
    in
    failwith
      (Printf.sprintf "%s: expected %s, got %s" label (show expected)
         (show actual))

let cases : (string * (unit -> unit)) list =
  [
    ( "HeightMap starts empty",
      fun () ->
        expect_int "length" 0 (H.length H.empty);
        expect_int "size" 1 (H.size H.empty) );
    ( "HeightMap grows to match the document",
      fun () ->
        let map = create (H.oracle (doc [ 10; 10; 8 ])) in
        expect_int "length" 30 (H.length map) );
    ( "HeightMap separates lines with decorations on them",
      fun () ->
        let oracle = H.oracle (doc [ 10; 10; 20; 5 ]) in
        let map = create ~ranges:[ widget 20. 5; replacement 25 46 ] oracle in
        expect_int "length" 48 (H.length map);
        expect_tree "line(10:20) gap(10) line(26-21)" map );
    ( "HeightMap ignores irrelevant decorations",
      fun () ->
        let oracle = H.oracle (doc [ 10; 10; 20; 5 ]) in
        let widget = Decoration.widget (Decoration.Widget.create ()) in
        let mark = Decoration.mark ~class_name:"ahah" () in
        let map =
          create
            ~ranges:
              [
                Decoration.range widget ~from:5 ~to_:5;
                Decoration.range mark ~from:25 ~to_:46;
              ]
            oracle
        in
        expect_int "length" 48 (H.length map);
        expect_tree "gap(48)" map );
    ( "HeightMap drops decorations from the tree when they are deleted",
      fun () ->
        let text = doc [ 20 ] in
        let oracle = H.oracle text in
        let map = create ~ranges:[ widget 20. 5 ] oracle in
        expect_tree "line(20:20)" map;
        let map = change map ~old_doc:text ~oracle 5 5 5 5 in
        expect_tree "line(20)" map );
    ( "HeightMap updates the length of replaced decorations for changes",
      fun () ->
        let text = doc [ 20 ] in
        let map = create ~ranges:[ replacement 5 15 ] (H.oracle text) in
        let oracle = H.oracle (doc [ 15 ]) in
        let map =
          change ~ranges:[ replacement 5 10 ] map ~old_doc:text ~oracle 7 12 7 7
        in
        expect_tree "line(15-5)" map );
    ( "HeightMap stores information about block widgets",
      fun () ->
        let oracle = H.oracle (doc [ 3; 3; 3 ]) in
        let map =
          create
            ~ranges:
              [
                widget ~side:(-1) ~block:true 10. 0;
                widget ~side:(-1) ~block:true 13. 0;
                widget ~side:1 ~block:true 5. 3;
              ]
            oracle
        in
        expect_tree "block(0)-block(0)-line(3)-block(0) gap(7)" map;
        let line_height = H.line_height oracle in
        expect_float "estimated height"
          (28. +. (3. *. line_height))
          (H.height map);
        let first = H.line_at map ~oracle (H.By_pos 0) in
        expect_heights "first line component heights"
          [ 10.; 13.; line_height; 5. ]
          (components "first line" first);
        let second = H.line_at map ~oracle (H.By_pos 4) in
        expect_float "second line top" (28. +. line_height) second.top;
        let map = measure map ~oracle ~from:0 [ 8.; 12.; 10.; 20.; 40.; 20. ] in
        expect_tree "block(0)-block(0)-line(3)-block(0) line(3) line(3)" map;
        expect_float "measured height" 110. (H.height map) );
    ( "HeightMap stores information about block ranges",
      fun () ->
        let oracle = H.oracle (doc [ 3; 3; 3; 3; 3; 3 ]) in
        let map =
          create
            ~ranges:
              [
                widget ~side:(-1) ~block:true 10. 4;
                replacement ~block:true ~height:40. 4 11;
                widget ~side:1 ~block:true 15. 11;
                (* An inclusive range covers widgets after its start or before its end. *)
                widget ~side:1 ~block:true 20. 16;
                replacement ~block:true ~height:50. 16 19;
                widget ~side:(-1) ~block:true 10. 19;
              ]
            oracle
        in
        expect_tree "gap(3) block(0)-block(7)-block(0) gap(3) block(3) gap(3)"
          map;
        let map = measure map ~oracle ~from:4 [ 5.; 5.; 5.; 5.; 10.; 5. ] in
        expect_float "measured height"
          (H.line_height oracle +. 35.)
          (H.height map) );
    ( "HeightMap handles empty lines correctly",
      fun () ->
        let text = doc [ 0; 0; 0; 0; 0 ] in
        let map =
          create
            ~ranges:
              [
                widget ~side:(-1) ~block:true 10. 1;
                replacement ~block:true ~height:20. 2 2;
                widget ~side:1 ~block:true 30. 3;
              ]
            (H.oracle text)
        in
        expect_tree "gap(0) block(0)-line(0) block(0) line(0)-block(0) gap(0)"
          map;
        let oracle = H.oracle (doc [ 0; 1; 0 ]) in
        let map = change map ~old_doc:text ~oracle 1 3 1 2 in
        expect_tree "gap(3)" map );
    ( "HeightMap joins ranges",
      fun () ->
        let text = doc [ 10; 10; 10; 10 ] in
        let map = create ~ranges:[ replacement 16 27 ] (H.oracle text) in
        expect_tree "gap(10) line(21-11) gap(10)" map;
        let oracle = H.oracle (doc [ 13 ]) in
        let map = change map ~old_doc:text ~oracle 5 38 5 8 in
        expect_tree "gap(13)" map );
    ( "HeightMap joins lines",
      fun () ->
        let text = doc [ 10; 10; 10 ] in
        let map =
          create ~ranges:[ replacement 2 5; widget 20. 24 ] (H.oracle text)
        in
        expect_tree "line(10-3) gap(10) line(10:20)" map;
        let oracle = H.oracle (doc [ 20 ]) in
        let map =
          change
            ~ranges:[ replacement 2 5; widget 20. 12 ]
            map ~old_doc:text ~oracle 10 22 10 10
        in
        expect_tree "line(20-3:20)" map );
    ( "HeightMap materializes lines for measured heights",
      fun () ->
        let oracle = H.oracle (doc [ 10; 10; 10; 10 ]) in
        let map = measure (create oracle) ~oracle ~from:11 [ 28.; 14.; 5. ] in
        expect_tree "gap(10) line(10) line(10) line(10)" map;
        expect_float "measured height" 61. (H.height map) );
    ( "HeightMap doesn't set the heightChanged flag for small within-line \
       replacements",
      fun () ->
        let text = doc [ 10; 10; 10 ] in
        let oracle = H.oracle text in
        let map = measure (create oracle) ~oracle ~from:0 [ 12.; 12.; 12. ] in
        let oracle = H.oracle (doc [ 10; 11; 10 ]) in
        let map = change map ~old_doc:text ~oracle 21 21 21 22 in
        let _, changed =
          measure_with_flag map ~oracle ~from:0 [ 12.; 12.; 12. ]
        in
        if changed then failwith "heightChanged: expected false, got true" );
    ( "HeightMap can update lines across the tree",
      fun () ->
        let oracle = H.oracle (doc (repeat 100 10)) in
        let map = measure (create oracle) ~oracle ~from:0 (repeat 100 12.) in
        expect_float "initial height" 1200. (H.height map);
        expect_int "initial size" 100 (H.size map);
        let map = measure map ~oracle ~from:55 (repeat 90 10.) in
        expect_float "updated height" 1020. (H.height map);
        expect_int "updated size" 100 (H.size map) );
    ( "HeightMap balances a big tree",
      fun () ->
        let text = doc (repeat 100 30) in
        let oracle = H.oracle text in
        let map = measure (create oracle) ~oracle ~from:0 (repeat 100 15.) in
        expect_float "initial height" 1500. (H.height map);
        expect_int "initial size" 100 (H.size map);
        expect_int_lt "initial depth" 9 (H.depth map);
        let text2 = doc (repeat 20 30) in
        let oracle = H.oracle text2 in
        let map = change map ~old_doc:text ~oracle 0 (31 * 80) 0 0 in
        expect_int "size after deletion" 20 (H.size map);
        expect_int_lt "depth after deletion" 7 (H.depth map);
        let len = H.Document.length text2 in
        let text3 = doc (repeat 20 30 @ repeat 200 3) in
        let oracle = H.oracle text3 in
        let map = change map ~old_doc:text2 ~oracle len len len (len + 800) in
        let map = measure map ~oracle ~from:(len + 1) (repeat 200 10.) in
        expect_int "size after insertion" 220 (H.size map);
        expect_int_lt "depth after insertion" 12 (H.depth map) );
    ( "HeightMap can handle inserting a line break",
      fun () ->
        let text = doc [ 3; 3; 3 ] in
        let oracle = H.oracle text in
        let map = measure (create oracle) ~oracle ~from:0 [ 10.; 10.; 10. ] in
        expect_int "initial size" 3 (H.size map);
        let oracle = H.oracle (doc [ 3; 0; 3; 3 ]) in
        let map = change map ~old_doc:text ~oracle 3 3 3 4 in
        let map = measure map ~oracle ~from:0 [ 10.; 10.; 10.; 10. ] in
        expect_int "size after insertion" 4 (H.size map);
        expect_float "height after insertion" 40. (H.height map) );
    ( "HeightMap can handle insertion in the middle of a line",
      fun () ->
        let text = doc [ 3; 3; 3 ] in
        let oracle = H.oracle text in
        let map = measure (create oracle) ~oracle ~from:0 [ 10.; 10.; 10. ] in
        let oracle = H.oracle (doc [ 3; 4; 3; 3; 5; 3 ]) in
        let map = change map ~old_doc:text ~oracle 5 5 5 20 in
        let map =
          measure map ~oracle ~from:0 [ 10.; 10.; 10.; 10.; 10.; 10. ]
        in
        expect_int "size after insertion" 6 (H.size map);
        expect_float "height after insertion" 60. (H.height map) );
    ( "HeightMap properly shrinks gaps when partially replaced",
      fun () ->
        let text = doc [ 9; 9; 9; 9; 9; 9; 9 ] in
        let oracle = H.oracle text in
        let map = measure (create oracle) ~oracle ~from:20 [ 10.; 10.; 10. ] in
        expect_tree "gap(19) line(9) line(9) line(9) gap(19)" map;
        let map =
          change
            ~ranges:[ replacement 15 55 ]
            map ~old_doc:text ~oracle 15 55 15 55
        in
        expect_tree "gap(9) line(49-40) gap(9)" map );
    ( "HeightMap blockAt finds blocks in a gap",
      fun () ->
        let oracle = H.oracle (doc [ 3; 3; 3; 3; 3 ]) in
        let map = create oracle in
        let block1 = H.block_at map ~oracle 0. in
        expect_extent "block 1" ~from:0 ~to_:3 block1;
        expect_float "block 1 top" 0. block1.top;
        let bottom1 = H.block_bottom block1 in
        expect_float_gt "block 1 bottom" 0. bottom1;
        expect_string "block 1 type" "Text" (block_type block1);
        let block2 = H.block_at map ~oracle (bottom1 +. 1.) in
        expect_extent "block 2" ~from:4 ~to_:7 block2;
        expect_float "block 2 top" bottom1 block2.top;
        expect_float_gt "block 2 bottom" bottom1 (H.block_bottom block2);
        let block3 = H.block_at map ~oracle 1e9 in
        expect_extent "block 3" ~from:16 ~to_:19 block3;
        expect_float "block 3 bottom" (H.height map) (H.block_bottom block3) );
    ( "HeightMap blockAt finds blocks in lines",
      fun () ->
        let oracle = H.oracle (doc [ 3; 3; 3; 3 ]) in
        let map =
          measure (create oracle) ~oracle ~from:0 [ 10.; 20.; 10.; 30. ]
        in
        let block1 = H.block_at map ~oracle (-100.) in
        expect_extent "block 1" ~from:0 ~to_:3 block1;
        expect_float "block 1 top" 0. block1.top;
        expect_float "block 1 bottom" 10. (H.block_bottom block1);
        expect_string "block 1 type" "Text" (block_type block1);
        let block2 = H.block_at map ~oracle 39. in
        expect_extent "block 2" ~from:8 ~to_:11 block2;
        expect_float "block 2 top" 30. block2.top;
        expect_float "block 2 bottom" 40. (H.block_bottom block2);
        let block3 = H.block_at map ~oracle 77. in
        expect_extent "block 3" ~from:12 ~to_:15 block3;
        expect_float "block 3 top" 40. block3.top;
        expect_float "block 3 bottom" 70. (H.block_bottom block3) );
    ( "HeightMap blockAt finds widget blocks",
      fun () ->
        let oracle = H.oracle (doc [ 3; 3; 3; 3 ]) in
        let map =
          create
            ~ranges:
              [
                widget ~side:(-1) ~block:true 100. 4;
                replacement ~block:true ~height:30. 8 11;
                widget ~side:1 ~block:true 0. 15;
              ]
            oracle
        in
        let block1 = H.block_at map ~oracle 0. in
        expect_extent "block 1" ~from:0 ~to_:3 block1;
        let block2 = H.block_at map ~oracle (block1.height +. 1.) in
        expect_extent "block 2" ~from:4 ~to_:4 block2;
        expect_float "block 2 top" block1.height block2.top;
        expect_float "block 2 height" 100. block2.height;
        expect_string "block 2 type" "WidgetBefore" (block_type block2);
        let top3 = H.block_bottom block2 +. block1.height in
        let block3 = H.block_at map ~oracle (top3 +. 10.) in
        expect_extent "block 3" ~from:8 ~to_:11 block3;
        expect_float "block 3 top" top3 block3.top;
        expect_float "block 3 height" 30. block3.height;
        expect_string "block 3 type" "WidgetRange" (block_type block3);
        let block4 =
          H.block_at map ~oracle (H.block_bottom block3 +. block1.height)
        in
        expect_string "block 4 type" "WidgetAfter" (block_type block4) );
    ( "HeightMap lineAt finds lines in gaps",
      fun () ->
        let oracle = H.oracle (doc [ 3; 3; 3; 3 ]) in
        let map = create oracle in
        let line_at = H.line_at map ~oracle in
        let line1 = line_at (H.By_pos 0) in
        expect_extent "line 1" ~from:0 ~to_:3 line1;
        expect_float "line 1 top" 0. line1.top;
        expect_same_block "line 1 by height" line1 (line_at (H.By_height 0.));
        let line2 = line_at (H.By_pos (H.block_end line1 + 1)) in
        expect_extent "line 2" ~from:4 ~to_:7 line2;
        let bottom1 = H.block_bottom line1 in
        expect_float "line 2 top" bottom1 line2.top;
        expect_same_block "line 2 by height" line2
          (line_at (H.By_height (bottom1 +. 1.)));
        let line3 = line_at (H.By_pos 15) in
        expect_extent "line 3" ~from:12 ~to_:15 line3;
        expect_float "line 3 bottom" (H.height map) (H.block_bottom line3);
        expect_same_block "line 3 by height" line3 (line_at (H.By_height 1e9))
    );
    ( "HeightMap lineAt finds lines in lines",
      fun () ->
        let oracle = H.oracle (doc [ 3; 3; 3; 3 ]) in
        let map =
          measure (create oracle) ~oracle ~from:0 [ 10.; 10.; 20.; 10. ]
        in
        let line_at = H.line_at map ~oracle in
        let line1 = line_at (H.By_pos 0) in
        expect_extent "line 1" ~from:0 ~to_:3 line1;
        expect_float "line 1 top" 0. line1.top;
        expect_float "line 1 bottom" 10. (H.block_bottom line1);
        expect_same_block "line 1 by height" line1 (line_at (H.By_height 9.));
        let line2 = line_at (H.By_pos 9) in
        expect_extent "line 2" ~from:8 ~to_:11 line2;
        expect_float "line 2 top" 20. line2.top;
        expect_float "line 2 bottom" 40. (H.block_bottom line2);
        expect_same_block "line 2 by height" line2 (line_at (H.By_height 39.))
    );
    ( "HeightMap lineAt includes adjacent widgets in lines",
      fun () ->
        let oracle = H.oracle (doc [ 3; 3; 3; 3 ]) in
        let map =
          create
            ~ranges:
              [
                widget ~side:(-1) ~block:true 100. 4;
                replacement ~block:true ~height:30. 7 8;
                widget ~side:1 ~block:true 0. 15;
              ]
            oracle
        in
        let line_at = H.line_at map ~oracle in
        let line1 = line_at (H.By_pos 4) in
        expect_extent "line 1" ~from:4 ~to_:11 line1;
        expect_int "line 1 component count" 4
          (List.length (components "line 1" line1));
        expect_same_block "line 1 near top" line1
          (line_at (H.By_height (line1.top +. 1.)));
        expect_same_block "line 1 near bottom" line1
          (line_at (H.By_height (H.block_bottom line1 -. 1.)));
        expect_same_block "line 1 midpoint" line1
          (line_at (H.By_height (line1.top +. (line1.height /. 2.))));
        expect_same_block "line 1 at position 5" line1 (line_at (H.By_pos 5));
        expect_same_block "line 1 at position 7" line1 (line_at (H.By_pos 7));
        expect_same_block "line 1 at position 11" line1 (line_at (H.By_pos 11));
        let line2 = line_at (H.By_height (H.height map)) in
        expect_extent "line 2" ~from:12 ~to_:15 line2;
        expect_int "line 2 component count" 2
          (List.length (components "line 2" line2));
        expect_same_block "line 2 near top" line2
          (line_at (H.By_height (line2.top +. 1.))) );
  ]
