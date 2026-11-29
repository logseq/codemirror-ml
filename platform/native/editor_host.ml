module View = Codemirror_ml_view
module Core = View.View_host
module Event = View.View_event
module Range = Codemirror_ml_state.Selection_range
module Overlay = View.Overlay
module Keymap = View.Keymap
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
  | Text_edit _ -> "input"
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

let add_shared_event input view event = function
  | Input.Key_down k -> Event.add Event.keyboard (keyboard k) event
  | Input.Pointer (Down, p) -> Event.add Event.pointer_down (pointer p) event
  | Input.Pointer (Move, p) -> Event.add Event.pointer_move (pointer p) event
  | Input.Pointer (Leave, p) -> Event.add Event.pointer_leave (pointer p) event
  | Input.Before_edit { action = Insert_text; text = Some text; ranges = [range]; _ } ->
      let open Codemirror_ml_state in
      let selection = View.Editor_view.state view |> Editor_state.selection |> Editor_selection.main in
      if range.from = Selection_range.from selection && range.to_ = Selection_range.to_ selection then
        Event.add Event.before_input text event
  | Input.Clipboard (Paste_request, transfer) ->
      Event.add Event.paste (paste_payload input transfer) event
  | _ -> ()

let overlay_box (r : Geometry.rect) : Overlay.box =
  { left = r.left; right = r.right; top = r.top; bottom = r.bottom }

let geometry_box (r : Overlay.box) : Geometry.rect =
  { left = r.left; right = r.right; top = r.top; bottom = r.bottom }

let overlays (surface : (_, _) Surface.t) (geometry : _ Geometry.t) input =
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
  let layout slot mounted ~anchor_node =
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
        Overlay.Retained.iter_anchors mounted (fun node pos ->
            match geometry.caret_rect Geometry.Neutral pos, surface.rect node with
            | Some caret, Some current ->
                place_client node { current with top = caret.top; bottom = caret.bottom }
            | _ -> ())
  in
  let mounts = Overlay.Mounts.create ops ~mount ~layout in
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
    ?(destroy = fun () -> ()) (native : (_, _) Host.t) ~render =
  let { Host.clock; geometry; input; surface } = native in
  let content = surface.root Surface.Content in
  let render_overlays, overlay_event, has_overlay_focus, overlay_rect, destroy_overlays =
    overlays surface geometry input
  in
  let tooltip_surface, tooltip_target =
    Tooltip_host.make
      (match keys with Some keys -> keys | None -> tooltip_keys ())
      native
  in
  let listens_for_hover = ref false in
  let subscription = ref None in
  let disposed = ref false in
  let view_ref = ref None in
  let scroller () = List.nth_opt (geometry.scroll_targets ()) 0 in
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
               add_shared_event input view event payload;
               if overlay_event delivery then
                 { Input.prevent_default = true; stop_propagation = true }
               else
                 let prevent_default =
                   View.Editor_view.handle_event view event
                   || ((not delivery.default_prevented)
                       && not (Event.propagation_stopped event)
                       && Option.fold ~none:false
                            ~some:(fun handle -> handle view payload) on_unhandled)
                 in
                 { Input.prevent_default; stop_propagation = Event.propagation_stopped event })))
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
        (fun names -> listens_for_hover := List.mem Tooltip.move_name names);
      read_layout;
      measure_blocks;
      scroll_into_view;
      adjust_scroll;
      render;
      render_overlays;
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
      destroy =
        (fun () ->
          disposed := true;
          view_ref := None;
          Option.iter (fun stop -> stop ()) !subscription;
          subscription := None;
          destroy_overlays ();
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
  bind_with_input ?on_unhandled ?editor_node ?tooltip_keys ?covered ?keyboard_platform ?compare_text
    ~measure_blocks ~destroy native
    ~render
