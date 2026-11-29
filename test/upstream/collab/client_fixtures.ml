(* Adapted from @codemirror/collab 6.1.1, test/test-collab.ts, at
   b793fbc1992bdcad24e7c366b12b4c1e8d245327.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others, MIT License. *)

open Codemirror_ml_state
open Collab
module History = Codemirror_ml_commands.State_history

type server = {
  peers : Editor_state.t array;
  mutable updates : wire_update list;
  mutable delayed : int list;
}

let string text = Change_set.String (Utf16.of_utf8 text)

let server ?(n = 2) ?(extensions = []) ?shared_effects doc =
  let peers =
    Array.init n (fun _ ->
        let extensions =
          Extension.group
            (History.history () :: collab ?shared_effects () :: extensions)
        in
        Editor_state.create ~doc:(string doc) ~extensions
          ~clock:(fun () -> 1_000_000.)
          ())
  in
  { peers; updates = []; delayed = [] }

let sync server client =
  let state = server.peers.(client) in
  match List.drop (get_synced_version state) server.updates with
  | [] -> ()
  | updates ->
      server.peers.(client) <- Transaction.state (receive_updates state updates)

let broadcast server client =
  if not (List.mem client server.delayed) then (
    sync server client;
    let sendable = sendable_updates server.peers.(client) in
    if sendable <> [] then
      server.updates <-
        server.updates @ List.map (fun local -> local.update) sendable;
    Array.iteri
      (fun peer _ -> if peer <> client then sync server peer)
      server.peers)

let dispatch server client tr =
  server.peers.(client) <- Transaction.state tr;
  broadcast server client

let update server client spec =
  dispatch server client (Editor_state.update server.peers.(client) [ spec ])

let head state =
  Selection_range.head (Editor_selection.main (Editor_state.selection state))

let type_text server client ?at text =
  let from = Option.value ~default:(head server.peers.(client)) at in
  let text = Utf16.of_utf8 text in
  let changes =
    Change_set.Edit { from; to_ = None; insert = Some (String text) }
  in
  let selection = Editor_selection.single (from + Utf16.length text) in
  update server client (Transaction.spec ~changes ~selection ())

let delete server client from to_ =
  let changes = Change_set.Edit { from; to_ = Some to_; insert = None } in
  update server client (Transaction.spec ~changes ())

let select server client pos =
  update server client
    (Transaction.spec ~selection:(Editor_selection.single pos) ())

let isolate server client =
  let annotation =
    Annotation.of_ History.isolate_history Codemirror_ml_commands.History.Full
  in
  update server client (Transaction.spec ~annotations:[ annotation ] ())

let replay plan server client =
  Option.iter (dispatch server client) (plan server.peers.(client))

let undo = replay History.undo
let redo = replay History.redo

let equal_string expected actual =
  if not (String.equal expected actual) then
    failwith (Printf.sprintf "expected %S, got %S" expected actual)

let converge server expected =
  Array.iter
    (fun state ->
      equal_string expected (Utf16.to_utf8 (Editor_state.slice_doc state ())))
    server.peers

let delay server client run =
  let previous = server.delayed in
  server.delayed <- client :: previous;
  Fun.protect ~finally:(fun () -> server.delayed <- previous) run;
  broadcast server client

let simple_changes () =
  let s = server "" in
  type_text s 0 "hi";
  type_text s 1 ~at:2 "ok";
  type_text s 0 ~at:4 "!";
  type_text s 1 ~at:0 "...";
  converge s "...hiok!"

let multiple_local_changes () =
  let s = server "" in
  type_text s 0 "hi";
  delay s 0 (fun () ->
      type_text s 0 "A";
      type_text s 1 ~at:2 "X";
      type_text s 0 "B";
      type_text s 1 "Y");
  converge s "hiXYAB"

let three_peers () =
  let s = server ~n:3 "" in
  type_text s 0 "A";
  type_text s 1 "U";
  type_text s 2 "X";
  type_text s 0 "B";
  type_text s 1 "V";
  type_text s 2 "Y";
  converge s "XYUVAB"

let three_peers_multiple_steps () =
  let s = server ~n:3 "" in
  type_text s 0 "A";
  delay s 1 (fun () ->
      type_text s 1 "U";
      type_text s 2 "X";
      type_text s 0 "B";
      type_text s 1 "V";
      type_text s 2 "Y");
  converge s "XYUVAB"

let supports_undo () =
  let s = server "" in
  type_text s 0 "A";
  type_text s 1 "a";
  type_text s 0 "B";
  undo s 1;
  converge s "AB";
  type_text s 1 "b";
  type_text s 0 "C";
  converge s "bABC"

let supports_redo () =
  let s = server "" in
  type_text s 0 "A";
  type_text s 1 "a";
  type_text s 0 "B";
  undo s 1;
  redo s 1;
  type_text s 1 "b";
  type_text s 0 "C";
  converge s "abABC"

let deep_undo () =
  let s = server "hello bye" in
  select s 0 5;
  select s 1 9;
  type_text s 0 "!";
  type_text s 1 "!";
  isolate s 0;
  delay s 0 (fun () ->
      type_text s 0 " ...";
      type_text s 1 " ,,,");
  isolate s 0;
  type_text s 0 "*";
  type_text s 1 "*";
  undo s 0;
  converge s "hello! ... bye! ,,,*";
  undo s 0;
  undo s 0;
  converge s "hello bye! ,,,*";
  redo s 0;
  redo s 0;
  redo s 0;
  converge s "hello! ...* bye! ,,,*";
  undo s 0;
  undo s 0;
  converge s "hello! bye! ,,,*";
  undo s 1;
  converge s "hello! bye"

let clashing_events () =
  let s = server "okay!" in
  type_text s 0 ~at:5 "A";
  delay s 0 (fun () ->
      type_text s 0 ~at:3 "B";
      type_text s 0 ~at:4 "C";
      type_text s 0 ~at:0 "D";
      delete s 1 1 4);
  converge s "DoBC!A";
  undo s 0;
  undo s 0;
  converge s "o!A";
  if head s.peers.(0) <> 3 then failwith "expected selection head at 3"

let conflicting_steps () =
  let s = server "abcde" in
  delay s 0 (fun () ->
      delete s 0 2 3;
      type_text s 0 "x";
      delete s 1 1 4);
  undo s 0;
  undo s 0;
  converge s "ace"

let simultaneous_typing () =
  let s = server "A B" in
  delay s 0 (fun () ->
      type_text s 0 ~at:1 "1";
      type_text s 0 "2";
      type_text s 1 ~at:3 "x";
      type_text s 1 "y");
  converge s "A12 Bxy";
  undo s 0;
  converge s "A Bxy";
  undo s 1;
  converge s "A B"

let initial_version () =
  let state =
    Editor_state.create ~extensions:(collab ~start_version:20 ()) ()
  in
  if get_synced_version state <> 20 then failwith "expected version 20"

let reconfigured_id () =
  let extension = collab () in
  let state = Editor_state.create ~extensions:extension () in
  let spec =
    Transaction.spec
      ~effects:[ State_effect.of_ State_effect.reconfigure extension ]
      ()
  in
  let state2 = Transaction.state (Editor_state.update state [ spec ]) in
  equal_string (get_client_id state) (get_client_id state2)

let origin_transaction () =
  let state = Editor_state.create ~extensions:(collab ()) () in
  let changes =
    Change_set.Edit { from = 0; to_ = None; insert = Some (string "hi") }
  in
  let tr = Editor_state.update state [ Transaction.spec ~changes () ] in
  match sendable_updates (Transaction.state tr) with
  | [ local ] when local.origin == tr -> ()
  | _ -> failwith "missing originating transaction identity"

type mark = { from : int; to_ : int; id : string }

let map_mark mark desc =
  let from = Change_desc.map_pos desc ~assoc:1 mark.from in
  let to_ = Change_desc.map_pos desc ~assoc:(-1) mark.to_ in
  if from >= to_ then None else Some { mark with from; to_ }

let shared_effects () =
  let add_mark = State_effect.define ~map:map_mark () in
  let marks =
    State_field.define
      ~create:(fun _ -> [])
      ~update:(fun marks tr ->
        let desc = Change_set.desc (Transaction.changes tr) in
        let mapped = List.filter_map (fun mark -> map_mark mark desc) marks in
        let added =
          List.filter_map (State_effect.get add_mark) (Transaction.effects tr)
        in
        List.sort (fun a b -> String.compare a.id b.id) (mapped @ added))
      ()
  in
  let s =
    server
      ~extensions:[ State_field.extension marks ]
      ~shared_effects:(fun tr ->
        List.filter (State_effect.is add_mark) (Transaction.effects tr))
      "hello"
  in
  let add client mark =
    update s client
      (Transaction.spec ~effects:[ State_effect.of_ add_mark mark ] ())
  in
  let marks_at client =
    Editor_state.field s.peers.(client) marks
    |> List.map (fun { from; to_; id } -> Printf.sprintf "%d-%d=%s" from to_ id)
    |> String.concat ","
  in
  delay s 0 (fun () ->
      delay s 1 (fun () ->
          add 0 { from = 1; to_ = 3; id = "a" };
          add 1 { from = 3; to_ = 5; id = "b" };
          type_text s 0 ~at:4 "A";
          type_text s 1 ~at:0 "B";
          equal_string "1-3=a" (marks_at 0);
          equal_string "4-6=b" (marks_at 1)));
  converge s "BhellAo";
  equal_string "2-4=a,4-7=b" (marks_at 0);
  equal_string "2-4=a,4-7=b" (marks_at 1)

let utf16_receive_and_echo () =
  let doc =
    Change_set.String
      (Utf16.of_code_units [| 0x61; 0xd83d; 0xde00; 0xd800; 0x62 |])
  in
  let extensions =
    Extension.group
      [
        collab ~client_id:"local" ();
        Facet.of_ Editor_state.change_filter (fun tr ->
            if
              Change_set.new_length (Transaction.changes tr)
              < Change_set.length (Transaction.changes tr)
            then Cancel
            else Allow);
      ]
  in
  let initial = Editor_state.create ~doc ~extensions () in
  let changes =
    Change_set.Edit { from = 4; to_ = None; insert = Some (string "X") }
  in
  let origin = Editor_state.update initial [ Transaction.spec ~changes () ] in
  let local = Transaction.state origin in
  let deletion =
    Editor_state.changes initial
      (Change_set.Edit { from = 1; to_ = Some 3; insert = None })
  in
  let foreign =
    receive_updates local
      [ { changes = deletion; client_id = "remote"; effects = None } ]
  in
  if
    Transaction.annotation foreign Transaction.remote <> Some true
    || Transaction.annotation foreign Transaction.add_to_history <> Some false
  then failwith "missing remote history annotations";
  let synced = Transaction.state foreign in
  let expected = Utf16.of_code_units [| 0x61; 0xd800; 0x58; 0x62 |] in
  if not (Utf16.equal expected (Editor_state.slice_doc synced ())) then
    failwith
      "remote deletion did not preserve UTF-16 positions and lone surrogate";
  match sendable_updates synced with
  | [ pending ] when pending.origin == origin ->
      let echo = receive_updates synced [ pending.update ] in
      if
        Transaction.doc_changed echo
        || Transaction.annotation echo Transaction.remote <> None
      then
        failwith
          "local acknowledgement must not repeat the edit or mark it remote";
      let confirmed = Transaction.state echo in
      if get_synced_version confirmed <> 2 || sendable_updates confirmed <> []
      then
        failwith
          "remote edit and local acknowledgement must advance the confirmed \
           version"
  | _ -> failwith "remapping must preserve the pending transaction's origin"

let run () =
  List.iter
    (fun (name, check) ->
      try
        check ();
        Printf.printf "ok - collab %s\n%!" name
      with failure -> failwith (name ^ ": " ^ Printexc.to_string failure))
    [
      ("converges for simple changes", simple_changes);
      ("converges for multiple local changes", multiple_local_changes);
      ("converges with three peers", three_peers);
      ( "converges with three peers with multiple steps",
        three_peers_multiple_steps );
      ("supports undo", supports_undo);
      ("supports redo", supports_redo);
      ("supports deep undo", deep_undo);
      ("support undo with clashing events", clashing_events);
      ("handles conflicting steps", conflicting_steps);
      ("can undo simultaneous typing", simultaneous_typing);
      ("allows you to set the initial version", initial_version);
      ("client ids survive reconfiguration", reconfigured_id);
      ("associates transaction info with local changes", origin_transaction);
      ("supports shared effects", shared_effects);
      ("receives and confirms UTF-16 changes", utf16_receive_and_echo);
    ]
