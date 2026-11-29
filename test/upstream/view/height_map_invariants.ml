open Codemirror_ml_view
module H = Heightmap
module D = H.Document

let check label ok = if not ok then failwith label
let equal actual expected = abs_float (actual -. expected) < 0.000001
let from_lines lines = H.oracle (D.of_line_lengths lines)
let plain oracle = H.create ~oracle ~decorations:[]
let measure height : H.measurement = { height; space_before = 0. }

let adapter_uses_utf16_geometry () =
  (* A surrogate pair, a line break, then a lone surrogate and BMP unit. *)
  let module Source = struct
    type t = int array

    let length = Array.length

    let line data number : D.line =
      if number = 1 then { from = 0; to_ = 2; number }
      else { from = 3; to_ = length data; number }

    let line_at data pos = line data (if pos <= 2 then 1 else 2)
  end in
  let doc =
    D.of_source (module Source) [| 0xd83d; 0xde00; 0x0a; 0xd800; 0x61 |]
  in
  let oracle = H.oracle doc in
  let map = plain oracle in
  let after_pair = H.line_at map ~oracle (By_pos 2) in
  let next_line = H.line_at map ~oracle (By_pos 3) in
  check "UTF-16 length" (H.length map = 5 && H.size map = 1);
  check "newline position is on first line"
    (after_pair.from = 0 && H.block_end after_pair = 2);
  check "lone surrogate occupies one code unit"
    (next_line.from = 3 && H.block_end next_line = 5)

let preserves_sparse_runs_and_snapshots () =
  let line_count = 100_000 in
  let doc = D.of_line_lengths (List.init line_count (fun _ -> 4)) in
  let oracle = H.oracle doc in
  let map = plain oracle in
  check "plain document is one leaf" (H.size map = 1 && H.depth map = 1);
  let changed, flag =
    H.measure map ~oracle ~from:250_000 [ measure 25.; measure 0. ]
  in
  check "measurements only materialize two lines" (H.size changed = 4 && flag);
  let original = H.line_at map ~oracle (By_pos 250_000) in
  let measured = H.line_at changed ~oracle (By_pos 250_000) in
  check "old map is unchanged"
    (equal original.height 14. && equal measured.height 25.);
  let repeated, flag =
    H.measure changed ~oracle ~from:250_000 [ measure 25.; measure 0. ]
  in
  check "repeated measurements have no height change"
    ((not flag) && changed == repeated);
  let right = H.line_at changed ~oracle (By_pos (D.length doc)) in
  check "last line stays addressable"
    (H.block_end right = H.length map
    && equal (H.block_bottom right) (H.height changed))

let repeated_changes_preserve_measures_and_length () =
  let line_count = 128 in
  let lengths = Array.make line_count 5 in
  let doc_of_lengths () = D.of_line_lengths (Array.to_list lengths) in
  let first_doc = doc_of_lengths () in
  let oracle = H.oracle first_doc in
  let heights =
    List.init line_count (fun index -> measure (10. +. float (index mod 5)))
  in
  let first_map, _ = H.measure (plain oracle) ~oracle ~from:0 heights in
  let first_length = H.length first_map and first_height = H.height first_map in
  let doc = ref first_doc and map = ref first_map in
  for turn = 0 to 255 do
    (* Two disjoint edits in each batch, with the second edit shifted by the
       first one. A small same-line change keeps the previous measurement. *)
    let a = turn * 17 mod 48 and b = 64 + (turn * 31 mod 64) in
    let offset index =
      let result = ref 0 in
      for i = 0 to index - 1 do
        result := !result + lengths.(i) + 1
      done;
      !result + 1
    in
    let pos_a = offset a and pos_b = offset b in
    let delta index = if lengths.(index) = 5 then 1 else -1 in
    let delta_a = delta a and delta_b = delta b in
    lengths.(a) <- lengths.(a) + delta_a;
    lengths.(b) <- lengths.(b) + delta_b;
    let next_doc = doc_of_lengths () in
    let oracle = H.oracle next_doc in
    let next =
      H.apply_changes !map ~old_doc:!doc ~oracle ~decorations:[]
        [
          {
            from_a = pos_a;
            to_a = pos_a + max 0 (-delta_a);
            from_b = pos_a;
            to_b = pos_a + max 0 delta_a;
          };
          {
            from_a = pos_b;
            to_a = pos_b + max 0 (-delta_b);
            from_b = pos_b + delta_a;
            to_b = pos_b + delta_a + max 0 delta_b;
          };
        ]
    in
    check "length agrees with revised document"
      (H.length next = D.length next_doc);
    check "small edits keep measured height and balance"
      (H.height next = first_height
      && H.size next = line_count
      && H.depth next <= 12);
    let last = H.line_at next ~oracle (By_pos (D.length next_doc)) in
    check "last line geometry"
      (last.length = lengths.(line_count - 1)
      && H.block_bottom last = first_height);
    doc := next_doc;
    map := next
  done;
  check "seed snapshot still has its original dimensions"
    (H.length first_map = first_length && H.height first_map = first_height)

let leading_space_and_gaps () =
  let oracle = from_lines [ 3; 4; 5 ] in
  let map, _ =
    H.measure (plain oracle) ~oracle ~from:0
      [ { height = 24.; space_before = 5. }; measure 22.; measure 22. ]
  in
  let first = H.line_at map ~oracle (By_pos 0) in
  (match first.content with
  | Composite
      [
        { content = Widget_range None; height = 5.; _ };
        { content = Text 0; top = 5.; height = 19.; _ };
      ] ->
      ()
  | _ -> failwith "line joins implicit space and measured text");
  check "height boundary enters the text block"
    ((H.block_at map ~oracle 5.).content = Text 0);
  let estimated, _ =
    H.measure map ~oracle ~gaps:[ (5, 6) ] ~from:4 [ measure 9. ]
  in
  check "measurement intersecting a line gap falls back to estimated height"
    (equal (H.line_at estimated ~oracle (By_pos 5)).height 14.);
  check "adjacent measurements unchanged"
    (equal (H.line_at estimated ~oracle (By_pos 0)).height 24.
    && equal (H.line_at estimated ~oracle (By_pos 12)).height 22.);
  let estimated, _ =
    H.measure map ~oracle
      ~gaps:[ (10, 11); (0, 0) ]
      ~from:0
      [ measure 18.; measure 19.; measure 20. ]
  in
  check "unsorted gaps expire as the measurement cursor advances"
    (equal (H.line_at estimated ~oracle (By_pos 0)).height 18.
    && equal (H.line_at estimated ~oracle (By_pos 5)).height 19.
    && equal (H.line_at estimated ~oracle (By_pos 12)).height 14.)

let wrapping_force_and_iteration () =
  let doc = D.of_line_lengths [ 80; 80; 80 ] in
  let unwrapped = H.oracle doc in
  let wrapped = H.oracle ~line_wrapping:true ~line_length:30. doc in
  let initial = plain unwrapped in
  let map, changed = H.measure initial ~oracle:wrapped ~force:true ~from:0 [] in
  check "wrapping refresh increases sparse estimate"
    (changed && H.height map > H.height initial && H.size map = 1);
  let lines = ref [] in
  H.iter_lines map ~oracle:wrapped ~from:81 ~to_:162 (fun line ->
      lines := line :: !lines);
  match List.rev !lines with
  | [ second; third ] ->
      check "inclusive query includes its endpoint line"
        (second.from = 81 && third.from = 162
        && equal (H.block_bottom second) third.top)
  | _ -> failwith "unexpected number of lines"

let inline_widgets_affect_layout () =
  let oracle = from_lines [ 4 ] in
  let widget =
    Decoration.Widget.create ~estimated_height:20. ~line_breaks:2 ()
  in
  let deco = Decoration.range (Decoration.widget widget) ~from:2 ~to_:2 in
  let map = H.create ~oracle ~decorations:[ Decoration.set [ deco ] ] in
  let block = H.line_at map ~oracle (By_pos 2) in
  check "inline layout counts widget-generated line breaks"
    (block.content = Text 2
    && equal block.height (20. +. (2. *. H.line_height oracle)));
  check "inline widgets do not consume document positions" (block.length = 4)

let widget_payload_survives_layout () =
  let module Label = struct
    type t = { title : string }

    let equal a b = String.equal a.title b.title
  end in
  let module Family = Decoration.Widget.Make (Label) () in
  let module Other_family = Decoration.Widget.Make (Label) () in
  let label = { Label.title = "diagnostic" } in
  let widget = Family.create ~estimated_height:11. label in
  let other = Other_family.create ~estimated_height:11. label in
  let oracle = from_lines [ 4 ] in
  let deco =
    Decoration.range
      (Decoration.widget ~block:true ~side:(-1) widget)
      ~from:0 ~to_:0
  in
  let map = H.create ~oracle ~decorations:[ Decoration.set [ deco ] ] in
  match (H.block_at map ~oracle 0.).content with
  | Widget_before (Some actual) ->
      check "renderer recovers the typed description"
        (Family.content actual = Some label);
      check "widget descriptions stay inside their family"
        (Other_family.content actual = None
        && not (Decoration.Widget.equal actual other));
      check "widgets compare by their typed description"
        (Decoration.Widget.equal actual (Family.create label))
  | _ -> failwith "expected a block widget before the first line"

let splices_agree_with_full_rebuild () =
  let doc text =
    D.of_line_lengths (List.map String.length (String.split_on_char '\n' text))
  in
  let collect map oracle =
    let lines = ref [] in
    H.iter_lines map ~oracle ~from:0 ~to_:(H.length map) (fun line ->
        lines := line :: !lines);
    List.rev !lines
  in
  let seed = ref 37 in
  let draw n =
    seed := ((!seed * 101) + 17) mod 10007;
    !seed mod n
  in
  let text = ref "one\ntwo\n\nthree\n" in
  let map = ref (plain (H.oracle (doc !text))) in
  for _ = 1 to 150 do
    let old_doc = doc !text in
    let old_lines = collect !map (H.oracle old_doc) in
    let measured_line = List.nth old_lines (draw (List.length old_lines)) in
    let measured, _ =
      H.measure !map ~oracle:(H.oracle old_doc) ~from:measured_line.from
        [ measure 14.; measure 14. ]
    in
    let from = draw (String.length !text + 1) in
    let removed = draw (min 9 (String.length !text - from + 1)) in
    let inserted = [| ""; "\n"; "fo\no"; "xxxx"; "\n\n" |].(draw 5) in
    let stop = from + removed in
    text :=
      String.sub !text 0 from ^ inserted
      ^ String.sub !text stop (String.length !text - stop);
    let oracle = H.oracle (doc !text) in
    map :=
      H.apply_changes measured ~old_doc ~oracle ~decorations:[]
        [
          {
            from_a = from;
            to_a = stop;
            from_b = from;
            to_b = from + String.length inserted;
          };
        ];
    let rebuilt = plain oracle in
    let same_line (a : H.block_info) (b : H.block_info) =
      a.from = b.from && a.length = b.length && equal a.top b.top
      && equal a.height b.height
    in
    check "incremental map matches rebuild after inserting or deleting newlines"
      (H.length !map = String.length !text
      && equal (H.height !map) (H.height rebuilt)
      && List.for_all2 same_line (collect !map oracle) (collect rebuilt oracle)
      )
  done

let height_change_includes_measured_branches () =
  let oracle = from_lines [ 4; 4 ] in
  let map, _ =
    H.measure (plain oracle) ~oracle ~from:0 [ measure 14.; measure 14. ]
  in
  let updated, changed =
    H.measure map ~oracle ~from:0 [ measure 14.0006; measure 14.0006 ]
  in
  check "measured branch growth above the threshold sets the flag"
    (changed && equal (H.height updated) 28.0012)

let cases =
  [
    ("UTF-16 document geometry adapter", adapter_uses_utf16_geometry);
    ( "Sparse runs and immutable measurement snapshots",
      preserves_sparse_runs_and_snapshots );
    ( "Repeated disjoint edits preserve nearby measurements",
      repeated_changes_preserve_measures_and_length );
    ( "Height-change threshold includes measured branches",
      height_change_includes_measured_branches );
    ("Leading space and gap estimation", leading_space_and_gaps);
    ( "Wrapping metric refresh and inclusive enumeration",
      wrapping_force_and_iteration );
    ("Inline widget layout metrics", inline_widgets_affect_layout);
    ( "Block widgets preserve typed adapter payloads",
      widget_payload_survives_layout );
    ( "Structural splices agree with a full rebuild",
      splices_agree_with_full_rebuild );
  ]
