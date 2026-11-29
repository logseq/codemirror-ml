(* Adapted from @codemirror/collab 6.1.1, test/test-rebasing-collab.ts, at
   b793fbc1992bdcad24e7c366b12b4c1e8d245327.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others, MIT License. *)

open Collab
open Codemirror_ml_state
module History = Codemirror_ml_commands.State_history

type scenario = {
  start : Text.t;
  mutable doc : Text.t;
  mutable accepted : wire_update list;
  mutable peers : (string * Editor_state.t ref) list;
}

let doc_string doc = Utf16.to_utf8 (Text.to_string doc)

let start initial =
  let doc =
    Text.of_lines (List.map Utf16.of_utf8 (String.split_on_char '\n' initial))
  in
  { start = doc; doc; accepted = []; peers = [] }

let peer scenario id =
  match List.assoc_opt id scenario.peers with
  | Some peer -> peer
  | None ->
      let extensions =
        Extension.group [ History.history (); collab ~client_id:id () ]
      in
      let peer =
        ref
          (Editor_state.create ~doc:(Change_set.Text scenario.start) ~extensions
             ~clock:(fun () -> 1_000_000.)
             ())
      in
      scenario.peers <- scenario.peers @ [ (id, peer) ];
      peer

let update ?effects client_id changes = { client_id; changes; effects }

let descriptor (entry : wire_update) =
  { client_id = entry.client_id; desc = Change_set.desc entry.changes }

let unwrap = function Ok value -> value | Error reason -> failwith reason

let send scenario state =
  let proposed =
    List.map (fun local -> local.update) (sendable_updates state)
  in
  let over = List.drop (get_synced_version state) scenario.accepted in
  let accepted =
    unwrap (rebase_updates proposed ~over:(List.map descriptor over))
  in
  List.iter
    (fun entry -> scenario.doc <- Change_set.apply entry.changes scenario.doc)
    accepted;
  scenario.accepted <- scenario.accepted @ accepted

let receive scenario peer =
  match List.drop (get_synced_version !peer) scenario.accepted with
  | [] -> ()
  | over -> peer := Transaction.state (receive_updates !peer over)

type event =
  | Send
  | Receive
  | Undo
  | Append of string
  | Edit of (int * int * string) list

let edits specs =
  Change_set.Specs
    (List.map
       (fun (from, to_, text) ->
         Change_set.Edit
           { from; to_ = Some to_; insert = Some (String (Utf16.of_utf8 text)) })
       specs)

let edit peer specs =
  peer :=
    Transaction.state
      (Editor_state.update !peer [ Transaction.spec ~changes:(edits specs) () ])

let doc_length state = Text.length (Editor_state.doc state)

let step scenario (id, event) =
  let peer = peer scenario id in
  match event with
  | Send -> send scenario !peer
  | Receive -> receive scenario peer
  | Undo ->
      Option.iter (fun tr -> peer := Transaction.state tr) (History.undo !peer)
  | Append text ->
      let pos = doc_length !peer in
      edit peer [ (pos, pos, text) ]
  | Edit specs -> edit peer specs

let check_doc label expected actual =
  if actual <> expected then
    failwith (Printf.sprintf "%s: expected %S, got %S" label expected actual)

let flush scenario expected =
  List.iter (fun (_, peer) -> send scenario !peer) scenario.peers;
  let doc = doc_string scenario.doc in
  let expected = Option.value ~default:doc expected in
  check_doc "authority" expected doc;
  List.iter
    (fun (id, peer) ->
      receive scenario peer;
      check_doc ("peer " ^ id) expected (doc_string (Editor_state.doc !peer));
      if sendable_updates !peer <> [] then
        failwith ("unconfirmed updates for peer " ^ id))
    scenario.peers

let send id = (id, Send)
let receive id = (id, Receive)
let append id text = (id, Append text)
let replace id from into text = (id, Edit [ (from, into, text) ])
let insert id at text = replace id at at text

let scripted =
  [
    ( "works for simple cases",
      "bcd",
      "abcde",
      [ insert "a" 0 "a"; insert "b" 3 "e"; send "a" ] );
    ( "works for multiple rebased changes",
      "abc",
      "0abcde",
      [
        insert "a" 3 "d"; insert "a" 4 "e"; insert "b" 0 "0"; send "b"; send "a";
      ] );
    ( "works for multiple peer changes",
      "abc",
      "01abcde",
      [
        insert "a" 3 "d";
        insert "a" 4 "e";
        insert "b" 0 "0";
        insert "b" 1 "1";
        send "b";
        send "a";
      ] );
    ( "works with local unconfirmed changes",
      "x",
      "0xyz",
      [
        append "a" "y";
        insert "b" 0 "0";
        send "b";
        send "a";
        append "a" "z";
        receive "a";
      ] );
    ( "works with multiple local unconfirmed changes",
      "x",
      "!x01yz",
      [
        append "a" "y";
        insert "b" 1 "0";
        insert "b" 2 "1";
        send "b";
        send "a";
        append "a" "z";
        insert "a" 0 "!";
        receive "a";
      ] );
    ( "works with local changes sandwiched between peer changes",
      "-",
      "UVW-XY!Z",
      [
        append "a" "X";
        append "a" "Y";
        insert "b" 0 "U";
        insert "b" 1 "V";
        send "b";
        send "a";
        receive "b";
        insert "b" 2 "W";
        insert "b" 6 "!";
        send "b";
        append "a" "Z";
        receive "a";
      ] );
    ( "works when multiple sets of local changes are in-flight",
      "123",
      "AB1XY2Z.3?",
      [
        insert "a" 1 "X";
        insert "a" 2 "Y";
        insert "b" 0 "A";
        insert "b" 1 "B";
        send "a";
        send "b";
        receive "b";
        insert "a" 4 "Z";
        insert "a" 5 ".";
        send "a";
        receive "b";
        append "b" "?";
        send "b";
      ] );
    ( "can handle two changesets from the same client on top of each other",
      "abcde",
      "ay?yyxde",
      [
        insert "b" 3 "x";
        send "b";
        replace "a" 1 3 "yyy";
        send "a";
        insert "a" 2 "?";
      ] );
    ( "properly undoes rebased changes",
      "one two",
      "? two",
      [
        replace "a" 4 7 "three";
        replace "b" 0 3 "?";
        send "b";
        send "a";
        receive "a";
        ("a", Undo);
      ] );
  ]

let describe_event (id, event) =
  let detail =
    match event with
    | Send -> "send"
    | Receive -> "receive"
    | Undo -> "undo"
    | Append text -> Printf.sprintf "append %S" text
    | Edit specs ->
        "edit "
        ^ String.concat " "
            (List.map
               (fun (from, into, text) ->
                 Printf.sprintf "[%d,%d) -> %S" from into text)
               specs)
  in
  id ^ " " ^ detail

let randomized () =
  let peers = [| "a"; "b"; "c" |] in
  let alphabet = "abcdefghijklmnopqrstuvwxyz     .!?" in
  for seed = 0 to 99 do
    let random = Random.State.make [| 0x434d; seed |] in
    let pick bound = if bound = 0 then 0 else Random.State.int random bound in
    let text n =
      String.init n (fun _ -> alphabet.[pick (String.length alphabet)])
    in
    let change len =
      let kind = pick 10 in
      let from = pick len in
      if kind < 7 then (from, from, text 1)
      else
        let into = from + pick (min (len - from) 5) in
        let insert = if kind = 9 then text (2 + pick 6) else "" in
        (from, into, insert)
    in
    let scenario = start (text (5 + pick seed)) in
    let events = ref [] in
    try
      for _ = 1 to seed + 10 do
        let id = peers.(pick (Array.length peers)) in
        let kind = pick 6 in
        let event =
          if kind < 4 then
            let length = doc_length !(peer scenario id) in
            (id, Edit (List.init 3 (fun _ -> change length)))
          else if kind = 4 then send id
          else receive id
        in
        events := event :: !events;
        step scenario event
      done;
      flush scenario None
    with failure ->
      failwith
        (Printf.sprintf "seed %d, start %S\n%s\n%s" seed
           (doc_string scenario.start)
           (String.concat "\n" (List.rev_map describe_event !events))
           (Printexc.to_string failure))
  done

let authority_effects () =
  let doc = Text.of_string (Utf16.of_utf8 "abcdef") in
  let changes length specs = Change_set.of_spec ~length (edits specs) in
  let mark =
    State_effect.define
      ~map:(fun (label, pos) desc ->
        Change_desc.map_pos_tracked desc ~assoc:1 ~mode:Track_after pos
        |> Option.map (fun pos -> (label, pos)))
      ()
  in
  let marks values = List.map (State_effect.of_ mark) values in
  let foreign = update "b" (changes 6 [ (2, 3, "") ]) in
  let first =
    update "a"
      ~effects:(marks [ ("inserted", 1); ("deleted", 3); ("moved", 5) ])
      (changes 6 [ (1, 1, "X") ])
  in
  let identity = Change_set.empty 7 in
  let proposed =
    [
      first;
      update "a" identity;
      update "a" ~effects:[] identity;
      update "a" ~effects:(marks [ ("deleted", 3) ]) identity;
    ]
  in
  let mapped = unwrap (rebase_updates proposed ~over:[ descriptor foreign ]) in
  let mapped_effects =
    List.map
      (fun entry -> Option.map (List.map (State_effect.get mark)) entry.effects)
      mapped
  in
  if
    mapped_effects
    <> [
         Some [ Some ("inserted", 1); Some ("moved", 4) ];
         None;
         Some [];
         Some [];
       ]
  then
    failwith
      "expected effect order, rebased positions, deletion, and optional effects";
  let final =
    List.fold_left
      (fun text entry -> Change_set.apply entry.changes text)
      (Change_set.apply foreign.changes doc)
      mapped
  in
  check_doc "authority" "aXbdef" (doc_string final)

let run_case name f =
  try
    f ();
    Printf.printf "ok - %s\n%!" name
  with failure -> failwith (name ^ ": " ^ Printexc.to_string failure)

let randomized_case = ("rebasing collab works for random input", randomized)

let run () =
  List.iter
    (fun (name, initial, expected, events) ->
      run_case ("rebasing collab " ^ name) (fun () ->
          let state = start initial in
          List.iter (step state) events;
          flush state (Some expected)))
    scripted;
  let name, run = randomized_case in
  run_case name run;
  run_case "authority rebasing maps optional effects in the updated coordinates"
    authority_effects
