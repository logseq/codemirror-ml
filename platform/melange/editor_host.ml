module View = Codemirror_ml_view
module Core = View.View_host
module Event = View.View_event
module E = View.Editor_view
module State = Codemirror_ml_state
module Range = State.Selection_range
module Tooltip = Core.Tooltip_surface

let tooltip_content = Tooltip_host.content
let tooltip_parent = Tooltip_host.parent

type event =
  | Plain of [ `Plain ] Input.event
  | Keyboard of [ `Keyboard ] Input.event
  | Mouse of [ `Mouse ] Input.event
  | Touch of [ `Touch ] Input.event
  | Text_input of [ `Text_input ] Input.event
  | Composition of [ `Composition ] Input.event
  | Clipboard of [ `Clipboard ] Input.event
  | Drag of [ `Drag ] Input.event

let keys : (string, event Event.key) Hashtbl.t = Hashtbl.create 24

let event_key name =
  match Hashtbl.find_opt keys name with
  | Some key -> key
  | None ->
      let key = Event.define name in
      Hashtbl.add keys name key;
      key

external now_ms : unit -> float = "now" [@@mel.scope "Date"]

external request_frame : Dom.window -> (float -> unit) -> int
  = "requestAnimationFrame"
[@@mel.send]

external cancel_frame : Dom.window -> int -> unit = "cancelAnimationFrame"
[@@mel.send]

external defer : (unit -> unit) -> unit = "queueMicrotask"

external set_timeout : Dom.window -> (unit -> unit) -> float -> int
  = "setTimeout"
[@@mel.send]

external clear_timeout : Dom.window -> int -> unit = "clearTimeout" [@@mel.send]
external inner_width : Dom.window -> float = "innerWidth" [@@mel.get]
external inner_height : Dom.window -> float = "innerHeight" [@@mel.get]
external offset_width : Dom.element -> float = "offsetWidth" [@@mel.get]
external offset_height : Dom.element -> float = "offsetHeight" [@@mel.get]
external client_width : Dom.element -> float = "clientWidth" [@@mel.get]
external client_height : Dom.element -> float = "clientHeight" [@@mel.get]
external client_left : Dom.element -> float = "clientLeft" [@@mel.get]
external client_top : Dom.element -> float = "clientTop" [@@mel.get]
external scroll_height : Dom.element -> float = "scrollHeight" [@@mel.get]
external scroll_width : Dom.element -> float = "scrollWidth" [@@mel.get]

external offset_parent : Dom.element -> Dom.element option = "offsetParent"
[@@mel.get] [@@mel.return null_to_opt]

external is_connected : Dom.node -> bool = "isConnected" [@@mel.get]

type token_list

external class_list : Dom.element -> token_list = "classList" [@@mel.get]
external add_class : token_list -> string -> unit = "add" [@@mel.send]

type style

external computed_style : Dom.window -> Dom.element -> style
  = "getComputedStyle"
[@@mel.send]

external property : style -> string -> string = "getPropertyValue" [@@mel.send]

let px value fallback =
  let length = String.length value in
  if length > 2 && String.sub value (length - 2) 2 = "px" then
    match float_of_string_opt (String.sub value 0 (length - 2)) with
    | Some value when Float.is_finite value -> value
    | _ -> fallback
  else fallback

let view_rect box : Core.rect =
  {
    left = Geometry.left box;
    top = Geometry.top box;
    right = Geometry.right box;
    bottom = Geometry.bottom box;
  }

let ratio measured offset =
  if measured > 0. && offset > 0. then measured /. offset else 1.

let client_box element : Core.rect =
  let box = view_rect (Geometry.element_box element) in
  let sx = ratio (box.right -. box.left) (offset_width element)
  and sy = ratio (box.bottom -. box.top) (offset_height element) in
  let left = box.left +. (client_left element *. sx)
  and top = box.top +. (client_top element *. sy) in
  {
    left;
    top;
    right = left +. (client_width element *. sx);
    bottom = top +. (client_height element *. sy);
  }

(* Adapted from visiblePixelRange in @codemirror/view src/viewstate.ts.
   MIT, Marijn Haverbeke and contributors. *)
let visible_box window document scroller =
  let scroll = client_box scroller in
  let viewport : Core.rect =
    {
      left = max 0. scroll.left;
      right = min (inner_width window) scroll.right;
      top = max 0. scroll.top;
      bottom = min (inner_height window) scroll.bottom;
    }
  in
  let body = Option.map Dom.node_of_element (Dom.body document) in
  let rec clip (bounds : Core.rect) = function
    | None -> bounds
    | Some node when Option.exists (Dom.same_node node) body -> bounds
    | Some node -> (
        match Dom.as_element node with
        | None -> clip bounds (Dom.composed_parent node)
        | Some element ->
            let style = computed_style window element in
            let bounds : Core.rect =
              if
                property style "overflow" <> "visible"
                && (scroll_height element > client_height element
                   || scroll_width element > client_width element)
              then
                let ancestor = client_box element in
                {
                  left = max bounds.left ancestor.left;
                  right = min bounds.right ancestor.right;
                  top = max bounds.top ancestor.top;
                  bottom = min bounds.bottom ancestor.bottom;
                }
              else bounds
            in
            let parent =
              match property style "position" with
              | "absolute" | "fixed" ->
                  Option.map Dom.node_of_element (offset_parent element)
              | _ -> Dom.composed_parent node
            in
            clip bounds parent)
  in
  clip viewport (Dom.composed_parent (Dom.node_of_element scroller))

let sync_attributes element previous next =
  List.iter
    (fun (name, _) ->
      if not (List.mem_assoc name next) then Dom.remove_attribute element name)
    previous;
  List.iter
    (fun (name, value) ->
      if List.assoc_opt name previous <> Some value then
        Dom.set_attribute element name (Utf16.decode_utf8 value))
    next

let same_point (a : Dom.point) (b : Dom.point) =
  a.offset = b.offset && Dom.same_node a.node b.node

let bind ~root ~editor ~scroller ~content ?(measure_blocks = fun _ -> [])
    ?(position = fun ~assoc:_ _ -> None) ?pos_from_dom
    ?(hit_test = fun ~precise:_ _ -> None) ?caret_rect
    ?(grapheme_rect = fun _ -> None) ?(line_direction = fun _ -> None) ?line_at
    ?(hover_widget_at = fun _ -> None) ?covered ?scroll_into_view
    ?(destroy = fun () -> ()) ~render () =
  let document = Dom.document_of_root root in
  let window = Dom.window document in
  let scratch = lazy (Geometry.scratch document) in
  let node = Dom.node_of_element content in
  let content_target = Dom.target_of_node node in
  let editor_target = Dom.target_of_node (Dom.node_of_element editor) in
  let view = ref None in
  let tooltip_surface, tooltip_target, sync_tooltip_theme =
    Tooltip_host.make ~root ~editor ~scroller
      ~covered:(Option.value covered ~default:(fun () -> []))
      ~theme_classes:(fun () ->
        Option.fold ~none:"" ~some:E.theme_classes !view)
  in
  let event_target name =
    if name = "scroll" then Dom.target_of_node (Dom.node_of_element scroller)
    else content_target
  in
  let editor_attrs = ref [] and content_attrs = ref [] in
  let subscriptions = Hashtbl.create 12 in
  let disposed = ref false in
  let names = ref [] in
  let has_focus () =
    Dom.has_focus document
    &&
    match Dom.active_element root with
    | Some active -> Dom.same_node node (Dom.node_of_element active)
    | None -> false
  in
  let deliver name wrap raw =
    match !view with
    | None -> ()
    | Some view ->
        (match name with
        | "compositionstart" | "compositionupdate" -> E.set_composing view true
        | "compositionend" -> E.set_composing view false
        | _ -> ());
        let event =
          Event.create
            ~default_prevented:(Input.default_prevented raw)
            (event_key name) (wrap raw)
        in
        if E.handle_event view event then Input.prevent_default raw
  in
  let subscribe name =
    let target = event_target name in
    let on event wrap = Input.listen target event (deliver name wrap) in
    match name with
    | name when name = Tooltip.move_name ->
        Input.listen editor_target Input.mousemove (fun event ->
            let mouse = Input.mouse event in
            let target = Option.bind (Input.target event) Dom.node_of_target in
            Option.iter
              (fun view ->
                ignore
                  (E.handle_event view
                     (Event.create Tooltip.move
                        (Tooltip.Move
                           {
                             at = { x = mouse.x; y = mouse.y };
                             in_content =
                               Option.exists (Dom.contains node) target;
                             widget_pos = Option.bind target hover_widget_at;
                           }))))
              !view)
    | name when name = Tooltip.leave_name ->
        Input.listen editor_target Input.mouseleave (fun event ->
            let related =
              Option.bind (Input.related_target event) Dom.node_of_target
            in
            Option.iter
              (fun view ->
                ignore
                  (E.handle_event view
                     (Event.create Tooltip.leave
                        (Tooltip.Leave
                           {
                             target = None;
                             related = Option.map tooltip_target related;
                             toward_editor = false;
                           }))))
              !view)
    | "keydown" -> on Input.keydown (fun event -> Keyboard event)
    | "keyup" -> on Input.keyup (fun event -> Keyboard event)
    | "mousedown" -> on Input.mousedown (fun event -> Mouse event)
    | "mousemove" -> on Input.mousemove (fun event -> Mouse event)
    | "mouseup" -> on Input.mouseup (fun event -> Mouse event)
    | "touchstart" -> on Input.touchstart (fun event -> Touch event)
    | "touchmove" -> on Input.touchmove (fun event -> Touch event)
    | "touchend" -> on Input.touchend (fun event -> Touch event)
    | "touchcancel" -> on Input.touchcancel (fun event -> Touch event)
    | "beforeinput" -> on Input.beforeinput (fun event -> Text_input event)
    | "input" -> on Input.input (fun event -> Text_input event)
    | "compositionstart" ->
        on Input.compositionstart (fun event -> Composition event)
    | "compositionupdate" ->
        on Input.compositionupdate (fun event -> Composition event)
    | "compositionend" ->
        on Input.compositionend (fun event -> Composition event)
    | "copy" -> on Input.copy (fun event -> Clipboard event)
    | "cut" -> on Input.cut (fun event -> Clipboard event)
    | "paste" -> on Input.paste (fun event -> Clipboard event)
    | "dragstart" -> on Input.dragstart (fun event -> Drag event)
    | "dragend" -> on Input.dragend (fun event -> Drag event)
    | "dragover" -> on Input.dragover (fun event -> Drag event)
    | "dragleave" -> on Input.dragleave (fun event -> Drag event)
    | "drop" -> on Input.drop (fun event -> Drag event)
    | _ -> on (Input.plain name) (fun event -> Plain event)
  in
  let set_event_names requested =
    let requested =
      List.sort_uniq String.compare
        ("compositionstart" :: "compositionupdate" :: "compositionend"
       :: requested)
    in
    names := requested;
    if Option.is_some !view then (
      Hashtbl.filter_map_inplace
        (fun name subscription ->
          if List.mem name requested then Some subscription
          else (
            Input.remove subscription;
            None))
        subscriptions;
      List.iter
        (fun name ->
          if not (Hashtbl.mem subscriptions name) then
            Hashtbl.add subscriptions name (subscribe name))
        requested)
  in
  let resize =
    Option.map
      (fun window ->
        Input.listen (Dom.target_of_window window) Input.resize (fun _ ->
            Option.iter
              (fun view ->
                E.request_measure view;
                E.reposition_tooltips view)
              !view))
      window
  in
  let disconnect_layout =
    Option.map
      (fun window ->
        Layout_observer.observe ~window ~scroller ~content (fun () ->
            Option.iter E.request_measure !view))
      window
  in
  let read_layout () =
    match (window, Dom.parent node) with
    | Some window, Some _ when is_connected node ->
        let content_box = view_rect (Geometry.element_box content) in
        let sx =
          ratio (content_box.right -. content_box.left) (offset_width content)
        in
        let sy =
          ratio (content_box.bottom -. content_box.top) (offset_height content)
        in
        let viewport = visible_box window document scroller in
        let css = computed_style window content in
        let padding name = px (property css name) 0. in
        let font_size = px (property css "font-size") 14. in
        let line_height = px (property css "line-height") (max 14. font_size) in
        let direction =
          if property css "direction" = "rtl" then Core.Right_to_left
          else Left_to_right
        in
        let white_space = property css "white-space" in
        let padding_top = padding "padding-top"
        and padding_bottom = padding "padding-bottom" in
        let scroll_offset = Dom.scroll_top scroller in
        let max_scroll_y = scroll_height scroller -. client_height scroller in
        Some
          ({
             viewport;
             document_origin =
               {
                 x = content_box.left +. (padding "padding-left" *. sx);
                 y = content_box.top +. (padding "padding-top" *. sy);
               };
             scale = { x = sx; y = sy };
             content_width =
               max 0.
                 (client_width content -. padding "padding-left"
                -. padding "padding-right");
             content_height =
               max 0. (client_height content -. padding_top -. padding_bottom);
             editor_size =
               { x = client_width scroller; y = client_height scroller };
             padding_top;
             padding_bottom;
             scroll_offset;
             scrolled_to_bottom =
               max_scroll_y > 1. && scroll_offset >= max_scroll_y -. 1.;
             line_height;
             char_width = max 1. (font_size *. 0.5);
             text_height = font_size;
             wrapping = white_space <> "pre" && white_space <> "nowrap";
             direction;
           }
            : Core.layout)
    | _ -> None
  in
  let last_written_selection = ref None in
  let set_selection range =
    match Selection.get root with
    | None -> ()
    | Some selection ->
        let old_points = Selection.read selection in
        if
          has_focus () || Option.exists (Selection.is_inside content) old_points
        then
          let head = Range.head range and anchor = Range.anchor range in
          Option.iter
            (fun focus ->
              let anchor_point =
                if anchor = head then Some focus
                else position ~assoc:(if anchor < head then 1 else -1) anchor
              in
              Option.iter
                (fun anchor_point ->
                  let already_selected (old : Selection.snapshot) =
                    same_point old.anchor anchor_point
                    && same_point old.focus focus
                  in
                  let points =
                    if Option.exists already_selected old_points then old_points
                    else (
                      Selection.set selection ~anchor:anchor_point ~focus
                        ~direction:
                          (if anchor <= head then Forward else Backward);
                      Selection.read selection)
                  in
                  last_written_selection :=
                    Option.map (fun points -> (range, points)) points)
                anchor_point)
            (position ~assoc:(Range.assoc range) head)
  in
  let selection_changes =
    Option.map
      (fun pos_from_dom ->
        let read view =
          let state = E.state view in
          let main =
            State.Editor_selection.main (State.Editor_state.selection state)
          in
          let owned selection =
            Selection.is_inside content selection
            && ((not (State.Editor_state.facet state E.editable))
               || has_focus ())
          in
          match Option.bind (Selection.get root) Selection.read with
          | Some selection when (not (E.composing view)) && owned selection -> (
              let endpoint point field previous =
                (* Several document positions can share a DOM endpoint at a
                   replacement. Keep the logical endpoint if it did not move. *)
                match !last_written_selection with
                | Some (range, points)
                  when Range.equal main range ()
                       && same_point (field points) point ->
                    Some (previous range)
                | _ -> pos_from_dom point
              in
              let anchor =
                endpoint selection.anchor
                  (fun s -> s.Selection.anchor)
                  Range.anchor
              and focus =
                endpoint selection.focus (fun s -> s.Selection.focus) Range.head
              in
              match (anchor, focus) with
              | Some anchor, Some head
                when anchor <> Range.anchor main || head <> Range.head main ->
                  let selection = State.Editor_selection.single ~head anchor in
                  ignore
                    (E.dispatch_specs view
                       [
                         State.Transaction.spec ~selection ~user_event:"select"
                           ();
                       ])
              | _ -> ())
          | _ -> ()
        in
        let target = Dom.target_of_node (Dom.node_of_document document) in
        Input.listen target (Input.plain "selectionchange") (fun _ ->
            Option.iter read !view))
      pos_from_dom
  in
  let text_box point from to_ =
    match Dom.as_text point.Dom.node with
    | Some text ->
        Some
          (view_rect (Geometry.text_box (Lazy.force scratch) text ~from ~to_))
    | None -> None
  in
  let caret_rect =
    Option.value caret_rect ~default:(fun ~assoc offset ->
        Option.bind (position ~assoc offset) (fun point ->
            text_box point point.offset point.offset))
  in
  let line_top pos =
    Option.bind !view (fun view ->
        Option.map
          (fun (layout : Core.layout) ->
            let block = E.line_block_at view pos in
            block.top /. max Float.epsilon layout.scale.y)
          (read_layout ()))
  in
  let scroll_into_view =
    Option.value scroll_into_view ~default:(fun target ->
        Editor_scroll.apply ?covered ?line_at ~scroller
          ~coords_at:(fun side pos ->
            Option.map
              (fun (box : Core.rect) ->
                Geometry.rect ~x:box.left ~y:box.top
                  ~width:(box.right -. box.left) ~height:(box.bottom -. box.top))
              (caret_rect
                 ~assoc:(match side with Before -> -1 | After -> 1)
                 pos))
          ~line_top target)
  in
  let adjust_scroll correction =
    let before = Dom.scroll_top scroller in
    let after =
      match correction with
      | `By delta -> before +. delta
      | `To_bottom -> scroll_height scroller -. client_height scroller
    in
    Dom.set_scroll_top scroller after;
    Dom.scroll_top scroller <> before
  in
  let host =
    {
      Core.request_frame =
        (fun callback ->
          match window with
          | None -> fun () -> ()
          | Some window ->
              let id = request_frame window (fun _ -> callback ()) in
              fun () -> cancel_frame window id);
      defer;
      now_ms;
      set_timeout =
        (fun ~delay_ms callback ->
          match window with
          | None -> fun () -> ()
          | Some window ->
              let id = set_timeout window callback delay_ms in
              fun () -> clear_timeout window id);
      tooltip_surface = Some tooltip_surface;
      read_layout;
      measure_blocks;
      render;
      set_attributes =
        (fun ~editor:outer ~content:inner ->
          sync_attributes editor !editor_attrs outer;
          sync_attributes content !content_attrs inner;
          sync_tooltip_theme ();
          editor_attrs := outer;
          content_attrs := inner);
      set_selection;
      set_event_names;
      has_focus;
      focus = (fun () -> Dom.focus ~prevent_scroll:true content);
      hit_test;
      caret_rect;
      grapheme_rect;
      line_direction;
      scroll_into_view;
      adjust_scroll;
      destroy =
        (fun () ->
          disposed := true;
          view := None;
          last_written_selection := None;
          Option.iter Input.remove resize;
          Option.iter Input.remove selection_changes;
          Option.iter (fun disconnect -> disconnect ()) disconnect_layout;
          Hashtbl.iter
            (fun _ subscription -> Input.remove subscription)
            subscriptions;
          Hashtbl.clear subscriptions;
          destroy ());
    }
  in
  let bind_view editor =
    if (not !disposed) && Option.is_none !view then (
      view := Some editor;
      sync_tooltip_theme ();
      set_event_names !names)
  in
  (host, bind_view)

(* The content and scroller rules are adapted from upstream view/src/theme.ts
   6.44.2, MIT, Marijn Haverbeke and contributors. *)
let base_style =
  let rule selector declarations =
    ( selector,
      Some
        (List.map
           (fun (property, value) -> (property, Style_mod.Value value))
           declarations) )
  in
  lazy
    (Result.get_ok
       (Style_mod.create
          [
            rule ".cm-editor"
              [
                ("position", "relative !important");
                ("box-sizing", "border-box");
                ("display", "flex !important");
                ("flex-direction", "column");
              ];
            rule ".cm-editor.cm-focused" [ ("outline", "1px dotted #212121") ];
            rule ".cm-editor > .cm-scroller"
              [
                ("display", "flex !important");
                ("align-items", "flex-start !important");
                ("font-family", "monospace");
                ("line-height", "1.4");
                ("height", "100%");
                ("overflow-x", "auto");
                ("position", "relative");
                ("z-index", "0");
                ("overflow-anchor", "none");
              ];
            rule ".cm-scroller > .cm-content"
              [
                ("margin", "0");
                ("flex-grow", "2");
                ("flex-shrink", "0");
                ("display", "block");
                ("white-space", "pre");
                ("word-wrap", "normal");
                ("box-sizing", "border-box");
                ("min-height", "100%");
                ("padding", "4px 0");
                ("outline", "none");
              ];
            rule ".cm-scroller > .cm-lineWrapping"
              [
                ("white-space", "break-spaces");
                ("word-break", "break-word");
                ("overflow-wrap", "anywhere");
                ("flex-shrink", "1");
              ];
            rule ".cm-content .cm-line"
              [ ("display", "block"); ("padding", "0 2px 0 6px") ];
            rule ".cm-panels"
              [
                ("box-sizing", "border-box");
                ("position", "sticky");
                ("left", "0");
                ("right", "0");
                ("z-index", "300");
              ];
            rule ".cm-panels-top" [ ("top", "0") ];
            rule ".cm-panels-bottom" [ ("bottom", "0") ];
            rule ".cm-content .cm-widgetBuffer"
              [
                ("vertical-align", "text-top");
                ("height", "1em");
                ("width", "0");
                ("display", "inline");
              ];
            rule ".cm-tooltip"
              [
                ("z-index", "500");
                ("box-sizing", "border-box");
                ("border", "1px solid #bbb");
                ("background-color", "#f5f5f5");
              ];
            rule ".cm-tooltip-section:not(:first-child)"
              [ ("border-top", "1px solid #bbb") ];
            rule ".cm-tooltip-arrow"
              [
                ("position", "absolute");
                ("width", "14px");
                ("height", "7px");
                ("overflow", "hidden");
                ("z-index", "-1");
              ];
            rule ".cm-tooltip-arrow::before,.cm-tooltip-arrow::after"
              [
                ("content", "''");
                ("position", "absolute");
                ("width", "0");
                ("height", "0");
                ("border-left", "7px solid transparent");
                ("border-right", "7px solid transparent");
              ];
            rule ".cm-tooltip-above .cm-tooltip-arrow" [ ("bottom", "-7px") ];
            rule ".cm-tooltip-below .cm-tooltip-arrow" [ ("top", "-7px") ];
            rule ".cm-tooltip-above .cm-tooltip-arrow::before"
              [ ("border-top", "7px solid #bbb") ];
            rule ".cm-tooltip-above .cm-tooltip-arrow::after"
              [ ("border-top", "7px solid #f5f5f5"); ("bottom", "1px") ];
            rule ".cm-tooltip-below .cm-tooltip-arrow::before"
              [ ("border-bottom", "7px solid #bbb") ];
            rule ".cm-tooltip-below .cm-tooltip-arrow::after"
              [ ("border-bottom", "7px solid #f5f5f5"); ("top", "1px") ];
          ]))

type retained = {
  host : Core.t;
  attach : E.t -> unit;
  dom_at_pos : pos:int -> side:int -> Dom.point option;
  pos_from_dom : Dom.point -> int option;
}

let bind_retained ~root ~editor ~scroller ~content ?widgets ?covered ?nonce () =
  let base_styles = [ Lazy.force base_style; Editor_layer.styles () ] in
  Style_mod_dom.mount root ?nonce base_styles;
  let style_modules = ref [] in
  add_class (class_list scroller) "cm-scroller";
  let gutter = Editor_gutter.host ~root ~scroller ~content ?nonce () in
  let covered () =
    Editor_gutter.covered gutter
    @ Option.fold ~none:[] ~some:(fun extra -> extra ()) covered
  in
  let document = Dom.document_of_root root in
  let window = Dom.window document in
  let make_renderer () = Editor_render.create ?widgets ~root:content () in
  let renderer = ref (make_renderer ()) in
  let attached = ref None in
  let destroy_renderer () = Editor_render.destroy !renderer in
  let destroy () =
    attached := None;
    Fun.protect ~finally:destroy_renderer (fun () ->
        Editor_gutter.release gutter)
  in
  let render (request : Core.render) =
    let styles = State.Editor_state.facet request.state E.style_module in
    if styles != !style_modules then (
      Style_mod_dom.mount root ?nonce (base_styles @ List.rev styles);
      style_modules := styles);
    if Option.is_none request.changes then (
      destroy_renderer ();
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
    Editor_render.set_gap_heights !renderer ~height:(fun ~from ~to_ ->
        let gap = request.gap_rect ~from ~to_ in
        gap.bottom -. gap.top);
    changed
  in
  let dom_at_pos ~pos ~side = Editor_render.dom_at_pos !renderer ~pos ~side in
  let pos_from_dom point = Editor_render.pos_from_dom !renderer point in
  let position ~assoc pos = dom_at_pos ~pos ~side:assoc in
  let hit_test ~precise p =
    Option.bind !attached (fun view ->
        Editor_render.hit_test !renderer ~viewport:(E.viewport view) ~precise
          ~line_order:(E.measured_bidi_order view)
          p)
  in
  let caret_rect ~assoc pos =
    let rect =
      match !attached with
      | None -> Editor_render.coords_at_pos !renderer ~pos ~side:assoc ()
      | Some view ->
          let pos, side, rtl =
            Editor_coordinates.caret
              (E.measured_bidi_order view pos)
              ~pos ~side:assoc
          in
          Editor_render.coords_at_pos !renderer ~rtl ~pos ~side ()
    in
    Option.map view_rect rect
  in
  let grapheme_rect pos =
    Option.map view_rect (Editor_render.coords_for_char !renderer ~pos)
  in
  let line_direction pos =
    Option.bind window (fun window ->
        Option.map
          (fun line ->
            if property (computed_style window line) "direction" = "rtl" then
              Core.Right_to_left
            else Left_to_right)
          (Editor_render.block_element !renderer ~pos))
  in
  let measure_blocks (range : Core.range) =
    Editor_render.measure_visible_line_heights !renderer ~from:range.from
      ~to_:range.to_
  in
  let line_at pos = Editor_render.line_element !renderer ~pos in
  let host, attach =
    let hover_widget_at node = Editor_render.widget_at !renderer node in
    bind ~root ~editor ~scroller ~content ~measure_blocks ~position
      ~pos_from_dom ~hit_test ~caret_rect ~grapheme_rect ~line_direction
      ~line_at ~hover_widget_at ~covered ~destroy ~render ()
  in
  let attach view =
    if Option.is_none !attached && not (E.destroyed view) then (
      attached := Some view;
      attach view;
      Editor_gutter.attach gutter view;
      Editor_layer.attach ~editor ~scroller ~content view)
  in
  { host; attach; dom_at_pos; pos_from_dom }
