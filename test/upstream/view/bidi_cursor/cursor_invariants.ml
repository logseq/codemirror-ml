(* Supplemental portable contracts, independent of upstream case counts. *)

module State = Codemirror_ml_state
module Bidi = Codemirror_ml_view__Bidi
module Cursor = Codemirror_ml_view__Cursor
module Range = State.Selection_range
module Utf16 = State.Utf16

let check_cursor name pos assoc cursor =
  if Range.head cursor <> pos || Range.assoc cursor <> assoc then
    failwith
      (Printf.sprintf "%s: expected cursor %d/%d, got %d/%d" name pos assoc
         (Range.head cursor) (Range.assoc cursor))

let order (line : State.Text.line) =
  (Bidi.Ltr, Bidi.compute_order line.text Bidi.Ltr [])

let movement () =
  let doc = State.Text.of_string (Utf16.of_utf8 "  abc!\n é") in
  let group ~start ~forward =
    Cursor.move_by_group ~doc ~line_order:order ~start ~forward
      ~categorize:(State.Char_category.categorizer ~word_chars:Utf16.empty)
  in
  check_cursor "forward group absorbs leading whitespace" 5 (-1)
    (group ~start:(Range.cursor 0) ~forward:true);
  check_cursor "backward group crosses the physical line break" 5 1
    (group ~start:(Range.cursor 8) ~forward:false);
  let move ~start ~forward =
    Cursor.move_by_char ~doc ~line_order:order ~start ~forward ()
  in
  check_cursor "forward physical line break" 7 (-1)
    (move ~start:(Range.cursor ~assoc:1 6) ~forward:true);
  check_cursor "backward physical line break" 6 1
    (move ~start:(Range.cursor ~assoc:(-1) 7) ~forward:false);
  check_cursor "logical forward block boundary" 6 1
    (Cursor.line_boundary ~from:0 ~to_:6 ~forward:true);
  check_cursor "logical backward block boundary" 7 (-1)
    (Cursor.line_boundary ~from:7 ~to_:9 ~forward:false)

let surrogate () =
  let text =
    Utf16.of_code_units [| 0x61; 0xd800; 0x5d0; 0x200c; 0xde00; 0x62 |]
  in
  let line = State.Text.line (State.Text.of_lines [ text ]) 1 in
  let spans = Bidi.compute_order text Bidi.Ltr [] in
  let start = Range.cursor 1 in
  match Bidi.move_visually line spans Bidi.Ltr ~start ~forward:true with
  | Some (cursor, over) ->
      if not (Utf16.equal over (Utf16.of_code_units [| 0xd800 |])) then
        failwith "lost the standalone high surrogate in moved text";
      if Range.head cursor <> 2 then
        failwith "surrogate cursor was not one UTF-16 unit wide"
  | None -> failwith "could not move over the lone surrogate"

let atomic_ranges () =
  let make from to_ payload =
    Cursor.Atomic_ranges
      (State.Range_set.singleton
         (State.Range.create ~from ~to_ (State.Range_value.create payload)))
  in
  let atoms = [ make 1 6 "a"; make 5 10 2 ] in
  let pos bias start = Cursor.skip_atomic_ranges atoms ~pos:start ~bias in
  if
    pos Cursor.Toward_end 3 <> 10
    || pos Cursor.Toward_start 8 <> 1
    || pos Cursor.Nearest 9 <> 10
    || pos Cursor.Nearest 1 <> 1
  then failwith "atomic range skipping did not find the expected boundary";
  check_cursor "skip atoms in movement direction" 10 (-1)
    (Cursor.skip_atoms atoms ~old_pos:(Range.cursor 0) (Range.cursor 4));
  let selection =
    State.Editor_selection.create ~main_index:1
      [ Range.range ~anchor:4 2; Range.cursor 11 ]
  in
  let updated = Cursor.skip_atoms_for_selection atoms selection in
  match State.Editor_selection.ranges updated with
  | [ moved; untouched ] ->
      if
        Range.anchor moved <> 10
        || Range.head moved <> 1
        || Range.head untouched <> 11
        || State.Editor_selection.main_index updated <> 1
      then failwith "atomic selection skip changed direction or main selection"
  | _ -> failwith "atomic skip unexpectedly merged these ranges"

let nested_reverse_run () =
  let isolate from to_ inner : Bidi.isolate =
    { from; to_; direction = Bidi.Ltr; inner }
  in
  let text = Utf16.of_utf8 "אaaא٩א" in
  let spans =
    Bidi.compute_order text Bidi.Rtl
      [ isolate 0 6 [ isolate 1 2 []; isolate 2 3 [] ] ]
  in
  let actual =
    Array.map
      (fun (span : Bidi.span) -> (span.from, span.to_, span.level))
      spans
  in
  if
    actual
    <> [| (0, 1, 3); (1, 2, 4); (2, 3, 4); (3, 4, 3); (4, 5, 4); (5, 6, 3) |]
  then
    failwith
      "reverse bidi recursion failed to cover the nested sibling isolates"

let run () =
  movement ();
  surrogate ();
  atomic_ranges ();
  nested_reverse_run ();
  Printf.printf
    "bidi/cursor: supplemental movement, surrogate and atomic-range contracts \
     passed\n\
     %!"
