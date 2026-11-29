(* Based on @codemirror/commands src/history.ts at
   2d2511920a7201ba65e3a9d86e5bd941aef8dc25.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others (MIT). *)

type isolation = Before | After | Full
type direction = Undo | Redo
type mode = Changes_only | Selection_first
type association = Associate_before | Associate_after

type changed_range = {
  from_before : int;
  to_before : int;
  from_after : int;
  to_after : int;
}

module type Algebra = sig
  type document
  type changes
  type mapping
  type selection
  type state_effect
  type transaction

  val changes : transaction -> changes
  val before_document : transaction -> document
  val before_selection : transaction -> selection
  val sets_selection : transaction -> bool
  val time_ms : transaction -> float
  val user_event : transaction -> string option
  val add_to_history : transaction -> bool
  val isolation : transaction -> isolation option
  val changes_empty : changes -> bool
  val describe : changes -> mapping
  val iter_changed_ranges : (changed_range -> unit) -> changes -> unit
  val invert_changes : changes -> document -> changes
  val invert_mapping : mapping -> mapping
  val compose_changes : changes -> changes -> changes
  val compose_mappings : mapping -> mapping -> mapping
  val map_changes : changes -> mapping -> changes
  val map_before : mapping -> mapping -> mapping
  val selection_equal : selection -> selection -> bool
  val selection_shape : selection -> bool list
  val map_selection : association -> selection -> mapping -> selection
  val invert_effects : transaction -> state_effect list
  val map_effect : state_effect -> mapping -> state_effect option
end

module Make (A : Algebra) = struct
  type config = {
    min_depth : int option;
    new_group_delay_ms : float option;
    join_to_event : (A.transaction -> bool -> bool) option;
  }

  let configure ?min_depth ?new_group_delay_ms ?join_to_event () =
    { min_depth; new_group_delay_ms; join_to_event }

  let default_config = configure ()

  let combine_option f a b =
    match (a, b) with
    | Some a, Some b -> Some (f a b)
    | (Some _ as value), None | None, value -> value

  let combine_config =
    List.fold_left
      (fun a b ->
        {
          min_depth = combine_option max a.min_depth b.min_depth;
          new_group_delay_ms =
            combine_option min a.new_group_delay_ms b.new_group_delay_ms;
          join_to_event =
            combine_option
              (fun f g tr adjacent -> f tr adjacent || g tr adjacent)
              a.join_to_event b.join_to_event;
        })
      default_config

  let min_depth config = Option.value config.min_depth ~default:100
  let group_delay config = Option.value config.new_group_delay_ms ~default:500.

  type saved_edit = {
    inverse_changes : A.changes;
    deferred_mapping : A.mapping option;
    start_selection : A.selection;
  }

  type event = {
    inverse : saved_edit;
    inverse_effects : A.state_effect list;
    selections : A.selection list;
  }

  (* Each list is newest first. The sentinel occupies a branch slot even when
     its last selection has been undone. *)
  type branch = {
    events : event list;
    size : int;
    sentinel : A.selection list option;
  }

  type t = {
    done_ : branch;
    undone : branch;
    prev_time : float;
    prev_user_event : string option;
  }

  let empty_branch = { events = []; size = 0; sentinel = None }

  let fresh done_ undone =
    { done_; undone; prev_time = 0.; prev_user_event = None }

  let empty = fresh empty_branch empty_branch
  let branch t = function Undo -> t.done_ | Redo -> t.undone

  let depth direction = function
    | None -> 0
    | Some t ->
        let b = branch t direction in
        b.size - if Option.is_some b.sentinel then 1 else 0

  let top_selections b =
    match b.events with
    | event :: _ -> event.selections
    | [] -> Option.value b.sentinel ~default:[]

  let has_selection direction = function
    | None -> false
    | Some t -> top_selections (branch t direction) <> []

  let with_top_selections b selections =
    match b.events with
    | event :: rest -> { b with events = { event with selections } :: rest }
    | [] -> { b with size = 1; sentinel = Some selections }

  let take limit list =
    let rec loop remaining taken = function
      | item :: rest when remaining > 0 ->
          loop (remaining - 1) (item :: taken) rest
      | _ -> List.rev taken
    in
    loop limit [] list

  let add_selection b selection =
    let previous = top_selections b in
    match previous with
    | latest :: _ when A.selection_equal latest selection -> b
    | _ ->
        let previous =
          if List.length previous > 200 then take 200 previous else previous
        in
        with_top_selections b (selection :: previous)

  let without_top b =
    match b.events with
    | [] -> b
    | _ :: events -> { b with events; size = b.size - 1 }

  let push b config event =
    let size = b.size + 1 and depth = min_depth config in
    if size - 20 > depth then
      (* The upstream slice retains minDepth + 1 previous slots when it
         crosses its 20-event pruning threshold. *)
      let keep = max 0 (depth + 1) in
      { events = event :: take keep b.events; size = keep + 1; sentinel = None }
    else { b with events = event :: b.events; size }

  let map_effects effects mapping =
    List.filter_map (fun item -> A.map_effect item mapping) effects

  let rec map_branch b mapping newer_selections =
    (* Selections inherited from a dropped event have already been mapped. *)
    let rebase selections =
      newer_selections
      @ List.map
          (fun s -> A.map_selection Associate_before s mapping)
          selections
    in
    match b.events with
    | [] ->
        let selections = rebase (top_selections b) in
        if selections = [] then empty_branch
        else { empty_branch with size = 1; sentinel = Some selections }
    | { inverse; inverse_effects; selections } :: rest ->
        let mapped_changes = A.map_changes inverse.inverse_changes mapping in
        (* Carry the concurrent edit to the document after this inverse, where
           the starting selection and the rest of the branch live. *)
        let before =
          A.map_before mapping (A.describe inverse.inverse_changes)
        in
        let deferred =
          match inverse.deferred_mapping with
          | Some previous -> A.compose_mappings previous before
          | None -> before
        in
        let inverse_effects = map_effects inverse_effects mapping
        and selections = rebase selections in
        if A.changes_empty mapped_changes && inverse_effects = [] then
          map_branch (without_top b) deferred selections
        else
          let inverse =
            {
              inverse_changes = mapped_changes;
              deferred_mapping = Some deferred;
              start_selection =
                A.map_selection Associate_before inverse.start_selection before;
            }
          in
          { b with events = { inverse; inverse_effects; selections } :: rest }

  let is_adjacent earlier later =
    (* The earlier inverse's input and the later inverse's output are the
       same document. Compare spans there, including touching endpoints. *)
    let earlier_ranges = ref [] in
    A.iter_changed_ranges
      (fun range -> earlier_ranges := range :: !earlier_ranges)
      earlier;
    let touches = ref false in
    A.iter_changed_ranges
      (fun range ->
        if not !touches then
          touches :=
            List.exists
              (fun earlier ->
                range.to_after >= earlier.from_before
                && range.from_after <= earlier.to_before)
              !earlier_ranges)
      later;
    !touches

  let tagged prefix event =
    String.equal prefix event || String.starts_with ~prefix:(prefix ^ ".") event

  let event_of_transaction tr start_selection =
    let changes = A.changes tr and effects = A.invert_effects tr in
    if A.changes_empty changes && effects = [] then None
    else
      let inverse =
        {
          inverse_changes = A.invert_changes changes (A.before_document tr);
          deferred_mapping = None;
          start_selection;
        }
      in
      Some { inverse; inverse_effects = effects; selections = [] }

  let isolate t = if t.prev_time = 0. then t else fresh t.done_ t.undone

  let add_changes config t tr time user_event event =
    let joinable =
      match user_event with
      | None | Some "" -> true
      | Some name -> tagged "input.type" name || tagged "delete" name
    in
    let done_ =
      match t.done_.events with
      | prev :: _
        when joinable
             && (not (A.changes_empty prev.inverse.inverse_changes))
             && (prev.selections = []
                 && time -. t.prev_time < group_delay config
                 && Option.value config.join_to_event
                      ~default:(fun _ adjacent -> adjacent)
                      tr
                      (is_adjacent prev.inverse.inverse_changes
                         event.inverse.inverse_changes)
                || user_event = Some "input.type.compose") ->
          let older_changes = prev.inverse.inverse_changes in
          let inverse =
            {
              prev.inverse with
              inverse_changes =
                A.compose_changes event.inverse.inverse_changes older_changes;
            }
          in
          let inverse_effects =
            map_effects event.inverse_effects (A.describe older_changes)
            @ prev.inverse_effects
          in
          push (without_top t.done_) config
            { inverse; inverse_effects; selections = [] }
      | _ -> push t.done_ config event
    in
    {
      done_;
      undone = empty_branch;
      prev_time = time;
      prev_user_event = user_event;
    }

  let record config t tr =
    let isolation = A.isolation tr and changes = A.changes tr in
    let t =
      match isolation with
      | Some (Before | Full) -> isolate t
      | Some After | None -> t
    in
    if not (A.add_to_history tr) then
      if A.changes_empty changes then t
      else
        let mapping = A.describe changes in
        {
          t with
          done_ = map_branch t.done_ mapping [];
          undone = map_branch t.undone mapping [];
        }
    else
      let time = A.time_ms tr and user_event = A.user_event tr in
      let selection = A.before_selection tr in
      let t =
        match event_of_transaction tr selection with
        | Some event -> add_changes config t tr time user_event event
        | None when A.sets_selection tr -> (
            match (top_selections t.done_, user_event) with
            | previous :: _, Some name
              when time -. t.prev_time < group_delay config
                   && user_event = t.prev_user_event
                   && tagged "select" name
                   && A.selection_shape previous = A.selection_shape selection
              ->
                t
            | _ ->
                {
                  t with
                  done_ = add_selection t.done_ selection;
                  prev_time = time;
                  prev_user_event = user_event;
                })
        | None -> t
      in
      match isolation with
      | Some (After | Full) -> isolate t
      | Some Before | None -> t

  type edit = {
    changes : A.changes;
    selection : A.selection;
    effects : A.state_effect list;
  }

  type action = Selection of A.selection | Edit of edit

  type replay = {
    side : direction;
    other : branch;
    rest : branch;
    inverse_selection : A.selection;
  }

  type request = {
    action : action;
    user_event : string;
    filter : bool;
    scroll_into_view : bool;
    replay : replay;
  }

  let plan side mode ~read_only ~selection history =
    match history with
    | None -> None
    | Some _ when mode = Changes_only && read_only -> None
    | Some t -> (
        let b = branch t side in
        let other = match side with Undo -> t.undone | Redo -> t.done_ in
        let selections = top_selections b in
        let create action rest =
          let inverse_selection =
            match List.rev selections with
            | earliest :: _ -> earliest
            | [] -> (
                match b.events with
                | event :: _ ->
                    let forward =
                      A.invert_mapping
                        (A.describe event.inverse.inverse_changes)
                    in
                    A.map_selection Associate_after
                      event.inverse.start_selection forward
                | [] -> selection)
          in
          let name = match side with Undo -> "undo" | Redo -> "redo" in
          let user_event, filter =
            match action with
            | Selection _ -> ("select." ^ name, true)
            | Edit _ -> (name, false)
          in
          Some
            {
              action;
              user_event;
              filter;
              scroll_into_view = true;
              replay = { side; other; rest; inverse_selection };
            }
        in
        match (mode, selections, b.events) with
        | Selection_first, newest :: previous, _ ->
            create (Selection newest) (with_top_selections b previous)
        | (Changes_only | Selection_first), _, event :: _ ->
            let rest = without_top b in
            let rest =
              match event.inverse.deferred_mapping with
              | Some mapping -> map_branch rest mapping []
              | None -> rest
            in
            let edit =
              {
                changes = event.inverse.inverse_changes;
                selection = event.inverse.start_selection;
                effects = event.inverse_effects;
              }
            in
            create (Edit edit) rest
        | (Changes_only | Selection_first), _, [] -> None)

  let record_replay config replay tr =
    let other =
      match event_of_transaction tr replay.inverse_selection with
      | Some event -> push replay.other config event
      | None -> add_selection replay.other (A.before_selection tr)
    in
    match replay.side with
    | Undo -> fresh replay.rest other
    | Redo -> fresh other replay.rest

  type saved_event = {
    edit : saved_edit option;
    selections_after : A.selection list;
  }

  type snapshot = {
    done_events : saved_event list;
    undone_events : saved_event list;
  }

  type restore_error = Misplaced_selection_sentinel of direction

  let save_branch b =
    let edits =
      List.rev_map
        (fun event ->
          {
            edit = Some event.inverse;
            selections_after = List.rev event.selections;
          })
        b.events
    in
    match b.sentinel with
    | None -> edits
    | Some selections ->
        { edit = None; selections_after = List.rev selections } :: edits

  let snapshot t =
    { done_events = save_branch t.done_; undone_events = save_branch t.undone }

  let restore_branch direction events =
    let rec loop b = function
      | [] -> Ok b
      | { edit = None; selections_after } :: rest when b.size = 0 ->
          loop
            { b with size = 1; sentinel = Some (List.rev selections_after) }
            rest
      | { edit = None; _ } :: _ ->
          Error (Misplaced_selection_sentinel direction)
      | { edit = Some inverse; selections_after } :: rest ->
          let event =
            {
              inverse;
              inverse_effects = [];
              selections = List.rev selections_after;
            }
          in
          loop { b with events = event :: b.events; size = b.size + 1 } rest
    in
    loop empty_branch events

  let restore snapshot =
    Result.bind (restore_branch Undo snapshot.done_events) (fun done_ ->
        Result.map (fresh done_) (restore_branch Redo snapshot.undone_events))
end

module State = Codemirror_ml_state
open State

let isolate_history : isolation Annotation.key = Annotation.define ()

let inverted_effects :
    (Transaction.t -> State_effect.t list,
     (Transaction.t -> State_effect.t list) list) Facet.t =
  Facet.define_list ()

module Production = Make (struct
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
  let time_ms tr = Option.value (Transaction.annotation tr Transaction.time) ~default:0.
  let user_event tr = Transaction.annotation tr Transaction.user_event
  let add_to_history tr = Transaction.annotation tr Transaction.add_to_history <> Some false
  let isolation tr = Transaction.annotation tr isolate_history
  let changes_empty = Change_set.is_empty
  let describe = Change_set.desc
  let iter_changed_ranges f changes =
    Change_set.iter_changed_ranges changes (fun from_before to_before from_after to_after ->
        f { from_before; to_before; from_after; to_after })
  let invert_changes = Change_set.invert
  let invert_mapping = Change_desc.inverted
  let compose_changes = Change_set.compose
  let compose_mappings = Change_desc.compose
  let map_changes changes mapping = Change_set.map changes mapping
  let map_before mapping changes = Change_desc.map mapping ~before:true changes
  let selection_equal a b = Editor_selection.equal a b ()
  let selection_shape selection =
    List.map Selection_range.is_empty (Editor_selection.ranges selection)
  let map_selection association selection mapping =
    let assoc = match association with Associate_before -> -1 | Associate_after -> 1 in
    Editor_selection.map selection ~assoc mapping
  let invert_effects tr =
    Editor_state.facet (Transaction.start_state tr) inverted_effects
    |> List.concat_map (fun invert -> invert tr)
  let map_effect = State_effect.map
end)

type t = Production.t
type config = Production.config

let configure = Production.configure
let combine_config = Production.combine_config
let default_config = Production.default_config
let history_config = Facet.define ~combine:combine_config ()
let from_history : Production.replay Annotation.key = Annotation.define ()

let event_to_json (event : Production.saved_event) =
  let fields =
    match event.edit with
    | None -> []
    | Some edit ->
        [ "changes", Change_set.to_json edit.inverse_changes ]
        @ (match edit.deferred_mapping with
           | None -> []
           | Some mapping -> [ "mapped", Change_desc.to_json mapping ])
        @ [ "startSelection", Editor_selection.to_json edit.start_selection ]
  in
  Json.Object (fields @ [ "selectionsAfter",
    Json.Array (List.map Editor_selection.to_json event.selections_after) ])

let to_json value =
  let snapshot = Production.snapshot value in
  Json.Object [
    "done", Json.Array (List.map event_to_json snapshot.done_events);
    "undone", Json.Array (List.map event_to_json snapshot.undone_events);
  ]

let invalid_json () = invalid_arg "Invalid JSON representation of history"

let event_of_json = function
  | Json.Object fields ->
      let edit =
        match List.assoc_opt "changes" fields with
        | None | Some Json.Null -> None
        | Some changes ->
            let start_selection =
              match List.assoc_opt "startSelection" fields with
              | Some selection -> Editor_selection.of_json selection
              | None -> invalid_json ()
            in
            let deferred_mapping =
              match List.assoc_opt "mapped" fields with
              | None | Some Json.Null -> None
              | Some mapping -> Some (Change_desc.of_json mapping)
            in
            Some { Production.inverse_changes = Change_set.of_json changes;
                   deferred_mapping; start_selection }
      in
      let selections_after =
        match List.assoc_opt "selectionsAfter" fields with
        | Some (Json.Array selections) -> List.map Editor_selection.of_json selections
        | _ -> invalid_json ()
      in
      { Production.edit; selections_after }
  | _ -> invalid_json ()

let of_json = function
  | Json.Object fields ->
      let branch name =
        match List.assoc_opt name fields with
        | Some (Json.Array events) -> List.map event_of_json events
        | _ -> invalid_json ()
      in
      (match Production.restore { done_events = branch "done"; undone_events = branch "undone" } with
       | Ok value -> value
       | Error _ -> invalid_json ())
  | _ -> invalid_json ()

let history_field =
  State_field.define ~create:(fun _ -> Production.empty)
    ~update:(fun value tr ->
      let config = Editor_state.facet (Transaction.state tr) history_config in
      match Transaction.annotation tr from_history with
      | Some replay -> Production.record_replay config replay tr
      | None -> Production.record config value tr)
    ~to_json:(fun value _ -> to_json value)
    ~from_json:(fun json _ -> of_json json) ()

let command direction mode ~state ~dispatch =
  match Production.plan direction mode ~read_only:(Editor_state.read_only state)
          ~selection:(Editor_state.selection state) (Editor_state.field_opt state history_field) with
  | None -> false
  | Some request ->
      let changes, selection, effects =
        match request.action with
        | Production.Selection selection -> None, selection, []
        | Production.Edit edit -> Some (Change_set.Set edit.changes), edit.selection, edit.effects
      in
      let tr = Editor_state.update state [Transaction.spec ?changes ~selection ~effects
          ~annotations:[Annotation.of_ from_history request.replay]
          ~filter:request.filter ~scroll_into_view:request.scroll_into_view
          ~user_event:request.user_event ()] in
      dispatch tr;
      true

let undo = command Undo Changes_only
let redo = command Redo Changes_only

let history ?(config = default_config) () =
  let module View = Codemirror_ml_view in
  let open View.Editor_view in
  let history_input view event =
    let run command =
      View.View_event.prevent_default event;
      command ~state:(state view) ~dispatch:(fun tr ->
          ignore (dispatch view tr))
    in
    match View.View_event.get history_input event with
    | Some `Undo -> run undo
    | Some `Redo -> run redo
    | None -> false
  in
  Extension.group
    [
      State_field.extension history_field;
      Facet.of_ history_config config;
      event_handlers [ ("beforeinput", history_input) ];
    ]

let undo_selection = command Undo Selection_first
let redo_selection = command Redo Selection_first
let undo_depth state = Production.depth Undo (Editor_state.field_opt state history_field)
let redo_depth state = Production.depth Redo (Editor_state.field_opt state history_field)
let can_undo_selection state = Production.has_selection Undo (Editor_state.field_opt state history_field)
let can_redo_selection state = Production.has_selection Redo (Editor_state.field_opt state history_field)
let history_keymap = Command_descriptor.history_keymap
