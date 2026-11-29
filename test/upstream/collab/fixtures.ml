(* Adapted from @codemirror/collab 6.1.1, test/test-rebasing-collab.ts, at
   bf7e21fc94eca5fdea5212cadc8be725bd72d3df.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others, MIT License. *)

open Collab
module Change = Change_model
module Rebase = Make (Change.Ops)

type wire_update = (Change.t, Change.state_effect) update

type peer = {
  mutable doc : string;
  mutable version : int;
  mutable pending : Change.t list;
}

type scenario = {
  start : string;
  mutable doc : string;
  mutable accepted : wire_update list;
  mutable peers : (string * peer) list;
}

let start doc = { start = doc; doc; accepted = []; peers = [] }

let peer scenario id =
  match List.assoc_opt id scenario.peers with
  | Some peer -> peer
  | None ->
      let peer = { doc = scenario.start; version = 0; pending = [] } in
      scenario.peers <- scenario.peers @ [ (id, peer) ];
      peer

let update ?effects client_id changes = { client_id; changes; effects }

let descriptor (entry : wire_update) =
  { client_id = entry.client_id; desc = Change.Ops.describe entry.changes }

let unwrap = function Ok value -> value | Error reason -> failwith reason

let send scenario id (peer : peer) =
  let proposed = List.map (update id) peer.pending in
  let over = List.drop peer.version scenario.accepted in
  let accepted =
    unwrap (Rebase.rebase_updates proposed ~over:(List.map descriptor over))
  in
  List.iter
    (fun entry -> scenario.doc <- Change.apply entry.changes scenario.doc)
    accepted;
  scenario.accepted <- scenario.accepted @ accepted

(* This peer model only implements the text convergence part of receiving.
   A peer replays foreign edits and acknowledges its own local prefix. *)
let receive scenario id (peer : peer) =
  let over = List.drop peer.version scenario.accepted in
  let pending, incoming =
    List.fold_left
      (fun (pending, incoming) (entry : wire_update) ->
        match pending with
        | own :: rest when String.equal entry.client_id id ->
            ( rest,
              Option.map
                (fun changes -> Change.map ~before:true changes own)
                incoming )
        | _ ->
            let changes =
              match incoming with
              | None -> entry.changes
              | Some before -> Change.compose before entry.changes
            in
            (pending, Some changes))
      (peer.pending, None) over
  in
  peer.version <- peer.version + List.length over;
  match incoming with
  | None -> peer.pending <- pending
  | Some incoming ->
      let incoming, mapped =
        List.fold_left_map
          (fun remote local ->
            ( Change.map ~before:true remote local,
              Change.map ~before:false local remote ))
          incoming pending
      in
      peer.pending <- mapped;
      peer.doc <- Change.apply incoming peer.doc

type event =
  | Send
  | Receive
  | Append of string
  | Edit of (int * int * string) list

let edit (peer : peer) specs =
  let changes = Change.of_specs (String.length peer.doc) specs in
  if not (Change.empty changes) then (
    peer.doc <- Change.apply changes peer.doc;
    peer.pending <- peer.pending @ [ changes ])

let step scenario (id, event) =
  let peer = peer scenario id in
  match event with
  | Send -> send scenario id peer
  | Receive -> receive scenario id peer
  | Append text ->
      let pos = String.length peer.doc in
      edit peer [ (pos, pos, text) ]
  | Edit specs -> edit peer specs

let check_doc label expected actual =
  if actual <> expected then
    failwith (Printf.sprintf "%s: expected %S, got %S" label expected actual)

let flush scenario expected =
  List.iter (fun (id, peer) -> send scenario id peer) scenario.peers;
  let expected = Option.value ~default:scenario.doc expected in
  check_doc "authority" expected scenario.doc;
  List.iter
    (fun (id, peer) ->
      receive scenario id peer;
      check_doc ("peer " ^ id) expected peer.doc;
      if peer.pending <> [] then failwith ("unconfirmed updates for peer " ^ id))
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
  ]

let describe_event (id, event) =
  let detail =
    match event with
    | Send -> "send"
    | Receive -> "receive"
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
            let length = String.length (peer scenario id).doc in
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
        (Printf.sprintf "seed %d, start %S\n%s\n%s" seed scenario.start
           (String.concat "\n" (List.rev_map describe_event !events))
           (Printexc.to_string failure))
  done

let authority_effects () =
  let doc = "abcdef" in
  let foreign = update "b" (Change.of_specs 6 [ (2, 3, "") ]) in
  let first =
    update "a"
      ~effects:[ ("inserted", 1); ("deleted", 3); ("moved", 5) ]
      (Change.of_specs 6 [ (1, 1, "X") ])
  in
  let identity = Change.of_specs 7 [] in
  let proposed =
    [
      first;
      update "a" identity;
      update "a" ~effects:[] identity;
      update "a" ~effects:[ ("deleted", 3) ] identity;
    ]
  in
  let mapped =
    unwrap (Rebase.rebase_updates proposed ~over:[ descriptor foreign ])
  in
  let mapped_effects = List.map (fun entry -> entry.effects) mapped in
  if
    mapped_effects
    <> [ Some [ ("inserted", 1); ("moved", 4) ]; None; Some []; Some [] ]
  then
    failwith
      "expected effect order, rebased positions, deletion, and optional effects";
  let final =
    List.fold_left
      (fun text entry -> Change.apply entry.changes text)
      (Change.apply foreign.changes doc)
      mapped
  in
  check_doc "authority" "aXbdef" final

let run_case name f =
  try
    f ();
    Printf.printf "ok - %s\n%!" name
  with failure -> failwith (name ^ ": " ^ Printexc.to_string failure)

let run () =
  List.iter
    (fun (name, initial, expected, events) ->
      run_case ("rebasing collab " ^ name) (fun () ->
          let state = start initial in
          List.iter (step state) events;
          flush state (Some expected)))
    scripted;
  run_case "rebasing collab works for random input" randomized;
  run_case "authority rebasing maps optional effects in the updated coordinates"
    authority_effects
