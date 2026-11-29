(* Adapted from @codemirror/merge src/mergeview.ts at d206cc871bf9f.
   Copyright (C) 2018-2022 by Marijn Haverbeke and others (MIT). *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Editor = View.Editor_view
module Editor_state = State.Editor_state
module Edit = State.Transaction
module Change = State.Change_set
module Update = View.View_update
open Merge_state

type orientation = A_b | B_a
type revert_direction = A_to_b | B_to_a
type geometry = { document_top : float; scroller_offset_top : float }

type control = {
  index : int;
  top : float;
  points_left : bool;
  label : string;
  content : Merge_widget.node option;
  activate : unit -> bool;
}

type host = {
  a : View.View_host.t;
  b : View.View_host.t;
  request_frame : (unit -> unit) -> unit -> unit;
  geometry : side -> geometry option;
  set_orientation : orientation -> unit;
  render_controls : control list option -> unit;
  destroy : unit -> unit;
}

type editor_config = {
  doc : Change.insert option;
  selection : State.Editor_selection.t option;
  extensions : State.Extension.t;
}

let editor_config ?doc ?selection ?(extensions = State.Extension.empty) () =
  { doc; selection; extensions }

type config = {
  orientation : orientation;
  revert_controls : revert_direction option;
  render_revert_control : (unit -> Merge_widget.node) option;
  highlight_changes : bool;
  gutter : bool;
  collapse_unchanged : Merge_deco.collapse_config option;
  diff_config : Diff.config option;
}

let config ?(orientation = A_b) ?revert_controls ?render_revert_control
    ?(highlight_changes = true) ?(gutter = true) ?collapse_unchanged
    ?(diff_config = default_diff_config) () =
  {
    orientation;
    revert_controls;
    render_revert_control;
    highlight_changes;
    gutter;
    collapse_unchanged;
    diff_config = Some diff_config;
  }

type t = {
  a : Editor.t;
  b : Editor.t;
  host : host option;
  mutable config : config;
  mutable chunks : Chunk.t list;
  mutable controls : control list;
  mutable frame : (unit -> unit) option;
  mutable must_measure : bool;
  mutable scroller_tops : float option * float option;
  mutable measuring : bool;
  mutable updating : bool;
  mutable closing : bool;
  mutable destroyed : bool;
}

let config_compartment = State.Compartment.create ()
let collapse_compartment = State.Compartment.create ()
let a t = t.a
let b t = t.b
let chunks t = t.chunks
let siblings = merge_view_siblings
let editor_for t = function A -> t.a | B -> t.b
let other_side = function A -> B | B -> A
let doc view = Editor_state.doc (Editor.state view)
let empty = State.Extension.empty

let config_extension side sibling (config : config) =
  State.Facet.of_ Merge_state.config
    {
      side;
      sibling = Some sibling;
      highlight_changes = config.highlight_changes;
      mark_gutter = config.gutter;
      override_chunk = None;
    }

let collapse_extension = function
  | Some config -> Merge_deco.collapse_unchanged config
  | None -> empty

let views_busy t =
  Editor.update_in_progress t.a || Editor.update_in_progress t.b

let finish_destroy t =
  if t.closing && not (t.destroyed || t.updating || t.measuring || views_busy t)
  then (
    t.destroyed <- true;
    let frame = t.frame in
    t.frame <- None;
    Option.iter (fun cancel -> cancel ()) frame;
    ignore (Editor.destroy t.a);
    ignore (Editor.destroy t.b);
    Option.iter (fun (host : host) -> host.destroy ()) t.host)

let destroy t =
  t.closing <- true;
  finish_destroy t

let revert_chunk t index =
  match (List.nth_opt t.chunks (max 0 index), t.config.revert_controls) with
  | Some chunk, Some direction when index >= 0 && not t.closing ->
      let src, dst, src_side, dst_side =
        match direction with
        | A_to_b -> (t.a, t.b, A, B)
        | B_to_a -> (t.b, t.a, B, A)
      in
      let src_from, src_to = bounds src_side chunk
      and dst_from, dst_to = bounds dst_side chunk in
      let source = Editor.state src
      and dst_length = State.Text.length (doc dst) in
      let insert =
        Editor_state.slice_doc source ~from:src_from
          ~to_:(max src_from (src_to - 1))
          ()
      in
      let insert =
        if src_from <> src_to && dst_to <= dst_length then
          State.Utf16.append insert (Editor_state.line_break source)
        else insert
      in
      let changes =
        Change.Edit
          {
            from = dst_from;
            to_ = Some (min dst_length dst_to);
            insert = Some (Change.String insert);
          }
      in
      Result.is_ok
        (Editor.dispatch_specs dst
           [ Edit.spec ~changes ~user_event:"revert" () ])
  | _ -> false

let reset_controls t (host : host) =
  t.controls <- [];
  host.render_controls (Option.map (fun _ -> []) t.config.revert_controls)

let update_controls t (host : host) direction =
  let vp_a = Editor.viewport t.a and vp_b = Editor.viewport t.b in
  let points_left =
    match (t.config.orientation, direction) with
    | A_b, B_to_a | B_a, A_to_b -> true
    | _ -> false
  in
  let rec visible index cached acc = function
    | (chunk : Chunk.t) :: rest ->
        if chunk.from_a > vp_a.to_ || chunk.from_b > vp_b.to_ then List.rev acc
        else if chunk.from_a < vp_a.from || chunk.from_b < vp_b.from then
          visible (index + 1) cached acc rest
        else
          let top = (Editor.line_block_at t.a chunk.from_a).top in
          let rec seek = function
            | item :: rest when item.index < index -> seek rest
            | items -> items
          in
          let control, cached =
            match seek cached with
            | item :: rest when item.index = index ->
                ((if top = item.top then item else { item with top }), rest)
            | cached ->
                ( {
                    index;
                    top;
                    points_left;
                    label =
                      Editor_state.phrase (Editor.state t.a) "Revert this chunk";
                    content =
                      Option.map
                        (fun render -> render ())
                        t.config.render_revert_control;
                    activate = (fun () -> revert_chunk t index);
                  },
                  cached )
          in
          visible (index + 1) cached (control :: acc) rest
    | [] -> List.rev acc
  in
  let controls = visible 0 t.controls [] t.chunks in
  t.controls <- controls;
  host.render_controls (Some controls)

let samples (host : host) =
  let a = host.geometry A in
  let b = host.geometry B in
  (a, b)

let scroller_tops (a, b) =
  let top = Option.map (fun g -> g.scroller_offset_top) in
  (top a, top b)

let measure t host (geo_a, geo_b) =
  if not (t.closing || t.measuring) then (
    t.measuring <- true;
    Fun.protect
      ~finally:(fun () ->
        t.measuring <- false;
        finish_destroy t)
      (fun () ->
        t.scroller_tops <- scroller_tops (geo_a, geo_b);
        t.must_measure <- false;
        (match (geo_a, geo_b) with
        | Some a, Some b ->
            Merge_spacing.update ~a:t.a ~b:t.b ~document_top_a:a.document_top
              ~document_top_b:b.document_top t.chunks
        | _ -> ());
        if not t.closing then
          Option.iter (update_controls t host) t.config.revert_controls))

let schedule_measure t must =
  if must then t.must_measure <- true;
  match t.host with
  | Some host when (not t.closing) && Option.is_none t.frame ->
      t.frame <-
        Some
          (host.request_frame (fun () ->
               t.frame <- None;
               if not t.closing then
                 let geometry = samples host in
                 if t.must_measure || scroller_tops geometry <> t.scroller_tops
                 then measure t host geometry))
  | _ -> ()

let on_update t update =
  if t.closing then finish_destroy t;
  match t.host with
  | Some host
    when (not (t.updating || t.measuring || t.closing))
         && Option.is_none t.frame
         && (Update.height_changed update || Update.viewport_changed update)
         && not
              (List.exists Merge_spacing.adjusted (Update.transactions update))
    ->
      measure t host (samples host)
  | _ -> ()

let set_chunks state chunks =
  Editor_state.update state
    [
      Edit.spec
        ~effects:[ State.State_effect.of_ Merge_state.set_chunks chunks ]
        ();
    ]

let update_both t side target trs =
  let start = Editor.state target in
  let rec resolve index state changes = function
    | [] -> Ok (state, changes)
    | tr :: rest ->
        if Edit.start_state tr != state then
          Error (Editor.Transaction_start_mismatch index)
        else
          let changes =
            if not (Edit.doc_changed tr) then changes
            else
              let next = Edit.changes tr in
              Some
                (match changes with
                | None -> next
                | Some accumulated -> Change.compose accumulated next)
          in
          resolve (index + 1) (Edit.state tr) changes rest
  in
  match resolve 0 start None trs with
  | Error _ as err -> err
  | Ok (_, None) ->
      schedule_measure t false;
      Editor.update target trs
  | Ok (last, Some changes) -> (
      let other = editor_for t (other_side side) in
      if Editor.update_in_progress other then Error Editor.Update_in_progress
      else
        let old = t.chunks in
        let changes = Change.desc changes and new_doc = Editor_state.doc last in
        let config = t.config.diff_config in
        let next =
          match side with
          | A -> Chunk.update_a ?config old ~a:new_doc ~b:(doc other) ~changes
          | B -> Chunk.update_b ?config old ~a:(doc other) ~b:new_doc ~changes
        in
        let source_update = trs @ [ set_chunks last next ] in
        let sibling_update = [ set_chunks (Editor.state other) next ] in
        schedule_measure t true;
        t.chunks <- next;
        match Editor.update target source_update with
        | Ok () -> Editor.update other sibling_update
        | Error _ as err ->
            t.chunks <- old;
            err)

let with_update t f =
  t.updating <- true;
  Fun.protect
    ~finally:(fun () ->
      t.updating <- false;
      finish_destroy t)
    f

let dispatch t side target trs =
  if t.updating || t.closing || Editor.update_in_progress target then
    Error Editor.Update_in_progress
  else with_update t (fun () -> update_both t side target trs)

let create ?(config = config ()) ?host ~a ~b () =
  let controller = ref None in
  let sibling side () =
    match !controller with
    | Some t -> editor_for t (other_side side)
    | None -> raise Not_found
  in
  let listen update = Option.iter (fun t -> on_update t update) !controller in
  let shared =
    State.Extension.group
      [
        Merge_deco.decorate_chunks;
        Merge_spacing.extension;
        State.Facet.of_ Editor.update_listener listen;
      ]
  in
  let state side ({ doc; selection; extensions } : editor_config) =
    let class_name = match side with A -> "cm-merge-a" | B -> "cm-merge-b" in
    let attrs = Editor.Static_attributes [ ("class", class_name) ] in
    let clock =
      Option.map
        (fun (host : host) ->
          (match side with A -> host.a | B -> host.b).now_ms)
        host
    in
    Editor_state.create ?doc ?selection ?clock
      ~extensions:
        (State.Extension.group
           [
             extensions;
             State.Facet.of_ Editor.editor_attributes attrs;
             State.Compartment.of_ config_compartment
               (config_extension side (sibling side) config);
             shared;
           ])
      ()
  in
  let state_a = state A a and state_b = state B b in
  let chunks =
    Chunk.build ?config:config.diff_config (Editor_state.doc state_a)
      (Editor_state.doc state_b)
  in
  let initial_chunks = ref chunks in
  let initialize =
    State.Extension.group
      [
        State.State_field.init Merge_state.chunks (fun _ ->
            Some
              (match !controller with
              | None -> !initial_chunks
              | Some t -> t.chunks));
        State.Compartment.of_ collapse_compartment
          (collapse_extension config.collapse_unchanged);
      ]
  in
  let create_editor side state host =
    let append =
      State.State_effect.of_ State.State_effect.append_config initialize
    in
    let state =
      Edit.state
        (Editor_state.update state [ Edit.spec ~effects:[ append ] () ])
    in
    Editor.create ~state ?host
      ~dispatch_transactions:(fun trs view ->
        match !controller with
        | Some t -> dispatch t side view trs
        | None -> Error Editor.Update_in_progress)
      ()
  in
  Option.iter
    (fun (host : host) -> host.set_orientation config.orientation)
    host;
  let a =
    create_editor A state_a (Option.map (fun (host : host) -> host.a) host)
  in
  let b =
    create_editor B state_b (Option.map (fun (host : host) -> host.b) host)
  in
  let t =
    {
      a;
      b;
      host;
      config;
      chunks;
      controls = [];
      frame = None;
      must_measure = true;
      scroller_tops = (None, None);
      measuring = false;
      updating = false;
      closing = false;
      destroyed = false;
    }
  in
  controller := Some t;
  initial_chunks := [];
  if Option.is_some config.revert_controls then
    Option.iter (reset_controls t) host;
  schedule_measure t true;
  t

let reconfigure ?orientation ?revert_controls ?render_revert_control
    ?highlight_changes ?gutter ?collapse_unchanged ?diff_config t =
  if not (t.closing || t.updating || t.measuring || views_busy t) then
    with_update t (fun () ->
        let current = t.config in
        let use arg current = Option.value arg ~default:current in
        let config =
          {
            orientation = use orientation current.orientation;
            revert_controls = use revert_controls current.revert_controls;
            render_revert_control =
              use render_revert_control current.render_revert_control;
            highlight_changes = use highlight_changes current.highlight_changes;
            gutter = use gutter current.gutter;
            collapse_unchanged =
              use collapse_unchanged current.collapse_unchanged;
            diff_config = use diff_config current.diff_config;
          }
        in
        let orientation_changed = config.orientation <> current.orientation in
        t.config <- config;
        Option.iter
          (fun (host : host) ->
            if orientation_changed then host.set_orientation config.orientation;
            if
              Option.is_some revert_controls
              || Option.is_some render_revert_control
              || (orientation_changed && Option.is_some config.revert_controls)
            then reset_controls t host)
          t.host;
        let effects side =
          let visual =
            if Option.is_some highlight_changes || Option.is_some gutter then
              let sibling () = editor_for t (other_side side) in
              [
                State.Compartment.reconfigure config_compartment
                  (config_extension side sibling config);
              ]
            else []
          in
          match collapse_unchanged with
          | None -> visual
          | Some collapse ->
              visual
              @ [
                  State.Compartment.reconfigure collapse_compartment
                    (collapse_extension collapse);
                ]
        in
        let update side =
          match effects side with
          | [] -> ()
          | effects ->
              let view = editor_for t side in
              let tr =
                Editor_state.update (Editor.state view)
                  [ Edit.spec ~effects () ]
              in
              ignore (update_both t side view [ tr ])
        in
        update A;
        update B;
        schedule_measure t true)
