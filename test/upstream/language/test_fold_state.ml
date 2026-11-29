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

let () = List.iter (fun (_, run) -> run ()) upstream_cases
