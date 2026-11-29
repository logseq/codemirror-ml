module View = Codemirror_ml_view
module Core = View.View_host
module Event = View.View_event
module Range = Codemirror_ml_state.Selection_range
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

let bind ?editor_node ?tooltip_keys:keys ?(measure_blocks = fun _ -> [])
    ?covered ?scroll_into_view ?(destroy = fun () -> ())
    (native : (_, _) Host.t) ~render =
  let { Host.clock; geometry; input; surface } = native in
  let content = surface.root Surface.Content in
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
               | Input.Composition { phase = Start | Update; _ } ->
                   View.Editor_view.set_composing view true
               | Composition { phase = End | Cancel_composition; _ } ->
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
               let prevent_default = View.Editor_view.handle_event view event in
               { Input.prevent_default; stop_propagation = false })))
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
      defer =
        (fun callback ->
          let (_ : Clock.cancel) = clock.set_timeout ~delay_ms:0. callback in
          ());
      now_ms = clock.now_ms;
      set_timeout = clock.set_timeout;
      tooltip_surface = Some tooltip_surface;
      set_event_names =
        (fun names -> listens_for_hover := List.mem Tooltip.move_name names);
      read_layout;
      measure_blocks;
      scroll_into_view;
      adjust_scroll;
      render;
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
          destroy ());
    }
  in
  (host, bind_input)

let bind_retained ?editor_node ?tooltip_keys ?widgets ?covered native =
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
      Editor_render.measure_blocks !renderer
      |> List.filter (fun (block : _ Editor_render.block) ->
          block.range.from >= range.from && block.range.to_ <= range.to_)
    in
    match blocks with
    | block :: _ when block.range.from = range.from -> collect None blocks
    | _ -> []
  in
  bind ?editor_node ?tooltip_keys ~measure_blocks ?covered ~destroy native
    ~render
