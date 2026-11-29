(* Adapted from @codemirror/collab 6.1.1, src/collab.ts, at
   bf7e21fc94eca5fdea5212cadc8be725bd72d3df.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others, MIT License. *)

type ('changes, 'state_effect) update = {
  changes : 'changes;
  effects : 'state_effect list option;
  client_id : string;
}

type 'desc accepted_update = { desc : 'desc; client_id : string }

module type Operations = sig
  type change_set
  type change_desc
  type state_effect
  type error

  val describe : change_set -> change_desc
  val compose_desc : change_desc -> change_desc -> (change_desc, error) result

  val map_desc :
    before:bool ->
    change_desc ->
    over:change_desc ->
    (change_desc, error) result

  val map_changes : change_set -> over:change_desc -> (change_set, error) result
  val map_effect : state_effect -> over:change_desc -> state_effect option
end

module Make (Ops : Operations) = struct
  let ( let* ) = Result.bind

  let rec collect submitted intervening = function
    | [] -> Ok (submitted, intervening)
    | accepted :: rest -> (
        match submitted with
        | (update : (_, _) update) :: remaining
          when String.equal update.client_id accepted.client_id -> (
            match intervening with
            | None -> collect remaining None rest
            | Some desc -> (
                match
                  Ops.map_desc ~before:true desc
                    ~over:(Ops.describe update.changes)
                with
                | Ok mapped -> collect remaining (Some mapped) rest
                | Error _ as error -> error))
        | _ -> (
            match intervening with
            | None -> collect submitted (Some accepted.desc) rest
            | Some desc -> (
                match Ops.compose_desc desc accepted.desc with
                | Ok composed -> collect submitted (Some composed) rest
                | Error _ as error -> error)))

  let rec remap acc intervening = function
    | [] -> Ok (List.rev acc)
    | update :: rest -> (
        let mapped =
          let* changes = Ops.map_changes update.changes ~over:intervening in
          let* intervening =
            Ops.map_desc ~before:true intervening
              ~over:(Ops.describe update.changes)
          in
          let effects =
            Option.map
              (List.filter_map (fun value ->
                   Ops.map_effect value ~over:intervening))
              update.effects
          in
          Ok ({ update with changes; effects }, intervening)
        in
        match mapped with
        | Ok (update, intervening) -> remap (update :: acc) intervening rest
        | Error _ as error -> error)

  let rebase_updates submitted ~over =
    match (submitted, over) with
    | [], _ | _, [] -> Ok submitted
    | _ -> (
        let* remaining, intervening = collect submitted None over in
        match intervening with
        | None -> Ok remaining
        | Some desc -> remap [] desc remaining)
end
