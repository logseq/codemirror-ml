module View = Codemirror_ml_view
module Core = View.View_host
module Event = View.View_event
module Range = Codemirror_ml_state.Selection_range
module Overlay = View.Overlay
module Keymap = View.Keymap
module E = View.Editor_view
module Pointer = View.Pointer
module Tooltip = Core.Tooltip_surface

type ('custom, 'node) tooltip_keys = ('custom, 'node) Tooltip_host.keys

let tooltip_keys = Tooltip_host.keys
let tooltip_content = Tooltip_host.content
let tooltip_parent = Tooltip_host.parent
let event_keys = Hashtbl.create 24

let event_key name =
  match Hashtbl.find_opt event_keys name with
  | Some key -> key
  | None ->
      let key = Event.define name in
      Hashtbl.add event_keys name key;
      key

let name = function
  | Input.Key_down _ -> "keydown"
  | Key_up _ -> "keyup"
  | Pointer (Down, _) -> "pointerdown"
  | Pointer (Move, _) -> "pointermove"
  | Pointer (Up, _) -> "pointerup"
  | Pointer (Enter, _) -> "pointerenter"
  | Pointer (Leave, _) -> "pointerleave"
  | Pointer (Cancel, _) -> "pointercancel"
  | Pointer (Capture_lost, _) -> "lostpointercapture"
  | Wheel _ -> "wheel"
  | Drag (Drag_start, _, _) -> "dragstart"
  | Drag (Drag_enter, _, _) -> "dragenter"
  | Drag (Drag_over, _, _) -> "dragover"
  | Drag (Drag_leave, _, _) -> "dragleave"
  | Drag (Drop, _, _) -> "drop"
  | Drag (Drag_end, _, _) -> "dragend"
  | Clipboard (Copy_request, _) -> "copy"
  | Clipboard (Cut_request, _) -> "cut"
  | Clipboard (Paste_request, _) -> "paste"
  | Focus_changed { content_focused; window_focused } ->
      if content_focused && window_focused then "focus" else "blur"
  | Selection_changed _ -> "selectionchange"
  | Composition { phase; _ } -> (
      match phase with
      | Start -> "compositionstart"
      | Update -> "compositionupdate"
      | End -> "compositionend"
      | Cancel_composition -> "compositioncancel")
  | Before_edit _ -> "beforeinput"
  | Text_edit _ | Text_edit_lines _ -> "input"
  | Scrolled -> "scroll"
  | Invalidated _ -> "layoutinvalidated"

let rect (box : Geometry.rect) : Core.rect =
  { left = box.left; right = box.right; top = box.top; bottom = box.bottom }

let point (point : Geometry.point) : Core.point = { x = point.x; y = point.y }
let assoc = function Geometry.Before -> -1 | Neutral -> 0 | After -> 1

let affinity value =
  if value < 0 then Geometry.Before else if value > 0 then After else Neutral

let direction = function
  | Geometry.Left_to_right -> Core.Left_to_right
  | Right_to_left -> Right_to_left

let key = function
  | Input.Named value -> Keymap.key_of_name value
  | Input.Character value -> Keymap.key_of_utf16 value

let keyboard (k : Input.keyboard) : Keymap.event =
  let { Input.alt; ctrl; meta; shift } = k.modifiers in
  { key = key k.key; base_key = Option.map key k.base_key;
    shifted_key = Option.map key k.shifted_key; is_modifier = k.is_modifier;
    modifiers = { alt; ctrl; meta; shift } }

let pointer (p : Input.pointer) : Event.pointer =
  let button = match p.button with
    | None -> -1 | Some Primary -> 0 | Some Auxiliary -> 1
    | Some Secondary -> 2 | Some (Other value) -> value
  in
  { x = p.at.x; y = p.at.y; button }

let paste_payload (input : _ Input.t) transfer : View.Clipboard.paste_payload =
  match transfer with
  | Some (transfer : Input.transfer) ->
      Clipboard_data
        { plain = transfer.read Plain_text; uri_list = transfer.read Uri_list }
  | None ->
      let plain = input.clipboard.read_format Plain_text in
      let uri_list = input.clipboard.read_format Uri_list in
      if plain = None && uri_list = None then Clipboard_unavailable
      else Clipboard_data { plain; uri_list }

let cursor_modifiers { Input.alt; ctrl; meta; shift } : View.Rectangular_selection.modifiers =
  { alt; control = ctrl; meta; shift }

let cursor_key (key : Input.keyboard) : View.Rectangular_selection.key_event =
  let fallback =
    match key.key with
    | Input.Named "Alt" -> 18
    | _ -> 0
  in
  { key_code = Option.value key.legacy_code ~default:fallback; held = cursor_modifiers key.modifiers }

let add_shared_event input view ~inside_content ~target_is_content ~related_in_content event = function
  | Input.Key_down k ->
      Event.add Event.keyboard (keyboard k) event;
      Event.add Event.cursor_key_down (cursor_key k) event
  | Input.Key_up k -> Event.add Event.cursor_key_up (cursor_key k) event
  | Input.Pointer (Down, p) -> Event.add Event.pointer_down (pointer p) event
  | Input.Pointer (Move, p) ->
      Event.add Event.pointer_move (pointer p) event;
      if p.device = Mouse && inside_content () then
        Event.add Event.cursor_pointer_move (cursor_modifiers p.modifiers) event
  | Input.Pointer (Leave, p) -> Event.add Event.pointer_leave (pointer p) event
  | Input.Before_edit { action = Insert_text; text = Some text; ranges = [range]; _ } ->
      let open Codemirror_ml_state in
      let selection = View.Editor_view.state view |> Editor_state.selection |> Editor_selection.main in
      if range.from = Selection_range.from selection && range.to_ = Selection_range.to_ selection then
        Event.add Event.before_input text event
  | Input.Clipboard (Paste_request, transfer) ->
      Event.add Event.paste (paste_payload input transfer) event
  | Input.Drag (Drag_over, p, _) when inside_content () ->
      Event.add Event.drop_cursor_over (p.at.x, p.at.y) event
  | Input.Drag (Drag_leave, _, _) ->
      Event.add Event.drop_cursor_leave
        (target_is_content () || not (related_in_content ())) event
  | _ -> ()

let overlay_box (r : Geometry.rect) : Overlay.box =
  { left = r.left; right = r.right; top = r.top; bottom = r.bottom }

let geometry_box (r : Overlay.box) : Geometry.rect =
  { left = r.left; right = r.right; top = r.top; bottom = r.bottom }

let overlays (surface : (_, _) Surface.t) (geometry : _ Geometry.t) input
    ~gutter_columns ~gutter_row_height =
  let handlers = ref [] in
  let focused = ref None in
  let ops : _ Overlay.Retained.ops =
    {
      create = (function
        | Overlay.Text text -> surface.create (Surface.Text text)
        | Overlay.Element _ -> surface.create Surface.Element);
      text = (fun node text -> surface.update node (Surface.Text text));
      attributes = (fun node ~previous:_ attrs -> surface.set_attributes node attrs);
      handlers = (fun node (h : Overlay.handlers) ->
        if h.click = None && h.mouse_down = None && h.keydown = None
           && h.mouse_enter = None && h.mouse_leave = None && h.mouse_move = None
           && h.scroll = None
        then fun () -> ()
        else
          let entry = (node, h) in
          handlers := entry :: !handlers;
          fun () -> handlers := List.filter (fun current -> current != entry) !handlers);
      insert = surface.insert;
      detach = surface.detach;
      release = (fun node ->
        if Option.fold ~none:false ~some:(surface.same node) !focused then focused := None;
        surface.release node);
      focus = (fun node ->
        focused := Some node;
        input.Input.request_focus node ~prevent_scroll:true);
      reveal = (fun _ -> ());
    }
  in
  let mount slot =
    let root = surface.create Surface.Element in
    let parent = surface.root (match slot with
      | Overlay.Tooltip _ -> Surface.Tooltip
      | Overlay.Panel side -> Surface.Panel side
      | Overlay.Gutter side -> Surface.Gutter side)
    in
    surface.insert ~parent ~before:None root;
    root
  in
  let place_client node (box : Geometry.rect) =
    let box =
      match Option.bind (surface.parent node) surface.rect with
      | None -> box
      | Some parent ->
          let scale =
            Option.fold ~none:({ Geometry.x = 1.; y = 1. } : Geometry.point)
              ~some:(fun (viewport : Geometry.viewport) -> viewport.scale)
              (geometry.viewport ())
          in
          {
            Geometry.left = (box.left -. parent.left) /. scale.x;
            right = (box.right -. parent.left) /. scale.x;
            top = (box.top -. parent.top) /. scale.y;
            bottom = (box.bottom -. parent.top) /. scale.y;
          }
    in
    surface.place node (Some box)
  in
  let layout ~key slot mounted ~anchor_node =
    let root = Overlay.Retained.root mounted in
    match slot with
    | Overlay.Tooltip anchor ->
        let target =
          match Option.bind anchor_node surface.rect with
          | Some _ as target -> target
          | None -> geometry.caret_rect Geometry.Neutral anchor.pos
        in
        let placement =
          match geometry.viewport (), target,
                surface.rect root with
          | Some viewport, Some target, Some size ->
              Overlay.place_tooltip anchor ~viewport:(overlay_box viewport.visible)
                ~target:(overlay_box target) ~width:(size.right -. size.left)
                ~height:(size.bottom -. size.top)
              |> Option.map (fun (box, _) -> geometry_box box)
          | _ -> None
        in
        (match placement with Some box -> place_client root box | None -> surface.place root None);
        Option.iter (fun (viewport : Geometry.viewport) ->
            Overlay.Retained.position mounted ~space:(overlay_box viewport.visible)
              ~bounds:(fun node -> Option.map overlay_box (surface.rect node)))
          (geometry.viewport ())
    | Overlay.Panel _ -> ()
    | Overlay.Gutter _ ->
        let portable =
          List.find_opt (fun (column : Editor_gutter.column) -> column.overlay.key = key)
            !gutter_columns
        in
        Option.iter (fun (column : Editor_gutter.column) ->
               Option.iter (fun (bounds : Geometry.rect) ->
                   let width = bounds.right -. bounds.left in
                   let rtl =
                     Option.exists (fun (layout : Geometry.viewport) ->
                         layout.direction = Right_to_left) (geometry.viewport ())
                   in
                   let offset = if rtl then 1. -. column.offset -. column.width else column.offset in
                   let left = bounds.left +. (offset *. width) in
                   let right = left +. (column.width *. width) in
                   place_client root { bounds with left; right })
                 (Option.bind (surface.parent root) surface.rect))
          portable;
        Overlay.Retained.iter_anchors mounted (fun node pos ->
            match geometry.caret_rect Geometry.Neutral pos, surface.rect node with
            | Some caret, Some current ->
                let bottom =
                  if Option.is_some portable then
                    max caret.bottom (caret.top +. gutter_row_height pos)
                  else caret.bottom
                in
                place_client node { current with top = caret.top; bottom }
            | _ -> ())
  in
  let mounts = Overlay.Mounts.create_keyed ops ~mount ~layout in
  let roots =
    List.map surface.root
      [ Surface.Tooltip; Panel `Top; Panel `Bottom; Gutter `Before; Gutter `After ]
  in
  let rec inside_overlay node =
    List.exists (surface.same node) roots
    || Option.exists inside_overlay (surface.parent node)
  in
  let dispatch (delivery : _ Input.delivery) =
    let rec visit event node =
      let handled =
        match List.find_opt (fun (target, _) -> surface.same target node) !handlers with
        | None -> false
        | Some (_, (h : Overlay.handlers)) ->
            let consume = Option.fold ~none:false ~some:(fun run -> run ()) in
            match event with
            | Input.Key_down key ->
                Option.fold ~none:false ~some:(fun run -> run (keyboard key)) h.keydown
            | Pointer (Down, _) -> consume h.mouse_down
            | Pointer (Up, _) -> consume h.click
            | Pointer (Enter, _) -> Option.iter (fun f -> f ()) h.mouse_enter; false
            | Pointer (Leave, _) -> Option.iter (fun f -> f ()) h.mouse_leave; false
            | Pointer (Move, _) -> Option.iter (fun f -> f ()) h.mouse_move; false
            | Scrolled -> Option.iter (fun f -> f ()) h.scroll; false
            | _ -> false
      in
      handled || Option.fold ~none:false ~some:(visit event) (surface.parent node)
    in
    (match delivery.event with
    | Focus_changed { content_focused = true; _ }
    | Focus_changed { window_focused = false; _ } -> focused := None
    | Focus_changed _ ->
        focused :=
          Option.bind delivery.target (fun node ->
              if inside_overlay node then Some node else None)
    | _ -> ());
    not delivery.default_prevented &&
    Option.fold ~none:false ~some:(visit delivery.event) delivery.target
  in
  let bounds ~id = Option.bind (Overlay.Mounts.by_id mounts id) surface.rect |> Option.map rect in
  (Overlay.Mounts.update mounts, dispatch, (fun () -> Option.is_some !focused), bounds,
   fun () -> Overlay.Mounts.clear mounts)

let bind_with_input ?on_unhandled ?editor_node ?tooltip_keys:keys ?(keyboard_platform = Keymap.Other) ?compare_text
    ?(measure_blocks = fun _ -> []) ?covered ?scroll_into_view
    ?(widget_target = fun _ -> None)
    ?(destroy = fun () -> ()) (native : (_, _) Host.t) ~render =
  let { Host.clock; geometry; input; surface } = native in
  let content = surface.root Surface.Content in
  let gutter_columns = ref [] in
  let view_ref = ref None in
  let gutter_row_height pos =
    Option.fold !view_ref ~none:0. ~some:(fun view ->
        let block = E.line_block_at view pos in
        match block.content with
        | Composite parts ->
            List.find_map (fun (part : View.Heightmap.block_info) ->
                match part.content with Text _ when part.from = pos -> Some part.height
                | _ -> None) parts
            |> Option.value ~default:0.
        | _ -> block.height)
  in
  let render_overlays, overlay_event, has_overlay_focus, overlay_rect, destroy_overlays =
    overlays surface geometry input ~gutter_columns ~gutter_row_height
  in
  let drop_root () = surface.root (Surface.Layer `Above) in
  let drop_cursor = ref None in
  let measure_drop_cursor (caret : Core.rect) : Core.rect =
    let viewport = geometry.viewport () in
    let parent = surface.rect (drop_root ()) in
    let clip = Option.map (fun (vp : Geometry.viewport) -> vp.visible) viewport in
    let parent = Option.value parent ~default:(Option.value clip ~default:{ left = 0.; top = 0.; right = 0.; bottom = 0. }) in
    let scale = Option.fold ~none:{ Geometry.x = 1.; y = 1. }
        ~some:(fun (vp : Geometry.viewport) -> vp.scale) viewport in
    let left = (caret.left -. parent.left) /. scale.x in
    let top = (caret.top -. parent.top) /. scale.y in
    { left; right = left; top; bottom = top +. ((caret.bottom -. caret.top) /. scale.y) }
  in
  let draw_drop_cursor = function
    | None ->
        Option.iter
          (fun marker ->
            surface.detach marker;
            surface.release marker)
          !drop_cursor;
        drop_cursor := None
    | Some position ->
        let marker =
          match !drop_cursor with
          | Some marker -> marker
          | None ->
              let marker = surface.create Surface.Element in
              surface.set_attributes marker
                [ ("class", "cm-dropCursor"); ("style", "background-color: black; pointer-events: none") ];
              surface.insert ~parent:(drop_root ()) ~before:None marker;
              drop_cursor := Some marker;
              marker
        in
        let bounds : Geometry.rect =
          match position with
          | Core.Hidden -> { left = -100000.; right = -100000.; top = 0.; bottom = 0. }
          | Core.At { left; top; bottom; _ } ->
              { left = left -. 0.6; right = left +. 0.6; top; bottom }
        in
        surface.place marker (Some bounds)
  in
  let tooltip_surface, tooltip_target =
    Tooltip_host.make
      (match keys with Some keys -> keys | None -> tooltip_keys ())
      native
  in
  let listens_for_hover = ref false in
  let listens_for_widget_click = ref false in
  let subscription = ref None in
  let disposed = ref false in
  let overlays = ref [] in
  let render_with_gutters () =
    render_overlays (List.map (fun (column : Editor_gutter.column) -> column.overlay)
                       !gutter_columns @ !overlays)
  in
  let update_gutters view =
    let next = Editor_gutter.columns view in
    if next = [] && !gutter_columns = [] then false
    else (
      gutter_columns := next;
      render_with_gutters ())
  in
  let scroller () = List.nth_opt (geometry.scroll_targets ()) 0 in
  let captured_pointer = ref None and pointer_timer = ref None in
  let platform = if keyboard_platform = Keymap.Mac then Pointer.Mac else Other in
  let pointer_layout view : Pointer.layout =
    {
      hit_test =
        (fun ({ Pointer.x; y } : Pointer.point) ->
          Option.map
            (fun ({ Core.pos; assoc } : Core.hit) ->
              {
                Pointer.offset = pos;
                assoc = (if assoc < 0 then Before else if assoc > 0 then After else Neutral);
              })
            (E.pos_and_side_at_coords ~precise:false view { x; y }));
      line_bounds = (fun _ -> None);
      scroll_bounds =
        Option.map
          (fun (target : _ Geometry.scroll_target) ->
            let { Geometry.left; top; right; bottom } = target.bounds in
            { Pointer.left; top; right; bottom })
          (scroller ());
    }
  in
  let stop_pointer () =
    Option.iter (fun stop -> stop ()) !pointer_timer;
    pointer_timer := None;
    let captured = !captured_pointer in
    captured_pointer := None;
    Option.iter input.release_pointer captured
  in
  let run_pointer ?alt view event =
    E.run_pointer ?alt view ~platform ~layout:(pointer_layout view) event
  in
  let rec schedule_pointer_scroll view =
    let { Pointer.dx; dy } = E.pointer_scroll view in
    if not (E.pointer_active view) then stop_pointer ()
    else if dx = 0. && dy = 0. then (
      Option.iter (fun stop -> stop ()) !pointer_timer;
      pointer_timer := None)
    else if Option.is_none !pointer_timer then
      pointer_timer :=
        Some
          (clock.set_timeout ~delay_ms:(float_of_int Pointer.scroll_interval_ms)
             (fun () ->
               pointer_timer := None;
               Option.iter (fun (target : _ Geometry.scroll_target) ->
                   let { Pointer.dx; dy } = E.pointer_scroll view in
                   let moved =
                     target.scroll_by
                       {
                         x = (if target.scroll_x then dx /. target.scale.x else 0.);
                         y = (if target.scroll_y then dy /. target.scale.y else 0.);
                       }
                   in
                   if moved.x <> 0. || moved.y <> 0. then (
                     E.request_measure view;
                     ignore (run_pointer view Pointer.Scrolled);
                     schedule_pointer_scroll view))
                 (scroller ())))
  in
  let handle_pointer view (delivery : _ Input.delivery) =
    let content_target () =
      Option.fold ~none:true ~some:(Tooltip_host.contains surface content)
        delivery.target
    in
    match delivery.event with
    | Input.Pointer (Down, p)
      when p.device = Mouse && p.button = Some Primary && p.modifiers.alt
           && E.rectangular_selection_enabled view && content_target () ->
        stop_pointer ();
        let at = { Pointer.x = p.at.x; y = p.at.y } in
        let range = Codemirror_ml_state.Editor_state.selection (E.state view)
                    |> Codemirror_ml_state.Editor_selection.main in
        let inside_primary_selection =
          E.pos_at_coords view (point p.at)
          |> Option.map (fun pos -> pos > Range.from range && pos < Range.to_ range)
        in
        let { Input.shift; meta; ctrl; _ } = p.modifiers in
        let prevent =
          run_pointer ~alt:true view
            (Mouse_down
               {
                 at;
                 time_ms = delivery.time_ms;
                 button = Primary;
                 click = (if p.click_count <= 1 then Single else if p.click_count = 2 then Double else Line);
                 modifiers = { shift; meta; ctrl };
                 inside_primary_selection;
                 adds_range_override = None;
               })
        in
        if E.pointer_active view then (
          captured_pointer := Some p.pointer_id;
          ignore (input.capture_pointer content p.pointer_id));
        prevent
    | Input.Pointer (phase, p) when !captured_pointer = Some p.pointer_id ->
        let event =
          match phase with
          | Move ->
              Some (Pointer.Mouse_move { at = { x = p.at.x; y = p.at.y }; any_button_down = p.buttons <> [] })
          | Up -> Some Pointer.Mouse_up
          | Cancel | Capture_lost -> Some Pointer.Cancel
          | _ -> None
        in
        let prevent = Option.fold ~none:false ~some:(run_pointer view) event in
        schedule_pointer_scroll view;
        prevent
    | Input.Drag (Drag_start, _, _) when Option.is_some !captured_pointer ->
        run_pointer view Pointer.Host_drag_started
    | Input.Drag ((Drag_end | Drop), _, _)
    | Input.Focus_changed { window_focused = false; _ }
      when Option.is_some !captured_pointer ->
        ignore (run_pointer view Pointer.Cancel);
        stop_pointer ();
        false
    | _ -> false
  in
  let has_focus () =
    let status = input.focus () in
    status.content_focused && status.window_focused
  in
  let read_layout () =
    Option.map
      (fun (layout : Geometry.viewport) ->
        let line_height, char_width, text_height =
          match geometry.font_metrics content with
          | None -> (14., 7., 14.)
          | Some metrics ->
              ( metrics.line_height,
                metrics.average_char_width,
                metrics.text_height )
        in
        let bounds, scroll_offset, scrolled_to_bottom =
          match scroller () with
          | None -> (layout.visible, 0., false)
          | Some target ->
              let offset = (target.offset ()).y in
              ( target.bounds,
                offset,
                target.scroll_y && offset >= target.max_offset.y -. 1. )
        in
        ({
           viewport = rect layout.visible;
           document_origin = point layout.document_origin;
           scale = point layout.scale;
           content_width = layout.content_width;
           content_height = layout.content_height;
           editor_size =
             {
               x = bounds.right -. bounds.left;
               y = bounds.bottom -. bounds.top;
             };
           padding_top = layout.padding_top;
           padding_bottom = layout.padding_bottom;
           scroll_offset;
           scrolled_to_bottom;
           line_height;
           char_width;
           text_height;
           wrapping = layout.wrapping;
           direction = direction layout.direction;
         }
          : Core.layout))
      (geometry.viewport ())
  in
  let bind_input view =
    if (not !disposed) && Option.is_none !subscription then (
      view_ref := Some view;
      ignore (update_gutters view);
      subscription :=
        Some
          (input.listen (fun delivery ->
               let payload = delivery.Input.event in
               (match payload with
               | Input.Pointer (Move, pointer)
                 when !listens_for_hover && pointer.device = Mouse ->
                   let in_content =
                     match delivery.target with
                     | None -> true
                     | Some target ->
                         Tooltip_host.contains surface content target
                   in
                   ignore
                     (View.Editor_view.handle_event view
                        (Event.create Tooltip.move
                           (Tooltip.Move
                              {
                                at = point pointer.at;
                                in_content;
                                widget_pos = None;
                              })))
               | Input.Pointer ((Leave | Cancel), pointer)
                 when !listens_for_hover && pointer.device = Mouse ->
                   let toward_editor =
                     Option.exists
                       (Tooltip_host.contains surface
                          (Option.value editor_node ~default:content))
                       delivery.related_target
                   in
                   ignore
                     (View.Editor_view.handle_event view
                        (Event.create Tooltip.leave
                           (Tooltip.Leave
                              {
                                target =
                                  Option.map tooltip_target delivery.target;
                                related =
                                  Option.map tooltip_target
                                    delivery.related_target;
                                toward_editor;
                              })))
               | _ -> ());
               (match payload with
               | Input.Composition { phase = Start | Update; _ }
                 when Option.is_none on_unhandled ->
                   View.Editor_view.set_composing view true
               | Composition { phase = End | Cancel_composition; _ }
                 when Option.is_none on_unhandled ->
                   View.Editor_view.set_composing view false
               | Invalidated _ ->
                   View.Editor_view.request_measure view;
                   View.Editor_view.reposition_tooltips view
               | Scrolled -> View.Editor_view.request_measure view
               | _ -> ());
               let event =
                 Event.create ~default_prevented:delivery.default_prevented
                   (event_key (name payload))
                   payload
               in
               let inside_content () =
                 Option.fold ~none:true ~some:(Tooltip_host.contains surface content)
                   delivery.target
               and target_is_content () =
                 Option.exists (surface.same content) delivery.target
               and related_in_content () =
                 Option.exists (Tooltip_host.contains surface content) delivery.related_target
               in
               add_shared_event input view ~inside_content ~target_is_content
                 ~related_in_content event payload;
               if overlay_event delivery then
                 { Input.prevent_default = true; stop_propagation = true }
               else (
                 let handled = View.Editor_view.handle_event view event in
                 let widget_click =
                   match payload with
                   | Input.Pointer (Up, { button = Some Primary; _ })
                   | Input.Pointer (Up, { device = Touch; button = None; _ })
                     when !listens_for_widget_click
                          && not handled
                          && not (Event.propagation_stopped event) ->
                       Option.map (Event.create Event.widget_click)
                         (Option.bind delivery.target widget_target)
                   | _ -> None
                 in
                 let widget_handled =
                   Option.exists (View.Editor_view.handle_event view) widget_click
                 in
                 let prevent_default =
                   handled || widget_handled
                   || ((not delivery.default_prevented)
                       && not (Event.propagation_stopped event)
                       && not (Option.exists Event.propagation_stopped widget_click)
                       && (handle_pointer view delivery
                           || Option.fold ~none:false
                                ~some:(fun handle -> handle view payload) on_unhandled))
                 in
                 {
                   Input.prevent_default;
                   stop_propagation =
                     Event.propagation_stopped event
                     || Option.exists Event.propagation_stopped widget_click;
                 }))))
  in
  let line_top pos =
    Option.bind !view_ref (fun view ->
        Option.map
          (fun (layout : Geometry.viewport) ->
            let block = View.Editor_view.line_block_at view pos in
            block.top /. max Float.epsilon layout.scale.y)
          (geometry.viewport ()))
  in
  let scroll_into_view =
    Option.value scroll_into_view
      ~default:
        (Editor_scroll.apply ?covered native ~coords_at:geometry.caret_rect
           ~line_top)
  in
  let adjust_scroll adjustment =
    match scroller () with
    | Some target when target.scroll_y ->
        let delta =
          match adjustment with
          | `By y -> y
          | `To_bottom -> target.max_offset.y -. (target.offset ()).y
        in
        (target.scroll_by { x = 0.; y = delta }).y <> 0.
    | _ -> false
  in
  let host =
    {
      Core.inert with
      request_frame =
        (fun callback -> clock.request_frame (fun _ -> callback ()));
      set_timeout = clock.set_timeout;
      defer =
        (fun callback ->
          let (_ : Clock.cancel) = clock.set_timeout ~delay_ms:0. callback in
          ());
      now_ms = clock.now_ms;
      tooltip_surface = Some tooltip_surface;
      set_event_names =
        (fun names ->
          listens_for_hover := List.mem Tooltip.move_name names;
          listens_for_widget_click := List.mem "click" names);
      read_layout;
      measure_blocks;
      scroll_into_view;
      adjust_scroll;
      render = (fun request ->
          let changed = render request in
          Option.fold ~none:false ~some:update_gutters !view_ref || changed);
      render_overlays = (fun next -> overlays := next; render_with_gutters ());
      overlay_rect;
      compare_text;
      set_attributes =
        (fun ~editor ~content:attrs ->
          Option.iter
            (fun node -> surface.set_attributes node editor)
            editor_node;
          surface.set_attributes content attrs;
          input.set_editable
            (List.assoc_opt "contenteditable" attrs <> Some "false"));
      set_selection =
        (fun range ->
          input.set_selection
            (Some
               {
                 anchor = Range.anchor range;
                 head = Range.head range;
                 affinity = affinity (Range.assoc range);
               }));
      has_focus;
      has_overlay_focus;
      keymap_platform = keyboard_platform;
      focus = (fun () -> input.request_focus content ~prevent_scroll:true);
      hit_test =
        (fun ~precise (point : Core.point) ->
          let precision =
            if precise then Geometry.Precise else Geometry.Estimated
          in
          Option.map
            (fun (hit : Geometry.hit) ->
              { Core.pos = hit.pos; assoc = assoc hit.affinity })
            (geometry.hit_test precision { x = point.x; y = point.y }));
      caret_rect =
        (fun ~assoc pos ->
          Option.map rect (geometry.caret_rect (affinity assoc) pos));
      grapheme_rect = (fun pos -> Option.map rect (geometry.grapheme_rect pos));
      measure_drop_cursor;
      draw_drop_cursor;
      destroy =
        (fun () ->
          disposed := true;
          stop_pointer ();
          view_ref := None;
          overlays := [];
          gutter_columns := [];
          Option.iter (fun stop -> stop ()) !subscription;
          subscription := None;
          destroy_overlays ();
          draw_drop_cursor None;
          destroy ());
    }
  in
  (host, bind_input)

let bind ?editor_node ?tooltip_keys ?keyboard_platform ?compare_text ?measure_blocks ?covered ?scroll_into_view ?destroy native ~render =
  bind_with_input ?editor_node ?tooltip_keys ?keyboard_platform ?compare_text ?measure_blocks ?covered ?scroll_into_view ?destroy native
    ~render

let bind_retained ?editor_node ?tooltip_keys ?widgets ?covered ?keyboard_platform ?compare_text ?(native_text_input = false)
    ?(after_render = fun _ _ -> ()) native =
  let text_input =
    if native_text_input then Some (Editor_text_input.create ()) else None
  in
  let make_renderer () = Editor_render.create ?widgets native in
  let renderer = ref (make_renderer ()) in
  let destroy () = Editor_render.destroy !renderer in
  let render (request : Core.render) =
    if Option.is_none request.changes then (
      destroy ();
      renderer := make_renderer ());
    let changes =
      Option.map Codemirror_ml_state.Change_set.desc request.changes
    in
    let changed =
      Editor_render.update !renderer ?changes
        ~block_wrappers:request.block_wrappers ?allow_block:request.allow_block
        ~doc:(Codemirror_ml_state.Editor_state.doc request.state)
        ~ranges:(Core.tile_ranges request)
        ~decorations:(Core.tile_decorations request)
        ()
    in
    Editor_render.place_gaps !renderer ~rect_for_gap:(fun ~from ~to_ ->
        let r = request.gap_rect ~from ~to_ in
        Some
          {
            Geometry.left = r.left;
            right = r.right;
            top = r.top;
            bottom = r.bottom;
          });
    after_render request (Editor_render.tiles !renderer);
    Option.iter (fun text -> Editor_text_input.sync text native.Host.input request.state)
      text_input;
    changed
  in
  let measure_blocks (range : Core.range) =
    let rec collect prev_bottom = function
      | [] -> []
      | (block : _ Editor_render.block) :: rest ->
          let space_before =
            max 0.
              (Option.fold ~none:0.
                 ~some:(fun previous -> block.rect.top -. previous)
                 prev_bottom)
          in
          let height =
            max 0. (block.rect.bottom -. block.rect.top) +. space_before
          in
          { View.Heightmap.height; space_before }
          :: collect (Some block.rect.bottom) rest
    in
    let blocks =
      Editor_render.measure_blocks
        ~range:{ Geometry.from = range.from; to_ = range.to_ }
        !renderer
    in
    match blocks with
    | block :: _ when block.range.from = range.from -> collect None blocks
    | _ -> []
  in
  let destroy () =
    Fun.protect
      ~finally:(fun () ->
        Option.iter (fun text -> Editor_text_input.clear text native.Host.input)
          text_input)
      destroy
  in
  let on_unhandled =
    Option.map (fun text -> Editor_text_input.handle text native.Host.input)
      text_input
  in
  let widget_target node = Editor_render.widget_target !renderer node in
  bind_with_input ?on_unhandled ?editor_node ?tooltip_keys ?covered ?keyboard_platform ?compare_text
    ~measure_blocks ~widget_target ~destroy native
    ~render
