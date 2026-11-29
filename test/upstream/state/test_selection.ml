(* Ported from CodeMirror's state/test/test-selection.ts (MIT, Marijn Haverbeke and contributors). *)

open Codemirror_ml_state

let range anchor head = Selection_range.range ~anchor head

let endpoints selection =
  Editor_selection.ranges selection
  |> List.map (fun range -> Printf.sprintf "%d/%d" (Selection_range.anchor range) (Selection_range.head range))
  |> String.concat ","

let cases =
  [
    ( "EditorSelection stores ranges with a primary range",
      fun () ->
        let selection = Editor_selection.create ~main_index:1 [ range 0 1; range 3 2; range 4 5 ] in
        let main = Editor_selection.main selection in
        assert (Selection_range.from main = 2);
        assert (Selection_range.to_ main = 3);
        assert (Selection_range.anchor main = 3);
        assert (Selection_range.head main = 2);
        assert (endpoints selection = "0/1,3/2,4/5") );
    ( "EditorSelection merges and sorts ranges when normalizing",
      fun () ->
        let selection =
          Editor_selection.create
            [ range 10 12; range 6 7; range 4 5; range 3 4; range 0 6; range 7 8; range 9 13; range 13 14 ]
        in
        assert (endpoints selection = "0/6,6/7,7/8,9/13,13/14") );
    ( "EditorSelection merges adjacent point ranges when normalizing",
      fun () ->
        let selection =
          Editor_selection.create [ range 10 12; range 12 12; range 12 12; range 10 10; range 8 10 ]
        in
        assert (endpoints selection = "8/10,10/12") );
    ( "EditorSelection preserves the direction of the last range when merging ranges",
      fun () ->
        let selection = Editor_selection.create [ range 0 2; range 10 1 ] in
        assert (endpoints selection = "10/0") );
    ( "Supplemental SelectionRange retains independently mapped endpoints and cursor metadata",
      fun () ->
        let changes =
          Change_set.of_spec ~length:4
            (Edit { from = 0; to_ = Some 4; insert = Some (String (Utf16.of_utf8 "xy")) })
        in
        let range = Selection_range.range ~goal_column:12 ~bidi_level:3 ~assoc:1 ~anchor:1 2 in
        let mapped = Selection_range.map range (Change_set.desc changes) in
        assert (Selection_range.from mapped = 2);
        assert (Selection_range.to_ mapped = 0);
        assert (Selection_range.anchor mapped = 2);
        assert (Selection_range.head mapped = 0);
        assert (Selection_range.assoc mapped = 1);
        assert (Selection_range.goal_column mapped = Some 12);
        assert (Selection_range.bidi_level mapped = Some 3) );
  ]
