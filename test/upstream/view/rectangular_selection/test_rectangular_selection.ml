(* Source-derived cases for CodeMirror View 6.44.2. The upstream view test
   tree has no named rectangular-selection or crosshair cases. *)

open Codemirror_ml_view.Rectangular_selection

let ascii text = Array.init (String.length text) (fun offset -> Char.code text.[offset])

let make_document rows =
  let from = ref 0 in
  let lines =
    Array.of_list
      (List.mapi
         (fun index (units, clusters) ->
           let length = Array.length units in
           let line =
             { number = index + 1; from = !from; length;
               code_unit_at = Array.get units;
               next_cluster_break =
                 (fun offset ->
                   match List.assoc_opt offset clusters with
                   | Some next -> next
                   | None -> offset + 1) }
           in
           from := !from + length + 1;
           line)
         rows)
  in
  let line_at pos = Array.find_opt (fun line -> line.from <= pos && pos <= line.from + line.length) lines in
  { line_at = (fun pos -> Option.get (line_at pos));
    line = (fun number -> lines.(number - 1));
    tab_size = 4 }

let document text =
  make_document (List.map (fun text -> (ascii text, [])) (String.split_on_char '\n' text))

let geometry ?(viewport_start = Some 100.) ?(width = 2.) () =
  { position_at = (fun { y; _ } -> if y < 0. then None else Some (int_of_float y));
    viewport_start_x = (fun () -> viewport_start);
    default_character_width = width }

let pointer pos x = { x; y = float_of_int pos }
let at_column pos column = pointer pos (100. +. (2. *. float_of_int column))

let check item condition = if not condition then failwith item

let check_ranges item expected actual =
  let actual = List.map (fun { anchor; head } -> (anchor, head)) actual in
  if expected <> actual then (
    let show = List.map (fun (anchor, head) -> Printf.sprintf "(%d, %d)" anchor head) in
    failwith (Printf.sprintf "%s: expected [%s], got [%s]"
                item (String.concat "; " (show expected)) (String.concat "; " (show actual))))

let test_rectangle_projection () =
  let normal = geometry () in
  let missing_reference = geometry ~viewport_start:None () in
  let ragged = document "a\tbcdef\nx\nabc\n\t123456" in
  let long = document (String.make 2002 'x') in
  let utf16 =
    make_document
      [ ([| 0xd83d; 0xde03; 0x65; 0x301; 9; 0xd800; 0x7a |], [ (0, 2); (2, 4) ]) ]
  in
  let tab_cluster = make_document [ ([| 0x61; 9; 0x301; 0x62; 0x63 |], [ (1, 3) ]) ] in
  let cases =
    [ ("tabs, ragged rows and virtual columns", ragged, normal,
       at_column 7 5, at_column 21 2, [ (2, 3); (9, 9); (12, 13); (15, 16) ]);
      ("rectangle starts exactly at a middle row's EOL", ragged, normal,
       at_column 7 5, at_column 21 3, [ (2, 3); (9, 9); (13, 13); (15, 16) ]);
      ("interior hit on a later row uses a line-relative offset", document "abc\nabcdefgh", normal,
       at_column 3 1, at_column 10 99, [ (1, 3); (5, 10) ]);
      ("EOL distance rounds a positive half up", document "abcdef", normal,
       pointer 6 105., at_column 5 99, [ (3, 5) ]);
      ("EOL distance left of the reference is absolute", document "abcdef", normal,
       pointer 6 95., at_column 5 99, [ (3, 5) ]);
      ("split surrogate hit counts one cluster", utf16, normal,
       at_column 1 99, at_column 5 99, [ (2, 5) ]);
      ("combining sequence and isolated surrogate keep UTF-16 offsets", utf16, normal,
       at_column 3 99, at_column 6 99, [ (4, 6) ]);
      ("count advances a tab by one code unit while find advances by cluster", tab_cluster, normal,
       at_column 3 99, at_column 5 6, [ (4, 5) ]);
      ("offset 2000 still measures columns", long, normal,
       at_column 0 99, at_column 2000 99, [ (0, 2000) ]);
      ("offset 2001 skips rows longer than the raw end offset", long, normal,
       at_column 0 99, at_column 2001 99, []);
      ("long offsets preserve raw endpoints beyond the document",
       document (String.make 2001 'x' ^ "\nx"), normal,
       at_column 2001 99, at_column 2002 99, [ (0, 4002); (2002, 4004) ]);
      ("missing reference uses the raw fallback and can skip middle rows",
       document "ab\ncde\nf", missing_reference,
       at_column 2 99, at_column 8 99, [ (1, 4); (8, 10) ]) ]
  in
  List.iter
    (fun (item, document, geometry, a, b, expected) ->
      let a = Option.get (point_at document geometry a) and b = Option.get (point_at document geometry b) in
      check_ranges item expected (rectangle_for document a b);
      check_ranges (item ^ " (reverse drag)") expected (rectangle_for document b a))
    cases

type selection = { ranges : raw_range list; main_index : int }

let test_drag_rebase () =
  let before = document "12345\nabcdef\npqrs" and after = document "12345\n!\nab\npqrs" in
  let normal = geometry () and missing_reference = geometry ~viewport_start:None () in
  let selection = { ranges = [ { anchor = 13; head = 13 }; { anchor = 16; head = 15 } ]; main_index = 1 } in
  let none_held = { alt = false; control = false; shift = false; meta = false } in
  let event = { pointer = at_column 12 3; button = 0; modifiers = { none_held with alt = true } } in
  let start ?event_filter event = begin_drag ?event_filter ~document:before ~geometry:normal ~selection event in
  check "default does not accept right mouse button" (start { event with button = 2 } = None);
  check "default requires Alt" (start { event with modifiers = none_held } = None);
  check "a custom filter replaces Alt-primary behavior"
    (Option.is_some (start ~event_filter:(fun event -> event.button = 2)
                       { event with button = 2; modifiers = none_held }));
  check "a custom filter may reject Alt-primary" (start ~event_filter:(fun _ -> false) event = None);
  check "no initial hit" (start { event with pointer = pointer (-1) 100. } = None);
  let mac_mod = { none_held with meta = true } and other_mod = { none_held with control = true } in
  check "Mac adds with Meta" (default_click_adds_range Mac mac_mod && not (default_click_adds_range Mac other_mod));
  check "other platforms add with Control"
    (default_click_adds_range Other other_mod && not (default_click_adds_range Other mac_mod));
  let drag = Option.get (start event) in
  (* Insert "!\n" at offset 6, exactly at the old anchor row's start, and
     delete offsets 8 to 12. Insertion maps the row start before the new text. *)
  let map_pos_before changes pos = List.assoc pos changes in
  let map_selection changes saved =
    let map { anchor; head } = { anchor = List.assoc anchor changes; head = List.assoc head changes } in
    { saved with ranges = List.map map saved.ranges }
  in
  let mapping = { map_pos_before; map_selection } in
  let change = [ (6, 6); (12, 10); (13, 11); (15, 13); (16, 14) ] in
  let drag = rebase_drag ~before ~after ~mapping ~change drag in
  (* The host's ordinary selection constructor performs normalization. This
     test inspects the inputs to that constructor without implementing it. *)
  let create_selection ranges ~append =
    { ranges = ranges @ Option.fold ~none:[] ~some:(fun saved -> saved.ranges) append; main_index = 0 }
  in
  let get geometry multiple point = drag_selection ~document:after ~geometry ~create_selection ~multiple drag point in
  let kept_column = get normal false (at_column 15 4) in
  check_ranges "mapped line start and original virtual column" [ (7, 7); (10, 10); (14, 15) ] kept_column.ranges;
  let clipped_offset = get missing_reference false (at_column 15 4) in
  check_ranges "fallback uses the clipped raw offset" [ (7, 11); (9, 14); (12, 19) ] clipped_offset.ranges;
  let with_saved = get normal true (at_column 15 4) in
  check_ranges "multiple appends the mapped saved ranges after the rectangle"
    [ (7, 7); (10, 10); (14, 15); (11, 11); (14, 13) ] with_saved.ranges;
  check "rectangle supplies initial main range" (with_saved.main_index = 0);
  let verify_saved saved =
    check_ranges "fallback keeps mapped saved ranges" [ (11, 11); (14, 13) ] saved.ranges;
    check "fallback keeps saved main range" (saved.main_index = 1)
  in
  verify_saved (get normal false (pointer (-1) 100.));
  (* The row is longer than the raw offset 2001, so the fallback omits it. *)
  let long = document (String.make 2002 'x') in
  let drag =
    Option.get (begin_drag ~document:long ~geometry:normal ~selection:with_saved
                  { event with pointer = at_column 2001 0 })
  in
  let empty = drag_selection ~document:long ~geometry:normal ~create_selection ~multiple:false drag (at_column 0 0) in
  check "empty mapped rectangle keeps the selection" (empty = with_saved)

let test_crosshair_transitions () =
  let no_mods = { alt = false; control = false; shift = false; meta = false } in
  let check_modifier key code held =
    let start = crosshair ?key () in
    let down = Key_down { key_code = code; held = no_mods } in
    let pressed = Option.get (update_crosshair start down) in
    check "matching keydown activates" (crosshair_is_down pressed);
    check "repeat keydown emits no transition" (update_crosshair pressed down = None);
    let other_up = Key_up { key_code = 65; held } in
    check "unrelated keyup keeps held crosshair" (update_crosshair pressed other_up = None);
    check "unrelated keyup cannot activate" (update_crosshair start other_up = None);
    let own_up = Option.get (update_crosshair pressed (Key_up { key_code = code; held })) in
    check "matching keyup deactivates despite modifier flag" (not (crosshair_is_down own_up));
    let moved = Option.get (update_crosshair own_up (Mouse_move held)) in
    check "mouse move can resynchronize on" (crosshair_is_down moved);
    check "mousemove with same modifier emits no transition" (update_crosshair moved (Mouse_move held) = None);
    let moved = Option.get (update_crosshair moved (Mouse_move no_mods)) in
    check "mouse move can resynchronize off" (not (crosshair_is_down moved));
    let other_down = Option.get (update_crosshair moved (Key_down { key_code = 65; held })) in
    check "keydown can resynchronize from the modifier flag" (crosshair_is_down other_down);
    let other_up = Option.get (update_crosshair other_down (Key_up { key_code = 65; held = no_mods })) in
    check "keyup can clear a missing modifier flag" (not (crosshair_is_down other_up))
  in
  check_modifier None 18 { no_mods with alt = true };
  check_modifier (Some Control) 17 { no_mods with control = true };
  check_modifier (Some Shift) 16 { no_mods with shift = true };
  check_modifier (Some Meta) 91 { no_mods with meta = true }

let () =
  test_rectangle_projection ();
  test_drag_rebase ();
  test_crosshair_transitions ()
