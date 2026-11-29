(* Based on @codemirror/commands src/history.ts at
   2d2511920a7201ba65e3a9d86e5bd941aef8dc25.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others (MIT). *)

open Codemirror_ml_state

let isolate_history : History.isolation Annotation.key = Annotation.define ()

let inverted_effects :
    ( Transaction.t -> State_effect.t list,
      (Transaction.t -> State_effect.t list) list )
    Facet.t =
  Facet.define_list ()

module Core = History.Make (struct
  type document = Text.t
  type changes = Change_set.t
  type mapping = Change_desc.t
  type selection = Editor_selection.t
  type state_effect = State_effect.t
  type transaction = Transaction.t

  let changes = Transaction.changes
  let before_document tr = Editor_state.doc (Transaction.start_state tr)
  let before_selection tr = Editor_state.selection (Transaction.start_state tr)
  let sets_selection tr = Option.is_some (Transaction.selection tr)

  let time_ms tr =
    Option.value (Transaction.annotation tr Transaction.time) ~default:0.

  let user_event tr = Transaction.annotation tr Transaction.user_event

  let add_to_history tr =
    Transaction.annotation tr Transaction.add_to_history <> Some false

  let isolation tr = Transaction.annotation tr isolate_history
  let changes_empty = Change_set.is_empty
  let describe = Change_set.desc

  let iter_changed_ranges visit changes =
    Change_set.iter_changed_ranges changes
      (fun from_before to_before from_after to_after ->
        visit { History.from_before; to_before; from_after; to_after })

  let invert_changes = Change_set.invert
  let invert_mapping = Change_desc.inverted
  let compose_changes = Change_set.compose
  let compose_mappings = Change_desc.compose
  let map_changes changes mapping = Change_set.map changes mapping
  let map_before mapping over = Change_desc.map mapping ~before:true over
  let selection_equal a b = Editor_selection.equal a b ()

  let selection_shape selection =
    List.map Selection_range.is_empty (Editor_selection.ranges selection)

  let map_selection association selection mapping =
    let assoc =
      match association with
      | History.Associate_before -> -1
      | History.Associate_after -> 1
    in
    Editor_selection.map selection ~assoc mapping

  let invert_effects tr =
    let inverters =
      Editor_state.facet (Transaction.start_state tr) inverted_effects
    in
    List.concat_map (fun invert -> invert tr) inverters

  let map_effect = State_effect.map
end)

type config = Core.config

let configure = Core.configure
let history_config = Facet.define ~combine:Core.combine_config ()
let from_history : Core.replay Annotation.key = Annotation.define ()

let history_field =
  State_field.define
    ~create:(fun _ -> Core.empty)
    ~update:(fun history tr ->
      let config = Editor_state.facet (Transaction.state tr) history_config in
      match Transaction.annotation tr from_history with
      | Some replay -> Core.record_replay config replay tr
      | None -> Core.record config history tr)
    ()

let history ?(config = Core.default_config) () =
  Extension.group
    [ State_field.extension history_field; Facet.of_ history_config config ]

let command direction state =
  let request =
    Core.plan direction History.Changes_only
      ~read_only:(Editor_state.read_only state)
      ~selection:(Editor_state.selection state)
      (Editor_state.field_opt state history_field)
  in
  Option.map
    (fun (request : Core.request) ->
      let changes, selection, effects =
        match request.action with
        | Core.Selection selection -> (None, selection, [])
        | Core.Edit { changes; selection; effects } ->
            (Some (Change_set.Set changes), selection, effects)
      in
      let spec =
        Transaction.spec ?changes ~selection ~effects
          ~annotations:[ Annotation.of_ from_history request.replay ]
          ~user_event:request.user_event ~filter:request.filter
          ~scroll_into_view:request.scroll_into_view ()
      in
      Editor_state.update state [ spec ])
    request

let undo = command History.Undo
let redo = command History.Redo
