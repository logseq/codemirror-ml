(* Adapted from CodeMirror View 6.44.2 (139478818ccfd18b2625d3b6a7e5449087065225),
   rectangular-selection.ts and dropcursor.ts. Copyright (C) 2018-2021 by
   Marijn Haverbeke and others. See LICENSE. *)

module State = Codemirror_ml_state
module E = Editor_view
module Event = View_event
module Rect = Rectangular_selection
module U = View_update

let rectangular_selection () = State.Facet.of_ E.rectangular_selection true

let on_crosshair state view event =
  Option.iter
    (fun next ->
      state := next;
      ignore (E.update view []))
    (Rect.update_crosshair !state event)

let crosshair =
  let observe key wrap state view event =
    Option.iter (fun input -> on_crosshair state view (wrap input)) (Event.get key event)
  in
  E.Plugin.define
    ~spec:
      {
        View_plugin.default_spec with
        event_observers =
          [
            ("keydown", observe Event.cursor_key_down (fun key -> Rect.Key_down key));
            ("keyup", observe Event.cursor_key_up (fun key -> Rect.Key_up key));
            ("mousemove", observe Event.cursor_mouse_move (fun mods -> Rect.Mouse_move mods));
            ("pointermove", observe Event.cursor_pointer_move (fun mods -> Rect.Mouse_move mods));
          ];
      }
    ~provide:(fun plugin ->
      State.Facet.of_ E.content_attributes
        (Dynamic_attributes
           (fun view ->
             match E.plugin view plugin with
             | Some state when Rect.crosshair_is_down !state -> [ ("style", "cursor: crosshair") ]
             | _ -> [])))
    (fun _ () -> ref (Rect.crosshair ()))

let crosshair_cursor () = E.Plugin.extension crosshair

let map_position pos changes = Option.map (State.Change_desc.map_pos changes) pos
let set_position = State.State_effect.define ~map:(fun pos changes -> Some (map_position pos changes)) ()

let drop_position =
  State.State_field.define ~create:(fun _ -> None)
    ~update:(fun pos tr ->
      let pos =
        if State.Transaction.doc_changed tr then
          map_position pos (State.Change_set.desc (State.Transaction.changes tr))
        else pos
      in
      List.fold_left
        (fun pos value -> Option.value (State.State_effect.get set_position value) ~default:pos)
        pos (State.Transaction.effects tr))
    ()

let position state = Option.join (State.Editor_state.field_opt state drop_position)

let set_drop_position view pos =
  if position (E.state view) <> pos then
    ignore (E.dispatch_specs view [ State.Transaction.spec ~effects:[ State.State_effect.of_ set_position pos ] () ])

type drop_marker = {
  request : (E.t, View_host.drop_cursor option) Measure.request;
  clear : unit -> unit;
}

let drop_marker =
  E.Plugin.define
    ~spec:
      {
        View_plugin.default_spec with
        update =
          (fun marker update ->
            let prior = position (U.start_state update)
            and pos = position (U.state update) in
            let view = U.view update in
            match pos with
            | None -> if Option.is_some prior then E.draw_drop_cursor view None
            | Some _ ->
                if Option.is_none prior then E.draw_drop_cursor view (Some Hidden);
                if prior <> pos || U.geometry_changed update || U.viewport_changed update then
                  E.request_measure ~request:marker.request view);
        destroy = (fun marker -> marker.clear ());
        event_observers =
          [
            ( "dragover",
              (fun _ view event ->
                Option.iter
                  (fun (x, y) -> set_drop_position view (E.pos_at_coords view { x; y }))
                  (Event.get Event.drop_cursor_over event)) );
            ( "dragleave",
              (fun _ view event ->
                if Event.get Event.drop_cursor_leave event = Some true then
                  set_drop_position view None) );
            ("dragend", (fun _ view _ -> set_drop_position view None));
            ("drop", (fun _ view _ -> set_drop_position view None));
            ("scroll", (fun marker view _ ->
                if Option.is_some (position (E.state view)) then
                  E.request_measure ~request:marker.request view));
          ];
      }
    (fun view () ->
      let active = ref true in
      let request =
        Measure.request ~key:(Measure.key ())
          ~write:(fun cursor view -> if !active then E.draw_drop_cursor view cursor)
          (fun view ->
            Option.map
              (fun pos ->
                match E.measure_drop_cursor view pos with Some rect -> View_host.At rect | None -> Hidden)
              (position (E.state view)))
      in
      {
        request;
        clear =
          (fun () ->
            active := false;
            E.draw_drop_cursor view None);
      })

let drop_cursor_extension =
  lazy
    (let theme =
       E.base_theme
         [ ( ".cm-dropCursor",
             Some
               [
                 ("position", Style_mod.Value "absolute");
                 ("border-left", Value "1.2px solid black");
                 ("margin-left", Value "-0.6px");
                 ("pointer-events", Value "none");
               ] ) ]
       |> Result.get_ok
     in
     State.Extension.group
       [ State.State_field.extension drop_position; E.Plugin.extension drop_marker; theme ])

let drop_cursor () = Lazy.force drop_cursor_extension
