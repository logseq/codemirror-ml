(* Adapted from @codemirror/collab 6.1.1, src/collab.ts, at
   b793fbc1992bdcad24e7c366b12b4c1e8d245327.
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

module State = Codemirror_ml_state
module Change_desc = State.Change_desc
module Change_set = State.Change_set
module State_effect = State.State_effect
module Transaction = State.Transaction
module Editor_state = State.Editor_state

type wire_update = (Change_set.t, State_effect.t) update
type authority_update = Change_desc.t accepted_update

module State_authority = Make (struct
  type change_set = Change_set.t
  type change_desc = Change_desc.t
  type state_effect = State_effect.t
  type error = string

  let describe = Change_set.desc

  let compose_desc first second =
    try Ok (Change_desc.compose first second)
    with Invalid_argument message -> Error message

  let map_desc ~before desc ~over =
    try Ok (Change_desc.map desc ~before over)
    with Invalid_argument message -> Error message

  let map_changes changes ~over =
    try Ok (Change_set.map changes over)
    with Invalid_argument message -> Error message

  let map_effect value ~over = State_effect.map value over
end)

let rebase_updates = State_authority.rebase_updates

type local_update = { origin : Transaction.t; update : wire_update }
type pending = { front : local_update list; back : local_update list }
type client_state = { version : int; pending : pending }

let of_ordered front = { front; back = [] }

(* Origins keep earlier editor states alive. A persistent rear list lets those
   snapshots share the queue without retaining a full ordered copy per edit. *)
let enqueue pending update = { pending with back = update :: pending.back }

let in_order pending =
  match pending.back with
  | [] -> pending.front
  | back -> pending.front @ List.rev back

let normalize_front pending =
  match (pending.front, pending.back) with
  | [], (_ :: _ as back) -> of_ordered (List.rev back)
  | _ -> pending

type client_config = {
  start_version : int;
  client_id : string;
  shared_effects : Transaction.t -> State_effect.t list;
}

let start_version_key = State.Config.field ~equal:Int.equal "startVersion"
let client_id_key = State.Config.field ~equal:String.equal "clientID"
let shared_effects_key = State.Config.field ~equal:( == ) "sharedEffects"
let no_shared_effects _ = []

let config_facet =
  State.Facet.define
    ~combine:(fun providers ->
      let configs = List.map fst providers in
      let generated_id = match providers with [] -> "" | (_, id) :: _ -> id in
      match State.Config.combine_config configs with
      | Error (Conflict key) ->
          invalid_arg ("Config merge conflict for field " ^ key)
      | Ok config ->
          {
            start_version =
              Option.value ~default:0
                (State.Config.get config start_version_key);
            client_id =
              Option.value ~default:generated_id
                (State.Config.get config client_id_key);
            shared_effects =
              Option.value ~default:no_shared_effects
                (State.Config.get config shared_effects_key);
          })
    ()

let receive_annotation = State.Annotation.define ()

let collab_field =
  State.State_field.define
    ~create:(fun state ->
      let config = Editor_state.facet state config_facet in
      { version = config.start_version; pending = of_ordered [] })
    ~update:(fun client tr ->
      match Transaction.annotation tr receive_annotation with
      | Some received -> received
      | None ->
          let config =
            Editor_state.facet (Transaction.start_state tr) config_facet
          in
          let effects = config.shared_effects tr in
          if effects = [] && not (Transaction.doc_changed tr) then client
          else
            let update =
              {
                changes = Transaction.changes tr;
                client_id = config.client_id;
                effects = Some effects;
              }
            in
            {
              client with
              pending = enqueue client.pending { origin = tr; update };
            })
    ()

let generate_id () =
  let digits = "0123456789abcdefghijklmnopqrstuvwxyz" in
  let rec encode value suffix =
    let suffix = String.make 1 digits.[value mod 36] ^ suffix in
    if value < 36 then suffix else encode (value / 36) suffix
  in
  encode (Random.State.int (Random.State.make_self_init ()) 1_000_000_000) ""

let collab ?start_version ?client_id ?shared_effects () =
  let set config key = function
    | None -> config
    | Some value -> State.Config.set config key value
  in
  let config = set State.Config.empty start_version_key start_version in
  let config = set config client_id_key client_id in
  let config = set config shared_effects_key shared_effects in
  let generated_id =
    match client_id with None -> generate_id () | Some _ -> ""
  in
  State.Extension.group
    [
      State.State_field.extension collab_field;
      State.Facet.of_ config_facet (config, generated_id);
    ]

let get_client_id state = (Editor_state.facet state config_facet).client_id
let get_synced_version state = (Editor_state.field state collab_field).version

let sendable_updates state =
  in_order (Editor_state.field state collab_field).pending

let map_effects effects changes =
  match effects with
  | [] -> []
  | _ -> State_effect.map_effects effects (Change_set.desc changes)

let receive_updates state updates =
  let client = Editor_state.field state collab_field in
  let rec collect version pending changes effects = function
    | [] -> (version, pending, changes, effects)
    | (remote : wire_update) :: rest -> (
        let pending = normalize_front pending in
        match pending.front with
        | own :: tail when String.equal own.update.client_id remote.client_id ->
            let changes =
              Option.map
                (fun changes ->
                  Change_set.map changes ~before:true
                    (Change_set.desc own.update.changes))
                changes
            in
            collect (version + 1)
              { pending with front = tail }
              changes
              (map_effects effects remote.changes)
              rest
        | _ ->
            let effects = map_effects effects remote.changes in
            let changes =
              match changes with
              | None -> remote.changes
              | Some prior -> Change_set.compose prior remote.changes
            in
            let effects =
              match remote.effects with
              | Some (_ :: _ as added) -> effects @ added
              | _ -> effects
            in
            collect (version + 1) pending (Some changes) effects rest)
  in
  let version, remaining, changes, effects =
    collect client.version client.pending None [] updates
  in
  let sync pending =
    State.Annotation.of_ receive_annotation { version; pending }
  in
  let spec =
    match changes with
    | None -> Transaction.spec ~annotations:[ sync remaining ] ()
    | Some changes ->
        let pending, changes =
          match in_order remaining with
          | [] -> (of_ordered [], changes)
          | pending ->
              let client_id = get_client_id state in
              let changes, mapped =
                List.fold_left_map
                  (fun remote local ->
                    let local_desc = Change_set.desc local.update.changes in
                    let local_changes =
                      Change_set.map local.update.changes
                        (Change_set.desc remote)
                    in
                    let remote =
                      Change_set.map remote ~before:true local_desc
                    in
                    let effects =
                      match local.update.effects with
                      | Some (_ :: _ as effects) ->
                          Some (map_effects effects remote)
                      | empty -> empty
                    in
                    ( remote,
                      {
                        local with
                        update = { changes = local_changes; effects; client_id };
                      } ))
                  changes pending
              in
              (of_ordered mapped, changes)
        in
        let effects =
          match pending.front with
          | first :: rest when effects <> [] ->
              let composed =
                List.fold_left
                  (fun changes local ->
                    Change_set.compose changes local.update.changes)
                  first.update.changes rest
              in
              map_effects effects composed
          | _ -> effects
        in
        Transaction.spec ~changes:(Change_set.Set changes) ~effects
          ~annotations:
            [
              State.Annotation.of_ Transaction.add_to_history false;
              State.Annotation.of_ Transaction.remote true;
              sync pending;
            ]
          ~filter:false ()
  in
  Editor_state.update state [ spec ]
