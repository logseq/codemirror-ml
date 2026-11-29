(* Additional shared renderer invariants. Upstream cases live in Test_draw
   and Test_draw_decoration. *)

open Fixture

let utf16_lookup () =
  let units = [| 0x61; 0xd83d; 0xde03; 0xd800; 0x62 |] in
  let source = State.Text.of_lines [ Utf16.of_code_units units ] in
  let editor = create ~decorations:(sets [ mark ~tag_name:"em" 1 4 ]) source in
  let at pos side = Option.get (Doc_view.resolve editor.view ~pos ~side) in
  let offset = at 2 1 in
  let fragment =
    match Tile.content offset.tile with
    | Tile.Text chars -> chars
    | _ -> failwith "expected text tile"
  in
  check "paired and unpaired surrogate code units survived"
    (Utf16.to_code_units fragment = Array.sub units 1 3);
  count 1 offset.offset;
  let node = Tile.handle offset.tile in
  let found = Option.get (Doc_view.find_handle editor.view node) in
  check "offset/handle lookups agree"
    (Tile.handle found == node && Tile.from found = 1 && Tile.to_ found = 4);
  let boundary_before = at 1 (-1) and boundary_after = at 1 1 in
  count 1 boundary_before.offset;
  count 0 boundary_after.offset;
  update_set editor [ replace 1 4 ];
  let interior = at 3 1 in
  count 2 interior.offset;
  check "replacement logical offset"
    (match Tile.content interior.tile with Tile.Widget _ -> true | _ -> false)

let bounded_windows () =
  let length = 250_000 in
  let source = doc (String.make length 'x') in
  let offscreen =
    List.init 20_000 (fun i ->
        mark ~class_name:"hidden" ((2 * i) + 100) ((2 * i) + 101))
  in
  let decorations = sets (w 6 "visible" :: w 1000 "hidden" :: offscreen) in
  let editor =
    create ~ranges:[ (0, 10); (length - 5, length) ] ~decorations source
  in
  check "visible widget only" (!(editor.events) = [ "mount visible" ]);
  check "only gap, short text, and synthetic nodes allocated"
    (!(editor.created) < 15);
  check "size is bounded by rendered substrings"
    (String.length (text editor.root) = 22);
  check "unrendered coordinates have no exact target"
    (Doc_view.resolve editor.view ~pos:1000 ~side:1 = None);
  let before = !(editor.created) and writes = !(editor.writes) in
  update
    ~ranges:[ (0, 10); (length - 5, length) ]
    ~edits:[ edit 1000 1001 (Some "!") ]
    editor;
  count before !(editor.created);
  count writes !(editor.writes)

let disposal_order () =
  let editor = simple "abc" [ point (Updatable.create "red") 1; w 2 "q" ] in
  update_set editor [ point (Updatable.create "blue") 1; w 2 "q" ];
  Doc_view.destroy editor.view;
  Doc_view.destroy editor.view;
  check "updated description is destroyed once in document order"
    (List.rev !(editor.events)
    = [
        "mount red";
        "mount q";
        "update red -> blue";
        "destroy blue";
        "destroy q";
      ])

let run () =
  case "UTF-16 tiles, affinity, and handle lookup" utf16_lookup;
  case "render work stays in visible windows" bounded_windows;
  case "widget lifetime follows the retained host tree" disposal_order
