(* SPDX-License-Identifier: MIT
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   Ported from CodeMirror lint 6.9.8, f71583124fa13052d0ac1c5ead5813448a429353. *)
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Core = Lint_core
module EV = View.Editor_view
open State

module Id_table = Hashtbl.Make (struct
  type t = Core.id

  let equal = Core.equal_id
  let hash = Hashtbl.hash
end)

type diagnostic = (EV.t, View.Overlay.node) Core.diagnostic
type resolved = (EV.t, View.Overlay.node) Core.resolved
type filter = diagnostic list -> Editor_state.t -> diagnostic list
type source = EV.t -> ((diagnostic list, exn) result -> unit) -> unit -> unit

let synchronous run view settle =
  (try settle (Ok (run view)) with exn -> settle (Error exn));
  Fun.id

type config = {
  delay : float option;
  marker_filter : filter option;
  tooltip_filter : filter option;
  needs_refresh : (EV.update -> bool) option;
  hide_on : (Transaction.t -> int -> int -> bool option) option;
  auto_panel : bool;
}

let config ?delay ?marker_filter ?tooltip_filter ?needs_refresh ?hide_on
    ?(auto_panel = false) () =
  Option.iter
    (fun delay -> if not (delay >= 0.) then invalid_arg "Negative lint delay")
    delay;
  { delay; marker_filter; tooltip_filter; needs_refresh; hide_on; auto_panel }

type settings = {
  sources : source list;
  configs : config list;
  delay_ms : float;
  auto : bool;
}

let config_facet =
  Facet.define
    ~combine:(fun inputs ->
      let sources = List.filter_map fst inputs
      and configs = List.map snd inputs in
      let delays = List.filter_map (fun config -> config.delay) configs in
      let delay_ms =
        match delays with
        | [] -> 750.
        | first :: rest -> List.fold_left max first rest
      in
      {
        sources;
        configs;
        delay_ms;
        auto = List.exists (fun config -> config.auto_panel) configs;
      })
    ()

let filter_with select configs reports state =
  List.fold_left
    (fun reports config ->
      match select config with
      | None -> reports
      | Some filter -> filter reports state)
    reports configs

module Diagnostic_widget =
  View.Decoration.Widget.Make
    (struct
      type t = Core.severity

      let equal a b = Core.severity_weight a = Core.severity_weight b
    end)
    ()

type tooltip = { span : Core.range; diagnostics : diagnostic list }
type hover_origin = Content | Navigation | Gutter
type hover = { tooltip : tooltip; origin : hover_origin }

type lint_state = {
  diagnostics : (EV.t, View.Overlay.node) Core.t;
  decorations : View.Decoration.set;
  selected : resolved option;
  panel_open : bool;
  focus_id : int;
  hover : hover option;
}

let diagnostics value = value.diagnostics
let decorations value = value.decorations
let selected value = value.selected
let panel_open value = value.panel_open

let set_diagnostics_effect : diagnostic list State_effect.key =
  State_effect.define ()

let toggle_panel : bool State_effect.key = State_effect.define ()

let move_panel_selection : resolved option State_effect.key =
  State_effect.define ()

let set_hover : hover option State_effect.key = State_effect.define ()
let focus_panel : unit State_effect.key = State_effect.define ()

let projection changes =
  let assoc = function Core.Before -> -1 | Core.After -> 1 in
  Core.
    {
      map_pos =
        (fun side pos -> Change_desc.map_pos changes ~assoc:(assoc side) pos);
      track_deleted =
        (fun side pos ->
          Change_desc.map_pos_tracked changes ~assoc:(assoc side)
            ~mode:Change_desc.Track_del pos);
      touches_range =
        (fun span ->
          match
            Change_desc.touches_range changes ~from:span.from ~to_:span.to_ ()
          with
          | Change_desc.Untouched -> Untouched
          | Change_desc.Touched -> Touched
          | Change_desc.Covered -> Covered);
    }

let document state =
  let doc = Editor_state.doc state in
  Core.
    {
      length = Text.length doc;
      is_line_break = (fun pos -> (Text.line_bounds_at doc pos).to_ = pos);
    }

let marker_decoration (marker : (EV.t, View.Overlay.node) Core.marker) =
  let decoration =
    match marker.kind with
    | Core.Point ->
        View.Decoration.widget
          (Diagnostic_widget.create
             ~attributes:
               [
                 ( "class",
                   "cm-lintPoint cm-lintPoint-"
                   ^ Core.severity_name marker.strength );
               ]
             marker.strength)
    | Core.Mark { inclusive_end; classes } ->
        let class_name =
          String.concat " "
            (("cm-lintRange cm-lintRange-" ^ Core.severity_name marker.strength)
            :: classes)
        in
        View.Decoration.mark ~class_name ~inclusive_end ()
  in
  View.Decoration.range decoration ~from:marker.span.from ~to_:marker.span.to_

let publish state value reports =
  let settings = Editor_state.facet state config_facet in
  let diagnostics =
    Core.replace ~document:(document state)
      ~marker_filter:(fun reports ->
        filter_with (fun c -> c.marker_filter) settings.configs reports state)
      reports
  in
  {
    value with
    diagnostics;
    selected = Core.find diagnostics;
    decorations =
      View.Decoration.set
        (List.map marker_decoration (Core.markers diagnostics));
    panel_open = (if settings.auto then reports <> [] else value.panel_open);
  }

let hides_tooltip transaction hover =
  let settings =
    Editor_state.facet (Transaction.state transaction) config_facet
  in
  let from = hover.tooltip.span.from and to_ = hover.tooltip.span.to_ in
  let decision =
    List.fold_left
      (fun previous config ->
        match (previous, config.hide_on) with
        | Some true, _ -> previous
        | _, None -> previous
        | _, Some hide -> hide transaction from to_)
      None settings.configs
  in
  match decision with
  | Some result -> result
  | None ->
      let line =
        Text.line_bounds_at
          (Editor_state.doc (Transaction.start_state transaction))
          from
      in
      List.exists
        (State_effect.is set_diagnostics_effect)
        (Transaction.effects transaction)
      || Change_set.touches_range
           (Transaction.changes transaction)
           ~from:line.from ~to_:(max line.to_ to_) ()
         <> Change_desc.Untouched

let update_field value transaction =
  let state = Transaction.state transaction
  and changes = Transaction.changes transaction in
  let changed = Transaction.doc_changed transaction in
  let value =
    if changed && Core.diagnostic_count value.diagnostics > 0 then
      let diagnostics =
        Core.map (projection (Change_set.desc changes)) value.diagnostics
      in
      let selected =
        Option.bind value.selected (fun selected ->
            let after =
              Change_set.map_pos changes ~assoc:1 selected.current.from
            in
            match Core.find ~id:selected.diagnostic.id ~after diagnostics with
            | Some _ as found -> found
            | None -> Core.find ~after diagnostics)
      in
      {
        value with
        diagnostics;
        selected;
        decorations =
          View.Decoration.map value.decorations (Change_set.desc changes);
        panel_open =
          value.panel_open
          && (Core.diagnostic_count diagnostics > 0
             || not (Editor_state.facet state config_facet).auto);
      }
    else value
  in
  let hover =
    Option.bind value.hover (fun hover ->
        let selection =
          Editor_selection.main (Transaction.new_selection transaction)
        in
        let dismiss_navigation =
          hover.origin = Navigation
          && (changed
             || Selection_range.head selection < hover.tooltip.span.from
             || Selection_range.head selection > hover.tooltip.span.to_)
        in
        if
          dismiss_navigation
          || (hover.origin <> Gutter || changed)
             && hides_tooltip transaction hover
        then None
        else if changed then
          let span =
            Core.
              {
                from = Change_set.map_pos changes hover.tooltip.span.from;
                to_ = Change_set.map_pos changes hover.tooltip.span.to_;
              }
          in
          Some { hover with tooltip = { hover.tooltip with span } }
        else Some hover)
  in
  List.fold_left
    (fun value item ->
      match State_effect.get set_diagnostics_effect item with
      | Some reports -> publish state value reports
      | None -> (
          match State_effect.get toggle_panel item with
          | Some panel_open -> { value with panel_open }
          | None -> (
              match State_effect.get move_panel_selection item with
              | Some selected -> { value with selected }
              | None -> (
                  match State_effect.get set_hover item with
                  | Some hover -> { value with hover }
                  | None ->
                      if State_effect.is focus_panel item then
                        { value with focus_id = value.focus_id + 1 }
                      else value))))
    { value with hover }
    (Transaction.effects transaction)

let lint_state =
  State_field.define
    ~create:(fun _ ->
      {
        diagnostics = Core.empty;
        decorations = View.Decoration.none;
        selected = None;
        panel_open = false;
        focus_id = 0;
        hover = None;
      })
    ~update:update_field
    ~provide:(fun field ->
      Extension.group
        [
          Facet.from_map EV.decorations field (fun value ->
              EV.Static value.decorations);
          Facet.from_map EV.decorations field (fun value ->
              EV.Static
                (match value.selected with
                | Some selected
                  when value.panel_open
                       && selected.current.from < selected.current.to_ ->
                    View.Decoration.set
                      [
                        View.Decoration.range
                          (View.Decoration.mark
                             ~class_name:"cm-lintRange cm-lintRange-active" ())
                          ~from:selected.current.from ~to_:selected.current.to_;
                      ]
                | _ -> View.Decoration.none));
        ])
    ()

let field view = Editor_state.field_opt (EV.state view) lint_state

let diagnostic_count state =
  match Editor_state.field_opt state lint_state with
  | None -> 0
  | Some value -> Core.diagnostic_count value.diagnostics

let for_each_diagnostic state callback =
  Option.iter
    (fun value ->
      Core.iter value.diagnostics (fun resolved ->
          callback resolved.diagnostic resolved.current.from
            resolved.current.to_))
    (Editor_state.field_opt state lint_state)

let dispatch view spec =
  match EV.dispatch_specs view [ spec ] with Ok () -> true | Error _ -> false

let effects view effects = dispatch view (Transaction.spec ~effects ())

let apply_action view id ~index =
  match
    Option.bind (field view) (fun value ->
        Core.resolve_action value.diagnostics id ~index)
  with
  | None -> false
  | Some (action, range) ->
      action.apply view range;
      true

let tooltip_at view ~pos ~side =
  Option.bind (field view) (fun value ->
      let found = ref None in
      Core.between value.diagnostics
        ~from:(pos - if side < 0 then 1 else 0)
        ~to_:(pos + if side > 0 then 1 else 0)
        (fun marker ->
          let span = marker.Core.span in
          if
            pos >= span.from && pos <= span.to_
            && (span.from = span.to_
               || ((pos > span.from || side > 0) && (pos < span.to_ || side < 0))
               )
          then (
            found := Some { span; diagnostics = marker.members };
            false)
          else true);
      Option.map
        (fun (tooltip : tooltip) ->
          let settings = Editor_state.facet (EV.state view) config_facet in
          {
            tooltip with
            diagnostics =
              filter_with
                (fun c -> c.tooltip_filter)
                settings.configs tooltip.diagnostics (EV.state view);
          })
        !found)

let show_hover view ~pos ~side =
  match tooltip_at view ~pos ~side with
  | None -> false
  | Some tooltip ->
      effects view
        [ State_effect.of_ set_hover (Some { tooltip; origin = Content }) ]

let hide_hover view =
  match field view with
  | Some { hover = Some _; _ } ->
      ignore (effects view [ State_effect.of_ set_hover None ])
  | _ -> ()

let close_lint_panel view =
  match field view with
  | Some { panel_open = true; _ } ->
      effects view [ State_effect.of_ toggle_panel false ]
  | _ -> false

let panel_items value =
  let seen = Id_table.create 16 in
  let result = ref [] in
  Core.between value.diagnostics ~from:0 ~to_:max_int (fun marker ->
      List.iter
        (fun diagnostic ->
          if not (Id_table.mem seen diagnostic.Core.id) then (
            Id_table.add seen diagnostic.id ();
            result := diagnostic :: !result))
        marker.members;
      true);
  List.rev !result

let move_panel_item view index =
  match field view with
  | Some ({ selected = Some _; _ } as value) when index >= 0 -> (
      match
        Option.bind
          (List.nth_opt (panel_items value) index)
          (fun diagnostic -> Core.find ~id:diagnostic.Core.id value.diagnostics)
      with
      | None -> false
      | Some selected ->
          dispatch view
            (Transaction.spec
               ~selection:
                 (Editor_selection.single ~head:selected.current.to_
                    selected.current.from)
               ~scroll_into_view:true
               ~effects:
                 [ State_effect.of_ move_panel_selection (Some selected) ]
               ()))
  | _ -> false

let assign_keys actions =
  let assigned = Hashtbl.create 8 in
  List.map
    (fun action ->
      let rec find index =
        if index = String.length action.Core.name then None
        else
          let ch = action.name.[index] in
          let lower = Stdlib.Char.lowercase_ascii ch in
          if lower >= 'a' && lower <= 'z' && not (Hashtbl.mem assigned lower)
          then (
            Hashtbl.add assigned lower ();
            Some (index, ch))
          else find (index + 1)
      in
      find 0)
    actions

let panel_keydown view (event : View.Keymap.event) =
  let modifiers = event.modifiers in
  if modifiers.ctrl || modifiers.alt || modifiers.meta then false
  else
    match field view with
    | None | Some { panel_open = false; _ } -> false
    | Some value -> (
        let items = panel_items value in
        let selected_index =
          match value.selected with
          | None -> -1
          | Some selected ->
              let rec find index = function
                | [] -> -1
                | item :: rest ->
                    if Core.equal_id item.Core.id selected.diagnostic.id then
                      index
                    else find (index + 1) rest
              in
              find 0 items
        in
        let amount = List.length items in
        let move index =
          if amount > 0 then ignore (move_panel_item view index);
          true
        in
        match View.Keymap.key_name event.key with
        | "Escape" ->
            ignore (close_lint_panel view);
            EV.focus view;
            true
        | "ArrowUp" | "PageUp" ->
            move
              (if amount = 0 then 0
               else (selected_index - 1 + amount) mod amount)
        | "ArrowDown" | "PageDown" ->
            move (if amount = 0 then 0 else (selected_index + 1) mod amount)
        | "Home" -> move 0
        | "End" -> move (amount - 1)
        | "Enter" ->
            EV.focus view;
            true
        | key when String.length key = 1 && selected_index >= 0 -> (
            match List.nth_opt items selected_index with
            | None -> false
            | Some diagnostic ->
                let upper = Stdlib.Char.uppercase_ascii key.[0] in
                if upper < 'A' || upper > 'Z' then false
                else (
                  List.iteri
                    (fun index assigned ->
                      match assigned with
                      | Some (_, ch) when Stdlib.Char.uppercase_ascii ch = upper
                        ->
                          ignore (apply_action view diagnostic.id ~index)
                      | _ -> ())
                    (assign_keys diagnostic.actions);
                  true))
        | _ -> false)

let navigate view forward =
  match field view with
  | None -> false
  | Some value -> (
      let main =
        Editor_selection.main (Editor_state.selection (EV.state view))
      in
      let selection =
        Core.
          { from = Selection_range.from main; to_ = Selection_range.to_ main }
      in
      let span =
        if forward then
          Option.map
            (fun resolved -> resolved.Core.current)
            (Core.next ~selection value.diagnostics)
        else Core.previous ~selection value.diagnostics
      in
      match span with
      | None -> false
      | Some span ->
          let hover =
            Option.map
              (fun tooltip -> { tooltip; origin = Navigation })
              (tooltip_at view ~pos:span.from ~side:1)
          in
          dispatch view
            (Transaction.spec
               ~selection:(Editor_selection.single ~head:span.to_ span.from)
               ~scroll_into_view:true
               ~effects:[ State_effect.of_ set_hover hover ]
               ()))

let next_diagnostic view = navigate view true
let previous_diagnostic view = navigate view false

type gutter_config = {
  hover_time : float option;
  gutter_marker_filter : filter option;
  gutter_tooltip_filter : filter option;
}

type gutter_settings = {
  hover_delay : float;
  marker_filter : filter option;
  tooltip_filter : filter option;
}

let gutter_config ?hover_time ?marker_filter ?tooltip_filter () =
  Option.iter
    (fun delay ->
      if not (delay >= 0.) then invalid_arg "Negative gutter hover time")
    hover_time;
  {
    hover_time;
    gutter_marker_filter = marker_filter;
    gutter_tooltip_filter = tooltip_filter;
  }

let gutter_config_facet =
  Facet.define
    ~combine:(fun configs ->
      let combine equal previous next =
        match (previous, next) with
        | None, value | value, None -> value
        | Some left, Some right ->
            if equal left right then previous
            else invalid_arg "Conflicting lint gutter configuration"
      in
      let delay, marker_filter, tooltip_filter =
        List.fold_left
          (fun (delay, marker, tooltip) config ->
            ( combine Float.equal delay config.hover_time,
              combine ( == ) marker config.gutter_marker_filter,
              combine ( == ) tooltip config.gutter_tooltip_filter ))
          (None, None, None) configs
      in
      {
        hover_delay = Option.value delay ~default:300.;
        marker_filter;
        tooltip_filter;
      })
    ()

type gutter_marker = {
  pos : int;
  severity : Core.severity;
  diagnostics : diagnostic list;
}

let max_severity diagnostics =
  List.fold_left
    (fun severity diagnostic ->
      if
        Core.severity_weight diagnostic.Core.severity
        > Core.severity_weight severity
      then diagnostic.severity
      else severity)
    Core.Hint diagnostics

let gutter_field =
  State_field.define
    ~create:(fun _ -> Range_set.empty)
    ~update:(fun markers transaction ->
      let markers =
        Range_set.map markers
          (Change_set.desc (Transaction.changes transaction))
      in
      List.fold_left
        (fun markers item ->
          match State_effect.get set_diagnostics_effect item with
          | None -> markers
          | Some diagnostics ->
              let state = Transaction.state transaction in
              let config = Editor_state.facet state gutter_config_facet in
              let diagnostics =
                match config.marker_filter with
                | None -> diagnostics
                | Some filter -> filter diagnostics state
              in
              let by_line = Hashtbl.create 16 in
              let doc = Editor_state.doc state in
              List.iter
                (fun diagnostic ->
                  let pos =
                    (Text.line_bounds_at doc diagnostic.Core.original.from).from
                  in
                  let previous =
                    Option.value (Hashtbl.find_opt by_line pos) ~default:[]
                  in
                  Hashtbl.replace by_line pos (diagnostic :: previous))
                diagnostics;
              Hashtbl.fold
                (fun pos diagnostics markers ->
                  let diagnostics = List.rev diagnostics in
                  Range.create ~from:pos
                    (Range_value.create ~start_side:(-1) ~end_side:(-1)
                       ~map_mode:Change_desc.Track_before ~point:true
                       { pos; severity = max_severity diagnostics; diagnostics })
                  :: markers)
                by_line []
              |> Range_set.of_ranges ~sort:true)
        markers
        (Transaction.effects transaction))
    ()

let gutter_markers state =
  let markers = ref [] in
  Option.iter
    (fun ranges ->
      Range_set.between ranges ~from:0 ~to_:max_int (fun pos _ value ->
          markers := { (Range_value.payload value) with pos } :: !markers;
          true))
    (Editor_state.field_opt state gutter_field);
  List.sort (fun a b -> Int.compare a.pos b.pos) !markers

type ui = {
  view : EV.t;
  mutable cancel_hover : unit -> unit;
  mutable hovering_overlay : bool;
  mutable pointer : View.View_host.point option;
  action_times : (int, float) Hashtbl.t Id_table.t;
}

let cancel_hover ui =
  ui.cancel_hover ();
  ui.cancel_hover <- Fun.id

let leave_hover ui =
  cancel_hover ui;
  ui.cancel_hover <-
    EV.set_timeout ui.view ~delay_ms:50. (fun () ->
        ui.cancel_hover <- Fun.id;
        if (not ui.hovering_overlay) && not (EV.has_overlay_focus ui.view) then
          hide_hover ui.view)

let pointer_move ui event =
  match View.View_event.get View.View_event.pointer_move event with
  | None -> ()
  | Some pointer ->
      let point = View.View_host.{ x = pointer.x; y = pointer.y } in
      let previous = ui.pointer in
      ui.pointer <- Some point;
      if
        Option.fold ~none:false
          ~some:(fun (p : View.View_host.point) ->
            p.x = point.x && p.y = point.y)
          previous
      then ()
      else if ui.hovering_overlay then ()
      else (
        cancel_hover ui;
        let pos = EV.pos_at_coords ui.view point in
        (match Option.bind (field ui.view) (fun value -> value.hover) with
        | Some hover
          when hover.origin <> Navigation
               && Option.fold ~none:true
                    ~some:(fun pos ->
                      pos < hover.tooltip.span.from
                      || pos > hover.tooltip.span.to_)
                    pos ->
            hide_hover ui.view
        | _ -> ());
        match pos with
        | None -> ()
        | Some pos ->
            let side =
              match EV.coords_at_pos ui.view pos with
              | Some rect when point.x < rect.left -> -1
              | _ -> 1
            in
            ui.cancel_hover <-
              EV.set_timeout ui.view ~delay_ms:300. (fun () ->
                  ui.cancel_hover <- Fun.id;
                  if not (EV.destroyed ui.view) then
                    ignore (show_hover ui.view ~pos ~side)))

let ui_plugin =
  EV.Plugin.define
    ~spec:
      {
        View.View_plugin.default_spec with
        update =
          (fun ui update ->
            if View.View_update.doc_changed update then cancel_hover ui;
            if
              List.exists
                (fun transaction ->
                  List.exists
                    (State_effect.is set_diagnostics_effect)
                    (Transaction.effects transaction))
                (View.View_update.transactions update)
            then (
              let live = Id_table.create 16 in
              for_each_diagnostic (View.View_update.state update)
                (fun diagnostic _ _ -> Id_table.replace live diagnostic.id ());
              Id_table.filter_map_inplace
                (fun id times ->
                  if Id_table.mem live id then Some times else None)
                ui.action_times));
        destroy = cancel_hover;
        event_observers =
          [
            ("pointermove", fun ui _ event -> pointer_move ui event);
            ( "pointerleave",
              fun ui _ _ ->
                ui.pointer <- None;
                leave_hover ui );
            ( "pointerdown",
              fun ui _ _ ->
                cancel_hover ui;
                hide_hover ui.view );
            ("blur", fun ui _ _ -> leave_hover ui);
          ];
      }
    (fun view () ->
      {
        view;
        cancel_hover = Fun.id;
        hovering_overlay = false;
        pointer = None;
        action_times = Id_table.create 8;
      })

let overlay_enter view () =
  Option.iter
    (fun ui ->
      ui.hovering_overlay <- true;
      cancel_hover ui)
    (EV.plugin view ui_plugin)

let overlay_leave view () =
  Option.iter
    (fun ui ->
      ui.hovering_overlay <- false;
      leave_hover ui)
    (EV.plugin view ui_plugin)

let gutter_enter view (marker : gutter_marker) () =
  Option.iter
    (fun ui ->
      cancel_hover ui;
      ui.hovering_overlay <- true;
      let config = Editor_state.facet (EV.state view) gutter_config_facet in
      let diagnostics =
        match config.tooltip_filter with
        | None -> marker.diagnostics
        | Some filter -> filter marker.diagnostics (EV.state view)
      in
      if diagnostics <> [] then
        ui.cancel_hover <-
          EV.set_timeout view ~delay_ms:config.hover_delay (fun () ->
              ui.cancel_hover <- Fun.id;
              let tooltip =
                {
                  span = Core.{ from = marker.pos; to_ = marker.pos };
                  diagnostics;
                }
              in
              ignore
                (effects view
                   [
                     State_effect.of_ set_hover
                       (Some { tooltip; origin = Gutter });
                   ])))
    (EV.plugin view ui_plugin)

let item_id diagnostic =
  (* IDs are allocated once per diagnostic, independently of its position. *)
  "cm-lint-item-" ^ Core.id_key diagnostic.Core.id

let diagnostic_node view ~in_panel ?(attrs = []) ?on_click ?(reveal = false)
    diagnostic =
  let module O = View.Overlay in
  let keys =
    if in_panel then assign_keys diagnostic.Core.actions
    else List.map (fun _ -> None) diagnostic.actions
  in
  let buttons =
    List.mapi
      (fun index (action, assigned) ->
        let activate () =
          let now = EV.now_ms view in
          let times =
            match EV.plugin view ui_plugin with
            | None -> Hashtbl.create 1
            | Some ui -> (
                match Id_table.find_opt ui.action_times diagnostic.id with
                | Some times -> times
                | None ->
                    let times = Hashtbl.create 4 in
                    Id_table.add ui.action_times diagnostic.id times;
                    times)
          in
          let fired =
            Option.value (Hashtbl.find_opt times index) ~default:neg_infinity
          in
          if now -. fired >= 100. then (
            Hashtbl.replace times index now;
            ignore (apply_action view diagnostic.id ~index));
          true
        in
        let label =
          match assigned with
          | Some (offset, _) ->
              [
                O.text (String.sub action.Core.name 0 offset);
                O.element "u" [ O.text (String.sub action.name offset 1) ];
                O.text
                  (String.sub action.name (offset + 1)
                     (String.length action.name - offset - 1));
              ]
          | _ -> [ O.text action.name ]
        in
        let class_name =
          "cm-diagnosticAction"
          ^ Option.fold ~none:""
              ~some:(fun name -> " " ^ name)
              action.button_class
        in
        O.element
          ~key:("action-" ^ string_of_int index)
          ~attrs:
            [
              ("type", "button");
              ("class", class_name);
              ("style", "margin-left:8px");
            ]
          ~on_click:activate ~on_mouse_down:activate "button" label)
      (List.combine diagnostic.actions keys)
  in
  let message =
    match diagnostic.render_message with
    | None -> O.text diagnostic.message
    | Some render -> render view
  in
  let source =
    match diagnostic.source with
    | None -> []
    | Some source ->
        [
          O.element
            ~attrs:
              [
                ("class", "cm-diagnosticSource");
                ("style", "opacity:.7;font-size:70%;margin-left:8px");
              ]
            "div"
            [ O.text source ];
        ]
  in
  let color =
    match diagnostic.severity with
    | Core.Error -> "#d11"
    | Core.Warning -> "orange"
    | Core.Info -> "#999"
    | Core.Hint -> "#66d"
  in
  O.element ~key:(item_id diagnostic) ?on_click ~reveal
    ~attrs:
      ([
         ( "class",
           "cm-diagnostic cm-diagnostic-"
           ^ Core.severity_name diagnostic.severity );
         ( "style",
           "display:block;white-space:pre-wrap;padding:3px 6px 3px \
            8px;border-left:5px solid " ^ color );
       ]
      @ attrs)
    "li"
    (O.element ~attrs:[ ("class", "cm-diagnosticText") ] "span" [ message ]
     :: buttons
    @ source)

let panel_overlay view value =
  let module O = View.Overlay in
  let items =
    List.mapi
      (fun index diagnostic ->
        let is_selected =
          Option.fold ~none:false
            ~some:(fun resolved ->
              Core.equal_id resolved.Core.diagnostic.id diagnostic.Core.id)
            value.selected
        in
        diagnostic_node view ~in_panel:true ~reveal:is_selected
          ~attrs:
            ([ ("id", item_id diagnostic); ("role", "option") ]
            @ if is_selected then [ ("aria-selected", "true") ] else [])
          ~on_click:(fun () -> move_panel_item view index)
          diagnostic)
      (panel_items value)
  in
  let items =
    if items = [] then
      [
        O.element
          ~attrs:
            [
              ("class", "cm-diagnostic cm-diagnostic-info"); ("role", "option");
            ]
          "li"
          [ O.text (Editor_state.phrase (EV.state view) "No diagnostics") ];
      ]
    else items
  in
  let active =
    match value.selected with
    | None -> []
    | Some selected ->
        [ ("aria-activedescendant", item_id selected.diagnostic) ]
  in
  let list =
    O.element
      ~key:("list-" ^ string_of_int value.focus_id)
      ~attrs:
        ([
           ("tabindex", "0");
           ("role", "listbox");
           ("aria-label", Editor_state.phrase (EV.state view) "Diagnostics");
           ( "style",
             "max-height:100px;overflow:auto;list-style:none;margin:0;padding:0"
           );
         ]
        @ active)
      ~focus:(value.focus_id > 0) ~on_keydown:(panel_keydown view) "ul" items
  in
  let close =
    O.element
      ~attrs:
        [
          ("type", "button");
          ("name", "close");
          ("aria-label", Editor_state.phrase (EV.state view) "close");
          ("style", "position:absolute;right:2px;top:2px");
        ]
      ~on_click:(fun () -> close_lint_panel view)
      "button"
      [ O.text "×" ]
  in
  O.make ~key:"lint-panel" (O.Panel `Bottom)
    (O.element
       ~attrs:
         [
           ("class", "cm-panel-lint");
           ("style", "position:relative;padding-right:24px");
         ]
       "div" [ list; close ])

let tooltip_overlay view hover =
  let module O = View.Overlay in
  O.make ~key:"lint-tooltip"
    ?anchor_id:
      (if hover.origin = Gutter then
         Some ("cm-lint-gutter-" ^ string_of_int hover.tooltip.span.from)
       else None)
    (O.Tooltip
       {
         pos = hover.tooltip.span.from;
         above = hover.origin <> Gutter;
         strict_side = false;
         arrow = false;
       })
    (O.element
       ~attrs:
         [
           ("class", "cm-tooltip-lint");
           ("style", "margin:0;padding:0;list-style:none");
         ]
       ~on_mouse_enter:(overlay_enter view) ~on_mouse_leave:(overlay_leave view)
       "ul"
       (List.map
          (diagnostic_node view ~in_panel:false)
          hover.tooltip.diagnostics))

let gutter_overlays view =
  match Editor_state.field_opt (EV.state view) gutter_field with
  | None -> []
  | Some markers ->
      let nodes = ref [] in
      let add (marker : gutter_marker) =
        let pos = marker.pos in
        let name = Core.severity_name marker.severity in
        let glyph =
          match marker.severity with
          | Core.Error -> "●"
          | Core.Warning -> "▲"
          | Core.Info -> "■"
          | Core.Hint -> "·"
        in
        nodes :=
          View.Overlay.element
            ~key:("line-" ^ string_of_int pos)
            ~anchor:pos
            ~attrs:
              [
                ("id", "cm-lint-gutter-" ^ string_of_int pos);
                ("class", "cm-lint-marker cm-lint-marker-" ^ name);
                ("aria-label", name);
              ]
            ~on_mouse_enter:(gutter_enter view marker)
            ~on_mouse_move:(gutter_enter view marker)
            ~on_mouse_leave:(overlay_leave view) "div"
            [ View.Overlay.text glyph ]
          :: !nodes
      in
      let line (block : View.View_state.block_info) =
        Range_set.between markers ~from:block.from ~to_:block.from
          (fun pos _ value ->
            if pos = block.from then
              add { (Range_value.payload value) with pos };
            true)
      in
      let widget (block : View.View_state.block_info) =
        let to_ = View.View_state.block_end block in
        let diagnostics = ref [] in
        Range_set.between markers ~from:block.from ~to_ (fun pos _ value ->
            if pos > block.from && pos < to_ then
              diagnostics :=
                List.rev_append (Range_value.payload value).diagnostics
                  !diagnostics;
            true);
        match !diagnostics with
        | [] -> ()
        | diagnostics ->
            let diagnostics = List.rev diagnostics in
            add
              {
                pos = block.from;
                severity = max_severity diagnostics;
                diagnostics;
              }
      in
      let rec composite seen_text = function
        | [] -> ()
        | (block : View.View_state.block_info) :: rest -> (
            match block.content with
            | View.View_state.Text _ when not seen_text ->
                line block;
                composite true rest
            | View.View_state.Widget_before (Some _)
            | View.View_state.Widget_after (Some _)
            | View.View_state.Widget_range (Some _) ->
                widget block;
                composite seen_text rest
            | _ -> composite seen_text rest)
      in
      List.iter
        (fun (block : View.View_state.block_info) ->
          match block.content with
          | View.View_state.Text _ -> line block
          | View.View_state.Composite parts -> composite false parts
          | View.View_state.Widget_before (Some _)
          | View.View_state.Widget_after (Some _)
          | View.View_state.Widget_range (Some _) ->
              widget block
          | _ -> ())
        (EV.viewport_line_blocks view);
      [
        View.Overlay.make ~key:"lint-gutter" (View.Overlay.Gutter `Before)
          (View.Overlay.element
             ~attrs:[ ("class", "cm-gutter-lint"); ("style", "width:1.4em") ]
             "div" (List.rev !nodes));
      ]

let overlays view =
  match field view with
  | None -> []
  | Some value ->
      let panel =
        if value.panel_open then [ panel_overlay view value ] else []
      in
      let tooltip =
        match value.hover with
        | None -> []
        | Some hover -> [ tooltip_overlay view hover ]
      in
      panel @ tooltip

let extension =
  Extension.group
    [
      State_field.extension lint_state;
      EV.Plugin.extension ui_plugin;
      Facet.of_ EV.overlays overlays;
      Facet.of_ EV.style_modules [ Lint_style.base ];
    ]

let enable state effects =
  if Option.is_some (Editor_state.field_opt state lint_state) then effects
  else effects @ [ State_effect.of_ State_effect.append_config extension ]

let set_diagnostics state reports =
  Transaction.spec
    ~effects:(enable state [ State_effect.of_ set_diagnostics_effect reports ])
    ()

let open_lint_panel view =
  effects view
    (enable (EV.state view)
       [ State_effect.of_ toggle_panel true; State_effect.of_ focus_panel () ])

let lint_gutter ?(config = gutter_config ()) () =
  Extension.group
    [
      extension;
      State_field.extension gutter_field;
      Facet.of_ gutter_config_facet config;
      Facet.of_ EV.overlays gutter_overlays;
    ]

type key_binding = { key : string; run : EV.t -> bool; prevent_default : bool }

let lint_keymap =
  [
    { key = "Mod-Shift-m"; run = open_lint_panel; prevent_default = true };
    { key = "F8"; run = next_diagnostic; prevent_default = false };
  ]

let keymap bindings =
  let module K = View.Keymap in
  let module Event = View.View_event in
  let init view () =
    let commands = Hashtbl.create (List.length bindings) in
    let bindings =
      List.mapi
        (fun index binding ->
          let key =
            match K.parse_shortcut binding.key with
            | Ok key -> key
            | Error _ -> invalid_arg ("Invalid lint shortcut " ^ binding.key)
          in
          let id = string_of_int index in
          Hashtbl.add commands id binding.run;
          K.binding ~key ~run:id ~prevent_default:binding.prevent_default ())
        bindings
    in
    match K.compile ~platform:(EV.keyboard_platform view) bindings with
    | Error (K.Prefix_conflict key) -> invalid_arg ("Conflicting lint shortcut " ^ key)
    | Ok map -> (commands, map, K.create_context (), K.create_editor_id ())
  in
  let keydown (commands, map, context, editor) view event =
    match Event.get Event.keyboard event with
    | None -> false
    | Some key ->
        let result =
          K.dispatch map context ~now_ms:(EV.now_ms view) ~editor key
            ~run:(fun id _ ->
              if (Hashtbl.find commands id) view then K.Handled else K.Pass)
        in
        result.prevent_default
  in
  EV.Plugin.extension
    (EV.Plugin.define init
       ~spec:{ View.View_plugin.default_spec with
               event_handlers = [ ("keydown", keydown) ] })

type scheduler = {
  view : EV.t;
  mutable timer : unit -> unit;
  mutable batch_timer : unit -> unit;
  mutable deadline : float;
  mutable scheduled : bool;
  mutable generation : int;
  mutable cancellations : (unit -> unit) list;
  mutable dead : bool;
}

let cancel_sources scheduler =
  scheduler.generation <- scheduler.generation + 1;
  scheduler.batch_timer ();
  scheduler.batch_timer <- Fun.id;
  let cancellations = scheduler.cancellations in
  scheduler.cancellations <- [];
  List.iter
    (fun cancel ->
      try cancel ()
      with exn -> EV.log_exception scheduler.view "lint cancellation" exn)
    cancellations

let rec run_linter scheduler () =
  scheduler.timer ();
  scheduler.timer <- Fun.id;
  let now = EV.now_ms scheduler.view in
  if scheduler.dead || EV.destroyed scheduler.view then ()
  else if now < scheduler.deadline -. 10. then
    scheduler.timer <-
      EV.set_timeout scheduler.view
        ~delay_ms:(scheduler.deadline -. now)
        (run_linter scheduler)
  else (
    scheduler.scheduled <- false;
    cancel_sources scheduler;
    let generation = scheduler.generation in
    let state = EV.state scheduler.view in
    let doc = Editor_state.doc state in
    let sources = (Editor_state.facet state config_facet).sources in
    let remaining = ref (List.length sources) and collected = ref [] in
    let current () =
      (not scheduler.dead)
      && (not (EV.destroyed scheduler.view))
      && generation = scheduler.generation
      && Editor_state.doc (EV.state scheduler.view) == doc
    in
    let publish () =
      scheduler.batch_timer <- Fun.id;
      if current () then
        let reports = List.concat (List.rev !collected) in
        ignore
          (dispatch scheduler.view
             (set_diagnostics (EV.state scheduler.view) reports))
    in
    List.iter
      (fun source ->
        let settled = ref false in
        let settle result =
          if not !settled then (
            settled := true;
            EV.defer scheduler.view (fun () ->
                if current () then
                  match result with
                  | Error exn ->
                      EV.log_exception scheduler.view "lint source" exn
                  | Ok reports ->
                      decr remaining;
                      collected := reports :: !collected;
                      scheduler.batch_timer ();
                      scheduler.batch_timer <- Fun.id;
                      if !remaining = 0 then publish ()
                      else
                        scheduler.batch_timer <-
                          EV.set_timeout scheduler.view ~delay_ms:200. publish))
        in
        let cancel =
          try source scheduler.view settle
          with exn ->
            settle (Error exn);
            Fun.id
        in
        if not !settled then
          scheduler.cancellations <-
            (fun () -> if not !settled then cancel ())
            :: scheduler.cancellations)
      sources)

let schedule scheduler delay =
  scheduler.deadline <- EV.now_ms scheduler.view +. delay;
  if not scheduler.scheduled then (
    scheduler.scheduled <- true;
    scheduler.timer <-
      EV.set_timeout scheduler.view ~delay_ms:delay (run_linter scheduler))

let scheduler_plugin =
  EV.Plugin.define
    ~spec:
      {
        View.View_plugin.default_spec with
        update =
          (fun scheduler update ->
            let config =
              Editor_state.facet (View.View_update.state update) config_facet
            in
            if
              View.View_update.doc_changed update
              || config
                 != Editor_state.facet
                      (View.View_update.start_state update)
                      config_facet
              || List.exists
                   (fun config ->
                     Option.fold ~none:false
                       ~some:(fun refresh -> refresh update)
                       config.needs_refresh)
                   config.configs
            then (
              cancel_sources scheduler;
              schedule scheduler config.delay_ms));
        destroy =
          (fun scheduler ->
            scheduler.dead <- true;
            scheduler.timer ();
            cancel_sources scheduler);
      }
    (fun view () ->
      let scheduler =
        {
          view;
          timer = Fun.id;
          batch_timer = Fun.id;
          deadline = 0.;
          scheduled = false;
          generation = 0;
          cancellations = [];
          dead = false;
        }
      in
      schedule scheduler
        (Editor_state.facet (EV.state view) config_facet).delay_ms;
      scheduler)

let linter ?(config = config ()) source =
  Extension.group
    [
      extension;
      Facet.of_ config_facet (source, config);
      EV.Plugin.extension scheduler_plugin;
    ]

let force_linting view =
  Option.iter
    (fun scheduler ->
      if scheduler.scheduled then (
        scheduler.deadline <- EV.now_ms view;
        run_linter scheduler ()))
    (EV.plugin view scheduler_plugin)
