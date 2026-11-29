(* Adapted from @codemirror/merge 6.13.0, src/mergeview.ts, at
   d206cc871bf9f8bdaaa46e1030265da8bce468b5.
   Copyright (C) 2018-2022 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   Released under the MIT license. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Editor = View.Editor_view
module Editor_state = State.Editor_state
module Transaction = State.Transaction

type orientation = A_b | B_a
type revert_direction = A_to_b | B_to_a
type revert_button = { chunk : int; top : float }

type layout = {
  orientation : orientation;
  revert : revert_direction option;
  buttons : revert_button list;
}

type editor_config = {
  doc : State.Change_set.insert option;
  selection : State.Editor_selection.t option;
  extensions : State.Extension.t;
}

type t = {
  a : Editor.t;
  b : Editor.t;
  scroll_offset_top : Merge.side -> float;
  request_frame : ((unit -> unit) -> unit -> unit) option;
  on_layout : layout -> unit;
  chunks : Chunk.t list ref;
  mutable layout : layout;
  mutable diff_config : Diff.config option;
  mutable cancel_frame : (unit -> unit) option;
  mutable must_measure : bool;
  mutable top_a : float;
  mutable top_b : float;
  mutable measuring : bool;
  mutable dispatching : bool;
  mutable destroyed : bool;
}

let a t = t.a
let b t = t.b
let chunks t = !(t.chunks)
let layout t = t.layout
let split_config = State.Compartment.create ()
let collapse_config = State.Compartment.create ()

let side_config side sibling ~highlight_changes ~mark_gutter =
  State.Facet.of_ Merge.config
    {
      side;
      sibling = Some sibling;
      highlight_changes;
      mark_gutter;
      override_chunk = None;
    }

let collapse_extension = function
  | None -> State.Extension.empty
  | Some config -> Deco.collapse_unchanged config

let publish_layout t layout =
  if t.layout <> layout then (
    t.layout <- layout;
    t.on_layout layout)

let revert_buttons t =
  let viewport_a = Editor.viewport t.a and viewport_b = Editor.viewport t.b in
  let rec collect index buttons = function
    | [] -> List.rev buttons
    | (chunk : Chunk.t) :: rest ->
        if chunk.from_a > viewport_a.to_ || chunk.from_b > viewport_b.to_ then
          List.rev buttons
        else if chunk.from_a < viewport_a.from || chunk.from_b < viewport_b.from
        then collect (index + 1) buttons rest
        else
          let top = (Editor.line_block_at t.a chunk.from_a).top in
          collect (index + 1) ({ chunk = index; top } :: buttons) rest
  in
  collect 0 [] (chunks t)

let measure t =
  if not (t.destroyed || t.measuring || t.dispatching) then (
    t.measuring <- true;
    (match
       t.top_a <- t.scroll_offset_top A;
       t.top_b <- t.scroll_offset_top B;
       t.must_measure <- false;
       Deco.update_spacers t.a t.b (chunks t)
     with
    | () -> t.measuring <- false
    | exception exn ->
        t.measuring <- false;
        raise exn);
    if not t.destroyed then
      let buttons =
        match t.layout.revert with None -> [] | Some _ -> revert_buttons t
      in
      publish_layout t { t.layout with buttons })

let schedule_measure t ~force =
  if not t.destroyed then (
    if force then t.must_measure <- true;
    match (t.request_frame, t.cancel_frame) with
    | Some request, None ->
        t.cancel_frame <-
          Some
            (request (fun () ->
                 t.cancel_frame <- None;
                 if
                   (not t.destroyed)
                   && (t.must_measure
                      || t.top_a <> t.scroll_offset_top A
                      || t.top_b <> t.scroll_offset_top B)
                 then measure t))
    | _ -> ())

let update_listener t update =
  if
    (not (t.destroyed || t.measuring))
    && (View.View_update.height_changed update
       || View.View_update.viewport_changed update)
    && (not
          (List.exists
             (fun transaction ->
               List.exists
                 (State.State_effect.is Deco.adjust_spacers)
                 (Transaction.effects transaction))
             (View.View_update.transactions update)))
    && Option.is_some t.request_frame
  then
    if t.dispatching then schedule_measure t ~force:true
    else if Option.is_none t.cancel_frame then measure t

let compose_batch start transactions =
  let rec compose index state changes = function
    | [] -> Ok (state, State.Change_set.desc changes)
    | transaction :: rest ->
        if Transaction.start_state transaction != state then
          Error (Editor.Transaction_start_mismatch index)
        else
          let changes =
            State.Change_set.compose changes (Transaction.changes transaction)
          in
          compose (index + 1) (Transaction.state transaction) changes rest
  in
  let length = State.Text.length (Editor_state.doc start) in
  compose 0 start (State.Change_set.empty length) transactions

let with_dispatch t f =
  if t.dispatching then Error Editor.Update_in_progress
  else (
    t.dispatching <- true;
    match f () with
    | result ->
        t.dispatching <- false;
        result
    | exception exn ->
        t.dispatching <- false;
        raise exn)

let chunk_transaction state chunks =
  Editor_state.update state
    [
      Transaction.spec
        ~effects:[ State.State_effect.of_ Merge.set_chunks chunks ]
        ();
    ]

let dispatch t transactions target =
  if t.destroyed then Editor.update target transactions
  else if not (List.exists Transaction.doc_changed transactions) then (
    let result = Editor.update target transactions in
    if Result.is_ok result then schedule_measure t ~force:false;
    result)
  else
    match compose_batch (Editor.state target) transactions with
    | Error _ as error -> error
    | Ok (last, changes) -> (
        let old_chunks = chunks t in
        let other, chunks =
          if target == t.a then
            let a = Editor_state.doc last in
            let b = Editor_state.doc (Editor.state t.b) in
            (t.b, Chunk.update_a ?config:t.diff_config old_chunks ~a ~b ~changes)
          else
            let a = Editor_state.doc (Editor.state t.a) in
            let b = Editor_state.doc last in
            (t.a, Chunk.update_b ?config:t.diff_config old_chunks ~a ~b ~changes)
        in
        let target_batch = transactions @ [ chunk_transaction last chunks ] in
        let sibling_batch = [ chunk_transaction (Editor.state other) chunks ] in
        t.chunks := chunks;
        match Editor.update target target_batch with
        | Error _ as error ->
            t.chunks := old_chunks;
            error
        | Ok () ->
            let result = Editor.update other sibling_batch in
            schedule_measure t ~force:true;
            result)

let create ?(orientation = A_b) ?revert ?(highlight_changes = true)
    ?(gutter = true) ?collapse ?(diff_config = Merge.default_diff_config)
    ?host_a ?host_b ?(scroll_offset_top = fun _ -> 0.) ?request_frame
    ?(on_layout = fun _ -> ()) ~a ~b () =
  let owner = ref None and view_a = ref None in
  let shared =
    State.Extension.group
      [
        State.Precedence.low Deco.decorate_chunks;
        Theme.base;
        Theme.external_;
        Deco.spacers;
        State.Facet.of_ Editor.update_listener (fun update ->
            Option.iter (fun t -> update_listener t update) !owner);
      ]
  in
  let make_state side sibling host name editor =
    let clock =
      Option.map (fun (host : View.View_host.t) -> host.now_ms) host
    in
    let extensions =
      State.Extension.group
        [
          editor.extensions;
          State.Facet.of_ Editor.editor_attributes
            (Editor.Static_attributes [ ("class", name) ]);
          State.Compartment.of_ split_config
            (side_config side sibling ~highlight_changes ~mark_gutter:gutter);
          shared;
        ]
    in
    Editor_state.create ?doc:editor.doc ?selection:editor.selection ~extensions
      ?clock ()
  in
  let state_a =
    make_state A
      (fun () -> Option.map (fun t -> t.b) !owner)
      host_a "cm-merge-a" a
  in
  let state_b = make_state B (fun () -> !view_a) host_b "cm-merge-b" b in
  let chunks =
    ref
      (Chunk.build ~config:diff_config (Editor_state.doc state_a)
         (Editor_state.doc state_b))
  in
  let add =
    State.Extension.group
      [
        State.State_field.init Merge.chunks_field (fun _ -> !chunks);
        State.Compartment.of_ collapse_config (collapse_extension collapse);
      ]
  in
  let make_view state host =
    let effects =
      [ State.State_effect.of_ State.State_effect.append_config add ]
    in
    let state =
      Transaction.state
        (Editor_state.update state [ Transaction.spec ~effects () ])
    in
    let dispatch_transactions transactions target =
      match !owner with
      | None -> Editor.update target transactions
      | Some t -> with_dispatch t (fun () -> dispatch t transactions target)
    in
    Editor.create ~state ?host ~dispatch_transactions ()
  in
  let a = make_view state_a host_a in
  view_a := Some a;
  let b = make_view state_b host_b in
  let request_frame =
    match (request_frame, host_a, host_b) with
    | Some _, _, _ -> request_frame
    | None, Some host, _ | None, None, Some host ->
        Some host.View.View_host.request_frame
    | None, None, None -> None
  in
  let layout = { orientation; revert; buttons = [] } in
  let t =
    {
      a;
      b;
      scroll_offset_top;
      request_frame;
      on_layout;
      chunks;
      layout;
      diff_config = Some diff_config;
      cancel_frame = None;
      must_measure = true;
      top_a = 0.;
      top_b = 0.;
      measuring = false;
      dispatching = false;
      destroyed = false;
    }
  in
  owner := Some t;
  on_layout layout;
  schedule_measure t ~force:true;
  t

let reconfigure t ?orientation ?revert ?highlight_changes ?gutter ?collapse
    ?diff_config () =
  if t.destroyed then Ok ()
  else
    let result =
      with_dispatch t (fun () ->
          Option.iter (fun config -> t.diff_config <- config) diff_config;
          let collapse_effects =
            match collapse with
            | None -> []
            | Some config ->
                [
                  State.Compartment.reconfigure collapse_config
                    (collapse_extension config);
                ]
          in
          let effects_a, effects_b =
            match (highlight_changes, gutter) with
            | None, None -> (collapse_effects, collapse_effects)
            | _ ->
                let current_highlight, current_gutter =
                  match Editor_state.facet (Editor.state t.a) Merge.config with
                  | Some config -> (config.highlight_changes, config.mark_gutter)
                  | None -> (true, true)
                in
                let highlight_changes =
                  Option.value highlight_changes ~default:current_highlight
                in
                let mark_gutter = Option.value gutter ~default:current_gutter in
                let effects side sibling =
                  let config =
                    side_config side sibling ~highlight_changes ~mark_gutter
                  in
                  State.Compartment.reconfigure split_config config
                  :: collapse_effects
                in
                (effects A (fun () -> Some t.b), effects B (fun () -> Some t.a))
          in
          let apply view = function
            | [] -> Ok ()
            | effects ->
                let transaction =
                  Editor_state.update (Editor.state view)
                    [ Transaction.spec ~effects () ]
                in
                dispatch t [ transaction ] view
          in
          Result.bind (apply t.a effects_a) (fun () -> apply t.b effects_b))
    in
    Result.map
      (fun () ->
        if not t.destroyed then (
          let orientation =
            Option.value orientation ~default:t.layout.orientation
          in
          let revert = Option.value revert ~default:t.layout.revert in
          if orientation <> t.layout.orientation || revert <> t.layout.revert
          then publish_layout t { orientation; revert; buttons = [] };
          schedule_measure t ~force:true))
      result

let revert_chunk t index =
  if t.destroyed || index < 0 then false
  else
    match t.layout.revert with
    | None -> false
    | Some direction -> (
        match List.nth_opt (chunks t) index with
        | None -> false
        | Some chunk ->
            let source, source_side, destination =
              match direction with
              | A_to_b -> (t.a, Merge.A, t.b)
              | B_to_a -> (t.b, Merge.B, t.a)
            in
            let changes =
              Merge.copy_change ~source:(Editor.state source) ~source_side
                ~destination:(Editor_state.doc (Editor.state destination))
                chunk
            in
            Editor.dispatch_specs destination
              [ Transaction.spec ~changes ~user_event:"revert" () ]
            |> Result.is_ok)

let destroy t =
  if not t.destroyed then (
    t.destroyed <- true;
    let cancel_frame = t.cancel_frame in
    t.cancel_frame <- None;
    Option.iter (fun cancel -> cancel ()) cancel_frame;
    ignore (Editor.destroy t.a);
    ignore (Editor.destroy t.b))
