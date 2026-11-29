(* Ported from CodeMirror Language 6.13.1 (test/test-fold.ts), MIT licensed.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. *)

open Codemirror_ml_state
module Fold = Codemirror_ml_language.Fold

let doc = Change_set.String (Utf16.of_utf8 "1\n2\n3\n4\n5\n6\n7\n8\n")

let create () =
  Editor_state.create ~doc
    ~extensions:(State_field.extension Fold.fold_state)
    ()

let apply state effects =
  Editor_state.update state [ Transaction.spec ~effects () ]
  |> Transaction.state

let ranges state =
  let result = ref [] in
  Range_set.between (Editor_state.field state Fold.fold_state)
    ~from:0 ~to_:100_000_000 (fun from to_ _ ->
      result := Printf.sprintf "%d-%d" from to_ :: !result;
      true);
  String.concat " " (List.rev !result)

let expect expected state =
  let actual = ranges state in
  if actual <> expected then
    failwith (Printf.sprintf "Expected folds %S, got %S" expected actual)

let test_stores_fold_state () =
  let state =
    apply (create ())
      [
        State_effect.of_ Fold.fold_effect { from = 0; to_ = 3 };
        State_effect.of_ Fold.fold_effect { from = 4; to_ = 7 };
      ]
  in
  expect "0-3 4-7" state;
  let state =
    apply state [ State_effect.of_ Fold.unfold_effect { from = 4; to_ = 7 } ]
  in
  expect "0-3" state

let test_stores_fold_state_as_json () =
  let state =
    apply (create ())
      [
        State_effect.of_ Fold.fold_effect { from = 4; to_ = 7 };
        State_effect.of_ Fold.fold_effect { from = 8; to_ = 11 };
      ]
  in
  let fields = [ ("fold", State_field.Field Fold.fold_state) ] in
  let state =
    Editor_state.from_json ~fields (Editor_state.to_json ~fields state)
  in
  expect "4-7 8-11" state

let upstream_cases =
  [ (15, test_stores_fold_state); (26, test_stores_fold_state_as_json) ]

let test_editor_fold_keymap () =
  let module View = Codemirror_ml_view in
  let module Editor = View.Editor_view in
  let source = "a {\n  b {\n    c\n  }\n}\nd {\n  e\n}" in
  let fold_service _state from _to =
    match from with
    | 0 -> Some { Fold.from = 3; to_ = 20 }
    | 4 -> Some { Fold.from = 9; to_ = 18 }
    | 22 -> Some { Fold.from = 25; to_ = 30 }
    | _ -> None
  in
  let run platform fold_modifiers =
    let messages = ref [] and decoration_sets = ref [] in
    let host =
      {
        View.View_host.inert with
        keymap_platform = platform;
        announce = (fun values -> messages := List.map Utf16.to_utf8 values);
        render =
          (fun request ->
            decoration_sets := View.View_host.tile_decorations request;
            false);
      }
    in
    let extensions =
      Extension.group
        [
          Facet.of_ Fold.fold_service fold_service;
          Facet.of_ Editor.keymap Codemirror_ml_language.Editor_fold.fold_keymap;
        ]
    in
    let editor =
      Editor.create ~host
        ~doc:(Change_set.String (Utf16.of_utf8 source))
        ~extensions ()
    in
    let press name modifiers =
      Editor.handle_keydown editor
        {
          View.Keymap.key = View.Keymap.key_of_name name;
          base_key = None;
          shifted_key = None;
          is_modifier = false;
          modifiers;
        }
    in
    let assert_display expected =
      expect expected (Editor.state editor);
      let ranges = ref [] in
      List.iter
        (fun decorations ->
          Range_set.between (View.Decoration.indexed_ranges decorations)
            ~from:0 ~to_:(String.length source) (fun from to_ value ->
              let decoration = Range_value.payload value in
              if View.Decoration.kind decoration = Replace then
                ranges := (from, to_) :: !ranges;
              true))
        !decoration_sets;
      let rendered =
        List.sort compare !ranges
        |> List.map (fun (from, to_) -> Printf.sprintf "%d-%d" from to_)
        |> String.concat " "
      in
      assert (rendered = expected)
    in
    assert (not (press "]" fold_modifiers).handled);
    assert (Editor_state.field_opt (Editor.state editor) Fold.fold_state = None);
    assert (press "[" fold_modifiers).handled;
    assert_display "3-20";
    assert (!messages = [ "Folded lines 1 to 5." ]);
    assert (press "]" fold_modifiers).handled;
    assert_display "";
    assert (!messages = [ "Unfolded lines 1 to 5." ]);
    let all_modifiers =
      { View.Keymap.no_modifiers with ctrl = true; alt = true }
    in
    assert (press "[" all_modifiers).handled;
    assert_display "3-20 25-30";
    assert (press "]" all_modifiers).handled;
    assert_display "";
    assert (not (press "]" all_modifiers).handled);
    ignore (Editor.destroy editor)
  in
  run View.Keymap.Linux
    { View.Keymap.no_modifiers with ctrl = true; shift = true };
  run View.Keymap.Mac { View.Keymap.no_modifiers with meta = true; alt = true }

let () =
  List.iter (fun (_, run) -> run ()) upstream_cases;
  test_editor_fold_keymap ()
