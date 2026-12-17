(* Browser input routing follows CodeMirror view 6.44.2 src/input.ts,
   src/domobserver.ts and src/domchange.ts. Copyright (C) 2018-2021 by
   Marijn Haverbeke <marijn@haverbeke.berlin> and others, MIT license. *)

module View = Codemirror_ml_view
module Core = View.View_host
module Event = View.View_event
module E = View.Editor_view
module State = Codemirror_ml_state
module Range = State.Selection_range
module Pointer = View.Pointer
module U = State.Utf16
module Overlay = View.Overlay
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

external set_window_timeout : Dom.window -> (unit -> unit) -> float -> int = "setTimeout"
[@@mel.send]

external clear_window_timeout : Dom.window -> int -> unit = "clearTimeout"
[@@mel.send]

external defer : (unit -> unit) -> unit = "queueMicrotask"
external set_timeout : (unit -> unit) -> int -> int = "setTimeout"
external clear_timeout : int -> unit = "clearTimeout"

let synthetic_key : [ `Keyboard ] Input.event -> bool =
  [%mel.raw {| event => event.synthetic === true |}]

let dispatch_key : Dom.element -> string -> int -> unit =
  [%mel.raw
    {| (element, key, keyCode) => {
         for (const type of ["keydown", "keyup"]) {
           const event = new element.ownerDocument.defaultView.KeyboardEvent(type, {
             key, keyCode, bubbles: true, cancelable: true
           })
           event.synthetic = true
           element.dispatchEvent(event)
         }
       } |}]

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

let create_word_segmenter : unit -> (Js.String.t -> int array) option =
  [%mel.raw {|() => {
    if (typeof Intl === "undefined" || !Intl.Segmenter) return undefined
    const segmenter = new Intl.Segmenter(undefined, { granularity: "word" })
    return text => Array.from(segmenter.segment(text), segment => segment.index)
  }|}]

let word_segmenter = lazy (create_word_segmenter ())

let word_boundaries text =
  Option.map
    (fun segment ->
      Codemirror_ml_state.Utf16.to_code_units text
      |> Utf16.of_code_units |> Result.get_ok |> Utf16.to_js_string
      |> segment |> Array.to_list)
    (Lazy.force word_segmenter)

type token_list

external class_list : Dom.element -> token_list = "classList" [@@mel.get]
external add_class : token_list -> string -> unit = "add" [@@mel.send]

type style

external computed_style : Dom.window -> Dom.element -> style
  = "getComputedStyle"
[@@mel.send]

external property : style -> string -> string = "getPropertyValue" [@@mel.send]
external inline_style : Dom.element -> style = "style" [@@mel.get]
external set_style : style -> string -> string -> unit = "setProperty" [@@mel.send]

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

let to_dom text =
  match Utf16.of_code_units (U.to_code_units text) with
  | Ok text -> text
  | Error _ -> invalid_arg "Editor_host overlay text"

let cursor_modifiers { Input.alt; ctrl; meta; shift } : View.Rectangular_selection.modifiers =
  { alt; control = ctrl; meta; shift }

let add_shared_event ~content keys event = function
  | Keyboard raw ->
      let key =
        if Event.name event = "keydown" then Event.cursor_key_down
        else Event.cursor_key_up
      in
      Event.add key
        { key_code = Input.key_code raw; held = cursor_modifiers (Input.modifiers raw) }
        event;
      if Event.name event = "keydown" && not (Input.is_composing raw) then
        Event.add Event.keyboard (Key_event.normalize keys raw) event
  | Mouse raw ->
      let add key =
        let { Input.x; y; button; _ } = Input.mouse raw in
        Event.add key { Event.x; y; button } event
      in
      (match Event.name event with
      | "mousemove" ->
          Event.add Event.cursor_mouse_move (cursor_modifiers (Input.modifiers raw)) event
      | "pointerdown" -> add Event.pointer_down
      | "pointermove" -> add Event.pointer_move
      | "pointerleave" -> add Event.pointer_leave
      | _ -> ())
  | Text_input raw when Event.name event = "beforeinput"
                        && Input.input_type raw = "insertText"
                        && not (Input.is_composing raw) ->
      Option.iter (fun data ->
          Event.add Event.before_input (U.of_code_units (Utf16.to_code_units data)) event)
        (Input.input_data raw)
  | Clipboard raw when Event.name event = "paste" ->
      Event.add Event.paste (Editor_transfer.paste_payload raw) event
  | Drag raw -> (
      match Event.name event with
      | "dragover" ->
          let { Input.x; y; _ } = Input.mouse raw in
          Event.add Event.drop_cursor_over (x, y) event
      | "dragleave" ->
          let target = Option.bind (Input.target raw) Dom.node_of_target
          and related = Option.bind (Input.related_target raw) Dom.node_of_target in
          let left =
            Option.exists (Dom.same_node content) target
            || not (Option.exists (Dom.contains content) related)
          in
          Event.add Event.drop_cursor_leave left event
      | _ -> ())
  | _ -> ()

let overlay_box r : Overlay.box =
  { left = Geometry.left r; top = Geometry.top r;
    right = Geometry.right r; bottom = Geometry.bottom r }

type collation_cache
external new_collation_cache : unit -> collation_cache = "WeakMap" [@@mel.new]
external collation_get : collation_cache -> int array -> Utf16.t option = "get"
[@@mel.send] [@@mel.return undefined_to_opt]
external collation_set : collation_cache -> int array -> Utf16.t -> unit = "set" [@@mel.send]
external locale_compare : Utf16.t -> Utf16.t -> int = "localeCompare" [@@mel.send]

let compare_text () =
  let cache = new_collation_cache () in
  let convert units =
    match collation_get cache units with
    | Some text -> text
    | None ->
        let text = Result.get_ok (Utf16.of_code_units units) in
        collation_set cache units text;
        text
  in
  fun a b -> if a == b then 0 else locale_compare (convert a) (convert b)

let pixel value = Printf.sprintf "%.3fpx" value

let bind_overlays ~root ~editor ~scroller ~content ~caret_rect ~keys ~on_blur =
  let document = Dom.document_of_root root in
  let window = Dom.window document in
  let editor_node = Dom.node_of_element editor
  and scroller_node = Dom.node_of_element scroller in
  let node_rect node = Option.map Geometry.element_box (Dom.as_element node) in
  let focusout = ref None in
  let add_callbacks element (h : Overlay.handlers) =
    let node = Dom.node_of_element element in
    let target = Dom.target_of_node node in
    let handled raw result =
      if result then (Input.prevent_default raw; Input.stop_propagation raw)
    in
    let simple name = Option.map (fun run ->
        Input.listen target (Input.plain name)
          (fun raw -> if not (Input.default_prevented raw) then handled raw (run ())))
    in
    let observed name = Option.map (fun run ->
        Input.listen target (Input.plain name) (fun _ -> run ())) in
    let keydown = Option.map (fun run ->
        Input.listen target Input.keydown (fun raw ->
            if not (Input.default_prevented raw) then
              handled raw (run (Key_event.normalize keys raw))))
        h.keydown
    in
    let subscriptions =
      List.filter_map Fun.id
        [simple "click" h.click; simple "mousedown" h.mouse_down; keydown;
         observed "mouseenter" h.mouse_enter; observed "mouseleave" h.mouse_leave;
         observed "mousemove" h.mouse_move; observed "scroll" h.scroll]
    in
    fun () -> List.iter Input.remove subscriptions
  in
  let ops : Dom.node Overlay.Retained.ops =
    {
      create = (function
        | Overlay.Element tag -> Dom.node_of_element (Dom.create_element document tag)
        | Overlay.Text text -> Dom.node_of_text (Dom.create_text document (to_dom text)));
      text = (fun node text ->
        Option.iter (fun node -> Dom.set_text node (to_dom text)) (Dom.as_text node));
      attributes = (fun node ~previous attrs ->
        Option.iter (fun element -> sync_attributes element previous attrs) (Dom.as_element node));
      handlers = (fun node handlers ->
        match Dom.as_element node with
        | None -> fun () -> ()
        | Some element -> add_callbacks element handlers);
      insert = (fun ~parent ~before child -> Dom.insert_before parent child ~before);
      detach = (fun node -> Option.iter (fun parent -> Dom.remove_child parent node) (Dom.parent node));
      release = (fun _ -> ());
      focus = (fun node ->
        Option.iter (Dom.focus ~prevent_scroll:true) (Dom.as_element node));
      reveal = (fun node ->
        match node_rect node, Option.bind (Dom.parent node) Dom.as_element with
        | Some rect, Some parent when scroll_height parent > client_height parent ->
            let box = Geometry.element_box parent in
            let delta =
              if Geometry.top rect < Geometry.top box then Geometry.top rect -. Geometry.top box
              else max 0. (Geometry.bottom rect -. Geometry.bottom box)
            in
            if delta <> 0. then Dom.set_scroll_top parent (Dom.scroll_top parent +. delta)
        | _ -> ());
    }
  in
  let mount slot =
    let element = Dom.create_element document "div" in
    let node = Dom.node_of_element element in
    let class_name, parent, before =
      match slot with
      | Overlay.Tooltip _ -> "cm-ml-tooltipMount", editor_node, None
      | Panel `Top -> "cm-panels cm-panels-top", editor_node, Some scroller_node
      | Panel `Bottom -> "cm-panels cm-panels-bottom", editor_node, None
      | Gutter `Before -> "cm-gutters cm-gutters-before", scroller_node, Some (Dom.node_of_element content)
      | Gutter `After -> "cm-gutters cm-gutters-after", scroller_node, None
    in
    Dom.set_attribute element "class" class_name;
    Dom.insert_before parent node ~before;
    node
  in
  let layout slot mounted ~anchor_node =
    let node = Overlay.Retained.root mounted in
    match slot with
    | Overlay.Tooltip anchor ->
        let element = Option.get (Dom.as_element node) in
        let style = inline_style element in
        set_style style "position" "fixed";
        set_style style "z-index" "100";
        let target =
          match Option.bind anchor_node node_rect with
          | Some bounds -> Some (overlay_box bounds)
          | None -> Option.map (fun (r : Core.rect) ->
              ({ left = r.left; top = r.top; right = r.right; bottom = r.bottom } : Overlay.box))
              (caret_rect ~assoc:0 anchor.pos)
        in
        let placement =
          match window, target with
          | Some window, Some target ->
              let viewport : Overlay.box =
                { left = 0.; top = 0.; right = inner_width window; bottom = inner_height window }
              in
              let scroller = overlay_box (Geometry.element_box scroller) in
              if target.bottom < scroller.top || target.top > scroller.bottom then None
              else
                let size = overlay_box (Geometry.element_box element) in
                Overlay.place_tooltip anchor ~viewport ~target
                  ~width:(size.right -. size.left) ~height:(size.bottom -. size.top)
          | _ -> None
        in
        (match placement with
        | None -> set_style style "visibility" "hidden"
        | Some (box, above) ->
            set_style style "visibility" "";
            set_style style "left" (pixel box.left);
            set_style style "top" (pixel box.top);
            let class_name = if above then "cm-tooltip-above" else "cm-tooltip-below" in
            Dom.set_attribute element "class" ("cm-ml-tooltipMount " ^ class_name));
        Option.iter (fun window ->
            let space : Overlay.box =
              { left = 0.; top = 0.; right = inner_width window; bottom = inner_height window }
            in
            Overlay.Retained.position mounted ~space
              ~bounds:(fun node -> Option.map overlay_box (node_rect node)))
          window
    | Overlay.Panel _ -> ()
    | Overlay.Gutter _ ->
        let parent = Option.get (Dom.as_element node) in
        set_style (inline_style parent) "position" "relative";
        let top = Geometry.top (Geometry.element_box parent) in
        let rows = ref [] in
        Overlay.Retained.iter_anchors mounted (fun node pos ->
            match Dom.as_element node, caret_rect ~assoc:1 pos with
            | Some element, Some box -> rows := (element, box) :: !rows
            | Some element, None ->
                set_style (inline_style element) "visibility" "hidden"
            | _ -> ());
        List.iter (fun (element, (box : Core.rect)) ->
            let style = inline_style element in
            set_style style "visibility" "";
            set_style style "position" "absolute";
            set_style style "top" (pixel (box.top -. top));
            set_style style "height" (pixel (box.bottom -. box.top))) !rows
  in
  let mounts = Overlay.Mounts.create ops ~mount ~layout in
  let has_focus () =
    Option.fold ~none:false ~some:(fun element ->
        let node = Dom.node_of_element element in
        List.exists (fun parent -> Dom.contains parent node) (Overlay.Mounts.roots mounts))
      (Dom.active_element root)
  in
  let update values =
    if values <> [] && Option.is_none !focusout then
      focusout := Some (Input.listen (Dom.target_of_node editor_node)
        (Input.plain "focusout") (fun raw ->
          match Option.bind (Input.target raw) Dom.node_of_target with
          | Some node when not (Dom.contains (Dom.node_of_element content) node) -> on_blur ()
          | _ -> ()));
    Overlay.Mounts.update mounts values
  in
  let rect ~id =
    Option.bind (Overlay.Mounts.by_id mounts id) node_rect
    |> Option.map (fun box ->
        ({ left = Geometry.left box; top = Geometry.top box;
           right = Geometry.right box; bottom = Geometry.bottom box } : Core.rect))
  in
  (update, has_focus, rect, fun () ->
    Overlay.Mounts.clear mounts;
    Option.iter Input.remove !focusout;
    focusout := None)

type input_events = {
  names : string list;
  before : E.t -> string -> event -> bool;
  handle : E.t -> string -> Event.t -> event -> bool;
  defer_selection : unit -> bool;
  pointer_active : E.t -> bool;
  same_selection : Range.t -> Selection.snapshot -> bool;
  before_selection_write : Dom.node option -> unit;
}

let bind_host ~root ~editor ~scroller ~content ?input_events ?nonce
    ?(last_written_selection = ref None)
    ?(measure_blocks = fun _ -> []) ?(position = fun ~assoc:_ _ -> None)
    ?pos_from_dom ?(hit_test = fun ~precise:_ _ -> None) ?caret_rect
    ?(grapheme_rect = fun _ -> None) ?(line_direction = fun _ -> None) ?line_at
    ?(hover_widget_at = fun _ -> None) ?(widget_target = fun _ -> None)
    ?covered ?vertical_scroller ?scroll_into_view
    ?(destroy = fun () -> ()) ~render () =
  let document = Dom.document_of_root root in
  let window = Dom.window document in
  let scroll_y = Option.value vertical_scroller ~default:scroller in
  let keys = Key_event.detect window in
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
    else if
      name = "selectionchange"
      || Option.is_some input_events
         && (name = "mousemove" || name = "mouseup")
    then Dom.target_of_node (Dom.node_of_document document)
    else content_target
  in
  let editor_attrs = ref [] and content_attrs = ref [] in
  let subscriptions = Hashtbl.create 12 in
  let disposed = ref false in
  let panels = Panel_dom.create ~root ~editor ~scroller ~keys ~view:(fun () -> !view) in
  let names = ref [] in
  let has_focus () =
    Dom.has_focus document
    &&
    match Dom.active_element root with
    | Some active -> Dom.same_node node (Dom.node_of_element active)
    | None -> false
  in
  let rec deliver name wrap raw =
    match !view with
    | None -> ()
    | Some view when Option.is_some input_events && not (E.input_ready view) ->
        (* Some browser events fire synchronously during DOM writes. *)
        defer (fun () -> if not (E.destroyed view) then deliver name wrap raw)
    | Some view ->
        let payload = wrap raw in
        let outside_pointer =
          (name = "mousemove" || name = "mouseup")
          && not
               (Option.fold ~none:false ~some:(Dom.contains node)
                  (Option.bind (Input.target raw) Dom.node_of_target))
        in
        let on_input =
          match input_events with
          | Some input -> input.before view name payload
          | None ->
              (match name with
              | "compositionstart" | "compositionupdate" ->
                  E.set_composing view true
              | "compositionend" -> E.set_composing view false
              | _ -> ());
              true
        in
        if
          on_input
          && ((not outside_pointer)
             || Option.fold ~none:false
                  ~some:(fun input -> input.pointer_active view)
                  input_events)
        then
          let event =
            Event.create
              ~default_prevented:(Input.default_prevented raw)
              ~on_prevent_default:(fun () -> Input.prevent_default raw)
              (event_key name) payload
          in
          (match payload with
          | Text_input input when name = "beforeinput" -> (
              match Input.input_type input with
              | "historyUndo" -> Event.add E.history_input `Undo event
              | "historyRedo" -> Event.add E.history_input `Redo event
              | _ -> ())
          | _ -> ());
          add_shared_event ~content:node keys event payload;
          if name = "click" then
            Option.iter
              (fun widget -> Event.add Event.widget_click widget event)
              (Option.bind
                 (Option.bind (Input.target raw) Dom.node_of_target)
                 widget_target);
          if not outside_pointer then ignore (E.handle_event view event);
          if Event.propagation_stopped event then Input.stop_propagation raw;
          if
            not (Input.default_prevented raw)
            && not (Event.propagation_stopped event)
            && Option.fold ~none:false
                 ~some:(fun input -> input.handle view name event payload)
                 input_events
          then Input.prevent_default raw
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
    | "pointerdown" -> on Input.pointerdown (fun event -> Mouse event)
    | "pointermove" -> on Input.pointermove (fun event -> Mouse event)
    | "pointerleave" -> on Input.pointerleave (fun event -> Mouse event)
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
        (Option.fold
           ~none:[ "compositionstart"; "compositionupdate"; "compositionend" ]
           ~some:(fun input -> input.names)
           input_events
        @ requested)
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
        let scroll_offset = Dom.scroll_top scroll_y in
        let max_scroll_y = scroll_height scroll_y -. client_height scroll_y in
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
  let set_selection range =
    match Selection.get root with
    | Some selection
      when (not
              (Option.fold ~none:false
                 ~some:(fun input -> input.defer_selection ())
                 input_events))
           && (has_focus ()
              || Option.fold ~none:false
                   ~some:(Selection.is_inside content)
                   (Selection.read selection)) -> (
        let head = Range.head range and anchor = Range.anchor range in
        let assoc = Range.assoc range in
        let already_at ~anchor ~focus =
          Option.fold ~none:false
            ~some:(fun (actual : Selection.snapshot) ->
              (* A caret that browser DOM repair moved to an element boundary can
                 compare equal to the target document position while still using
                 a stale editing insertion point. Rewrite collapsed carets into
                 the precise position instead of treating that boundary as
                 stable. *)
              let unstable_element_caret =
                Range.is_empty range
                && Option.is_none (Dom.as_text actual.focus.node)
              in
              (not unstable_element_caret)
              && (same_point actual.anchor anchor
                  && same_point actual.focus focus
                  || Option.fold ~none:false
                       ~some:(fun input -> input.same_selection range actual)
                       input_events))
            (Selection.read selection)
        in
        let before_write () =
          Option.iter
            (fun input ->
              input.before_selection_write
                (Option.map
                   (fun (s : Selection.snapshot) -> s.focus.node)
                   (Selection.read selection)))
            input_events
        in
        last_written_selection :=
          match position ~assoc head with
        | Some focus when head = anchor ->
            if not (already_at ~anchor:focus ~focus) then (
              before_write ();
              Selection.collapse selection focus);
            Option.map (fun points -> (range, points)) (Selection.read selection)
        | Some focus -> (
            match position ~assoc:(if anchor < head then 1 else -1) anchor with
            | Some anchor_point ->
                if not (already_at ~anchor:anchor_point ~focus) then (
                  before_write ();
                  Selection.set selection ~anchor:anchor_point ~focus
                    ~direction:(if anchor < head then Forward else Backward));
                Option.map (fun points -> (range, points))
                  (Selection.read selection)
            | None -> None)
        | None -> None)
    | _ -> ()
  in
  let selection_changes =
    let pos_from_dom = if Option.is_some input_events then None else pos_from_dom in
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
    let before = Dom.scroll_top scroll_y in
    let after =
      match correction with
      | `By delta -> before +. delta
      | `To_bottom -> scroll_height scroll_y -. client_height scroll_y
    in
    Dom.set_scroll_top scroll_y after;
    Dom.scroll_top scroll_y <> before
  in
  let render_overlays, has_overlay_focus, overlay_rect, destroy_overlays =
    bind_overlays ~root ~editor ~scroller ~content ~caret_rect ~keys
      ~on_blur:(fun () ->
        Option.iter (fun view -> ignore (E.handle_event view (Event.plain "blur"))) !view)
  in
  let drop_cursor = ref None in
  let scroller_node = Dom.node_of_element scroller in
  let measure_drop_cursor (caret : Core.rect) : Core.rect =
    let box = view_rect (Geometry.element_box content) in
    let sx = ratio (box.right -. box.left) (offset_width content) in
    let sy = ratio (box.bottom -. box.top) (offset_height content) in
    let outer = view_rect (Geometry.element_box scroller) in
    let left = ((caret.left -. outer.left) /. sx) +. Dom.scroll_left scroller in
    let top = ((caret.top -. outer.top) /. sy) +. Dom.scroll_top scroller in
    { left; right = left; top; bottom = top +. ((caret.bottom -. caret.top) /. sy) }
  in
  let draw_drop_cursor = function
    | None ->
        Option.iter
          (fun marker ->
            let node = Dom.node_of_element marker in
            Option.iter (fun parent -> Dom.remove_child parent node) (Dom.parent node))
          !drop_cursor;
        drop_cursor := None
    | Some position ->
        let marker =
          match !drop_cursor with
          | Some marker -> marker
          | None ->
              let marker = Dom.create_element document "div" in
              Dom.set_attribute marker "class" (Utf16.decode_utf8 "cm-dropCursor");
              Dom.append_child scroller_node (Dom.node_of_element marker);
              drop_cursor := Some marker;
              marker
        in
        let position =
          match position with
          | Core.Hidden -> "left:-100000px"
          | Core.At bounds ->
              "left:" ^ pixel bounds.left ^ ";top:" ^ pixel bounds.top
              ^ ";height:" ^ pixel (bounds.bottom -. bounds.top)
        in
        Dom.set_attribute marker "style" (Utf16.decode_utf8 position)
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
      set_timeout =
        (fun ~delay_ms callback ->
          match window with
          | None -> fun () -> ()
          | Some window ->
              let id = set_window_timeout window callback delay_ms in
              fun () -> clear_window_timeout window id);
      defer;
      now_ms;
      keymap_platform = Key_event.platform keys;
      sync_panels = Panel_dom.sync panels;
      panel_has_focus = Panel_dom.has_focus panels;
      focus_panel = Panel_dom.focus panels;
      announce = Panel_dom.announce panels;
      mount_styles = (fun styles -> Style_mod_dom.mount root ?nonce styles);
      tooltip_surface = Some tooltip_surface;
      read_layout;
      motion_geometry =
        (fun () ->
          Option.map (fun window ->
            {
              Core.editor_rect = view_rect (Geometry.element_box editor);
              content_rect = view_rect (Geometry.element_box content);
              scroll_rect = view_rect (Geometry.element_box scroller);
              scroll_client_height = client_height scroller;
              scroll_height = scroll_height scroller;
              window_inner_height = inner_height window;
            }) window);
      word_boundaries;
      measure_blocks;
      render;
      render_overlays;
      overlay_rect;
      compare_text = Some (compare_text ());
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
      has_overlay_focus;
      focus =
        (fun () ->
          Dom.focus ~prevent_scroll:true content;
          Option.iter
            (fun v ->
              E.state v |> fun state ->
              set_selection
                (State.Editor_selection.main
                   (State.Editor_state.selection state)))
            !view);
      hit_test;
      caret_rect;
      grapheme_rect;
      measure_drop_cursor;
      draw_drop_cursor;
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
          Panel_dom.destroy panels;
          destroy_overlays ();
          draw_drop_cursor None;
          destroy ());
    }
  in
  let bind_view editor =
    if (not !disposed) && Option.is_none !view then (
      view := Some editor;
      sync_tooltip_theme ();
      set_event_names !names)
  in
  (host, bind_view, set_selection)

let bind ~root ~editor ~scroller ~content ?nonce ?measure_blocks ?position
    ?pos_from_dom ?hit_test ?caret_rect ?grapheme_rect ?line_direction ?line_at
    ?hover_widget_at ?covered ?vertical_scroller ?scroll_into_view ?destroy ~render () =
  let host, attach, _ =
    bind_host ~root ~editor ~scroller ~content ?nonce ?measure_blocks ?position
      ?pos_from_dom ?hit_test ?caret_rect ?grapheme_rect ?line_direction ?line_at
      ?hover_widget_at ?covered ?vertical_scroller ?scroll_into_view ?destroy ~render ()
  in
  (host, attach)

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
            rule ".cm-editor .cm-panels"
              [
                ("box-sizing", "border-box"); ("position", "sticky");
                ("left", "0"); ("right", "0"); ("z-index", "300");
                ("background-color", "#f5f5f5"); ("color", "black");
              ];
            rule ".cm-editor .cm-panels-top"
              [ ("top", "0"); ("border-bottom", "1px solid #ddd") ];
            rule ".cm-editor .cm-panels-bottom"
              [ ("bottom", "0"); ("border-top", "1px solid #ddd") ];
            rule ".cm-editor.cm-dark .cm-panels"
              [ ("background-color", "#333338"); ("color", "white"); ("border", "0") ];
            rule ".cm-editor .cm-dialog"
              [ ("padding", "2px 19px 4px 6px"); ("position", "relative") ];
            rule ".cm-editor .cm-dialog label" [ ("font-size", "80%") ];
            rule ".cm-editor .cm-dialog-close"
              [
                ("position", "absolute"); ("top", "3px"); ("right", "4px");
                ("background-color", "inherit"); ("border", "none");
                ("font", "inherit"); ("font-size", "14px"); ("padding", "0");
              ];
            rule ".cm-editor .cm-button"
              [
                ("vertical-align", "middle"); ("color", "inherit");
                ("font-size", "70%"); ("padding", ".2em 1em");
                ("border-radius", "1px"); ("background-image", "linear-gradient(#eff1f5, #d9d9df)");
                ("border", "1px solid #888");
              ];
            rule ".cm-editor .cm-button:active"
              [ ("background-image", "linear-gradient(#b4b4b4, #d0d3d6)") ];
            rule ".cm-editor.cm-dark .cm-button"
              [ ("background-image", "linear-gradient(#393939, #111)") ];
            rule ".cm-editor.cm-dark .cm-button:active"
              [ ("background-image", "linear-gradient(#111, #333)") ];
            rule ".cm-editor .cm-textfield"
              [
                ("vertical-align", "middle"); ("color", "inherit");
                ("font-size", "70%"); ("border", "1px solid silver");
                ("padding", ".2em .5em"); ("background-color", "white");
              ];
            rule ".cm-editor.cm-dark .cm-textfield"
              [ ("border", "1px solid #555"); ("background-color", "inherit") ];
            rule ".cm-announced"
              [ ("position", "fixed"); ("top", "-10000px") ];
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

external attribute : Dom.element -> string -> string option = "getAttribute"
[@@mel.send] [@@mel.return null_to_opt]

external has_descendant : Dom.element -> string -> Dom.element option
  = "querySelector"
[@@mel.send] [@@mel.return null_to_opt]

type browser = {
  platform : View.Keymap.platform;
  chrome : bool;
  android : bool;
  safari_desktop : bool;
  safari : bool;
  ios : bool;
}

let browser : unit -> browser =
  let facts : unit -> string * bool * bool * bool * bool =
    [%mel.raw
      {| () => {
         const { platform, userAgent } = navigator
         const android = /Android/.test(userAgent)
         const ios = /AppleWebKit/.test(userAgent) &&
                     (/Mobile\//.test(userAgent) || navigator.maxTouchPoints > 2 && /^Mac/.test(platform))
         return [platform, /Chrome\//.test(userAgent), android,
                 /Apple Computer/.test(navigator.vendor), ios]
      } |}]
  in
  fun () ->
    let name, chrome, android, safari, ios = facts () in
    let starts prefix = String.starts_with ~prefix name in
    let platform =
      if starts "Mac" then View.Keymap.Mac
      else if starts "Win" then Windows
      else if starts "Linux" then Linux
      else Other
    in
    {
      platform;
      chrome;
      android;
      safari_desktop = safari && not ios;
      safari;
      ios;
    }

type retained = {
  host : Core.t;
  attach : E.t -> unit;
  dom_at_pos : pos:int -> side:int -> Dom.point option;
  pos_from_dom : Dom.point -> int option;
}

(* Native event coordination follows upstream input.ts and domobserver.ts
   (Marijn Haverbeke and contributors, MIT). The readers and transfer handlers
   keep browser payload interpretation outside the shared EditorView. *)
let bind_retained ~root ~editor ~scroller ~content ?widgets ?covered ?vertical_scroller ?nonce
    ?edit_context () =
  Style_mod_dom.mount root ?nonce [ Lazy.force base_style; Editor_layer.styles () ];
  add_class (class_list scroller) "cm-scroller";
  let scroll_y = Option.value vertical_scroller ~default:scroller in
  let gutter = Editor_gutter.host ~root ~scroller ~content ?nonce () in
  let covered () =
    Editor_gutter.covered gutter
    @ Option.fold ~none:[] ~some:(fun extra -> extra ()) covered
  in
  let document = Dom.document_of_root root in
  let window = Dom.window document in
  let keys = Key_event.detect window in
  let make_renderer () = Editor_render.create ?widgets ~root:content () in
  let renderer = ref (make_renderer ()) in
  let browser = browser () in
  let android_chrome = browser.android && browser.chrome in
  let reader = ref None and transfer = ref None and ec = ref None in
  let mobile = ref None and attached = ref None and disposed = ref false in
  let flush_callback = ref (fun () -> ()) in
  let set_selection = ref (fun _ -> ()) in
  let composition_timer = ref None and input_frame = ref None in
  let pointer_timer = ref None and last_key = ref None in
  let pending_android_key = ref None and last_change = ref neg_infinity in
  let inserting_text = ref None and formatting = ref View.Decoration.none in
  let native_composition = ref None and observed_composition = ref None in
  let last_composition_after_cursor = ref false in
  let last_focus = ref neg_infinity and last_touch = ref neg_infinity in
  let edit_context_active () =
    Option.fold ~none:false ~some:Editor_edit_context.active !ec
  in
  let cancel_timer timer =
    Option.iter clear_timeout !timer;
    timer := None
  in
  let cancel_input_frame () =
    Option.iter
      (fun window -> Option.iter (cancel_frame window) !input_frame)
      window;
    input_frame := None;
    pending_android_key := None
  in
  let stop_reader () =
    Option.iter Dom_reader.stop !reader;
    reader := None
  in
  let start_reader () =
    reader :=
      Dom_reader.create ~root:content ~render:!renderer ~on_pending:(fun () ->
          !flush_callback ());
    Option.iter Dom_reader.start !reader
  in
  let ignoring_dom f =
    match !reader with
    | Some observer -> Dom_reader.ignore observer f
    | None -> f ()
  in
  let destroy () =
    disposed := true;
    cancel_timer composition_timer;
    cancel_timer pointer_timer;
    cancel_input_frame ();
    stop_reader ();
    Option.iter Editor_transfer.destroy !transfer;
    Option.iter Editor_edit_context.detach !ec;
    Option.iter Editor_mobile.destroy !mobile;
    attached := None;
    Editor_gutter.release gutter;
    Editor_render.destroy !renderer
  in
  let render (request : Core.render) =
    let reset = Option.is_none request.changes in
    if reset then (
      native_composition := None;
      stop_reader ();
      Editor_render.destroy !renderer;
      renderer := make_renderer ());
    let changed =
      ignoring_dom (fun () ->
          let changes = Option.map State.Change_set.desc request.changes in
          let decorations = Core.tile_decorations request in
          let decorations =
            if !formatting == View.Decoration.none then decorations
            else decorations @ [ !formatting ]
          in
          let changed =
            Editor_render.update !renderer ?changes
              ?composition:!native_composition
              ~block_wrappers:request.block_wrappers
              ?allow_block:request.allow_block
              ~doc:(State.Editor_state.doc request.state)
              ~ranges:(Core.tile_ranges request) ~decorations ()
          in
          Editor_render.set_gap_heights !renderer ~height:(fun ~from ~to_ ->
              let gap = request.gap_rect ~from ~to_ in
              gap.bottom -. gap.top);
          changed)
    in
    if reset && Option.is_some !attached then start_reader ();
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
  let editable state = State.Editor_state.facet state E.editable in
  let last_written_selection = ref None in
  let selection state =
    State.Editor_selection.main (State.Editor_state.selection state)
  in
  let snapshot () =
    match Option.bind (Selection.get root) Selection.read with
    | Some selection
      when Selection.is_inside content selection
           && Dom.contains (Dom.node_of_element content) selection.focus.node ->
        Some selection
    | _ -> None
  in
  let range_of_positions ({ Dom_reader.anchor; head } : Dom_reader.positions) =
    Range.range ~anchor head
  in
  let same_selection range snapshot =
    Option.fold ~none:false
      ~some:(fun ({ Dom_reader.anchor; head } : Dom_reader.positions) ->
        anchor = Range.anchor range && head = Range.head range)
      (Dom_reader.read_selection !renderer snapshot)
  in
  let restore view =
    ignoring_dom (fun () -> Editor_render.restore_dom !renderer);
    !set_selection (selection (E.state view))
  in
  let recent_key () =
    match !last_key with
    | Some (key, time) when now_ms () -. time < 100. -> key
    | _ -> 0
  in
  let ascii_text text = State.Text.of_string (State.Utf16.of_utf8 text) in
  let correct_edit state edit new_main =
    let open View.Domchange in
    let main = selection state in
    let is_insert = edit.replaced.from_ = edit.replaced.to_ in
    let len = State.Text.length edit.inserted in
    let small_text =
      if len <= 2 then
        Result.value ~default:""
          (State.Utf16.to_utf8_result (State.Text.to_string edit.inserted))
      else ""
    in
    let head = Range.head main in
    let shift_selection =
      Option.map (fun range ->
          Range.range
            ~anchor:(max 0 (Range.anchor range - 1))
            (max 0 (Range.head range - 1)))
    in
    if
      (browser.android || browser.platform = Mac)
      && is_insert
      && edit.replaced.from_ = head - 1
      && (small_text = "." || small_text = ". ")
      && attribute content "autocorrect" = Some "off"
    then
      ( { edit with inserted = ascii_text (if len = 2 then "  " else " ") },
        if len = 2 then shift_selection new_main else new_main )
    else if
      browser.chrome && is_insert && edit.replaced.from_ = head
      && small_text = "\n "
      && Option.fold ~none:false
           ~some:(fun window ->
             let value =
               property (computed_style window content) "white-space"
             in
             value <> "pre" && value <> "nowrap")
           window
    then
      ( {
          replaced = { from_ = Range.from main; to_ = Range.to_ main };
          inserted = ascii_text " ";
        },
        shift_selection new_main )
    else
      match !inserting_text with
      | Some (text, time)
        when now_ms () -. time < 50.
             && (State.Text.line_bounds_at
                   (State.Editor_state.doc state)
                   (Range.from main))
                  .to_ < Range.to_ main
             && Option.fold ~none:false
                  ~some:(fun line ->
                    Option.is_some
                      (has_descendant line
                         "[contenteditable=false], .cm-widgetBuffer"))
                  (Editor_render.line_element !renderer ~pos:(Range.to_ main))
        ->
          ( {
              replaced = { from_ = Range.from main; to_ = Range.to_ main };
              inserted =
                State.Editor_state.to_text state
                  (State.Utf16.of_code_units (Utf16.to_code_units text));
            },
            new_main )
      | _
        when browser.chrome
             && recent_key () = 13
             && State.Text.lines edit.inserted = 3
             && small_text = "\n\n" ->
          ({ edit with inserted = ascii_text "\n" }, shift_selection new_main)
      | _ -> (edit, new_main)
  in
  let observe_selection view state = function
    | None -> false
    | Some snapshot -> (
        let current = selection state in
        match Dom_reader.read_selection !renderer snapshot with
        | Some ({ anchor = 0; head = 0 } : Dom_reader.positions)
          when now_ms () -. !last_focus < 200.
               && now_ms () -. !last_touch >= 300.
               && not (Range.is_empty current && Range.head current = 0) ->
            last_focus := neg_infinity;
            !set_selection current;
            false
        | Some positions ->
            (* A replacement can map multiple logical positions to one DOM
               point. Keep the logical endpoint when that point did not move. *)
            let positions =
              match !last_written_selection with
              | Some (range, (written : Selection.snapshot))
                when Range.equal current range () ->
                  let anchor =
                    if same_point written.anchor snapshot.anchor then
                      Range.anchor range
                    else positions.anchor
                  in
                  let head =
                    if same_point written.focus snapshot.focus then Range.head range
                    else positions.head
                  in
                  { Dom_reader.anchor; head }
              | _ -> positions
            in
            let applied =
              E.observe_input_selection view (range_of_positions positions)
              = E.Applied
            in
            if applied then last_focus := neg_infinity;
            applied
        | None -> false)
  in
  let flush view =
    if !disposed || not (E.input_ready view) then false
    else
      let state = E.state view in
      let selection_snapshot = snapshot () in
      match !reader with
      | None -> observe_selection view state selection_snapshot
      | Some observer -> (
          match
            Dom_reader.flush observer ~state ?selection:selection_snapshot ()
          with
          | No_change -> observe_selection view state selection_snapshot
          | Redraw ->
              restore view;
              false
          | Changed change -> (
              last_change := now_ms ();
              let preference =
                if
                  recent_key () = 8
                  || browser.android
                     && State.Utf16.length change.new_text
                        < change.to_ - change.from
                then View.Domchange.End
                else Start
              in
              let edit =
                View.Domchange.detect_state_edit state ~from:change.from
                  ~to_:change.to_ ~new_text:change.new_text
                  ~type_over:change.type_over preference
              in
              let new_main = Option.map range_of_positions change.selection in
              observed_composition :=
                if E.input_started view then
                  Option.bind selection_snapshot (fun snapshot ->
                      Option.bind new_main (fun main ->
                          Dom_reader.composition_text !renderer
                            ~focus:snapshot.focus
                            ~last_after_cursor:!last_composition_after_cursor
                          |> Option.map
                               (fun (node, offset, length, after_cursor) ->
                                 last_composition_after_cursor := after_cursor;
                                 let from = Range.head main - offset in
                                 (from, from + length, node))))
                else None;
              let composition_span_after =
                match !observed_composition with
                | Some (from_, to_, _) -> Some { View.Input.from_; to_ }
                | None -> change.composition_span_after
              in
              match edit with
              | None ->
                  let changed =
                    Option.fold ~none:false
                      ~some:(fun range ->
                        E.observe_input_selection view range = E.Applied)
                      new_main
                  in
                  if Option.is_some !observed_composition then (
                    if not changed then ignore (E.update view []))
                  else restore view;
                  observed_composition := None;
                  changed
              | Some edit ->
                  let edit, new_main = correct_edit state edit new_main in
                  let result =
                    E.apply_input_edit view ~new_main ~composition_span_after
                      edit
                  in
                  observed_composition := None;
                  if result <> E.Applied || E.state view == state then
                    restore view;
                  result = E.Applied || result = E.Handled))
  in
  let frame_flush view =
    if Option.is_none !input_frame then
      Option.iter
        (fun window ->
          input_frame :=
            Some
              (request_frame window (fun _ ->
                   input_frame := None;
                   let key = !pending_android_key in
                   pending_android_key := None;
                   Option.iter
                     (fun (_, code, _) -> last_key := Some (code, now_ms ()))
                     key;
                   let changed = flush view in
                   Option.iter
                     (fun (key, code, force) ->
                       if force && not (changed || !disposed) then
                         dispatch_key content key code)
                     key)))
        window
  in
  let delay_android_key view key code =
    let force =
      now_ms () -. !last_change >= 50.
      || Option.fold ~none:false
           ~some:(fun (_, _, force) -> force)
           !pending_android_key
    in
    if Option.is_none !pending_android_key || code = 13 then
      pending_android_key := Some (key, code, force);
    frame_flush view
  in
  let flush_if_ready view =
    if Option.is_none !input_frame then ignore (flush view)
  in
  let force_flush view =
    cancel_input_frame ();
    ignore (flush view)
  in
  let end_composition view =
    if edit_context_active () then
      Option.iter Editor_edit_context.end_composition !ec
    else if E.input_started view then (
      cancel_timer composition_timer;
      let pending_changes =
        Option.fold ~none:false ~some:Dom_reader.has_pending !reader
      in
      E.end_composition view ~pending_changes ~android_chrome
      |> List.iter (function
        | View.Input.Flush_changes Microtask ->
            defer (fun () -> flush_if_ready view)
        | Flush_changes Next_frame -> frame_flush view
        | Refresh_composition_view { delay_ms } ->
            composition_timer :=
              Some
                (set_timeout
                   (fun () ->
                     composition_timer := None;
                     if E.input_ready view && not (E.input_started view) then
                       ignore (E.update view []))
                   delay_ms)
        | Delete_selection _ -> ()))
  in
  let select_changed view =
    Option.iter Editor_mobile.selection_changed !mobile;
    if
      android_chrome
      && (not (Range.is_empty (selection (E.state view))))
      && Option.fold ~none:false
           ~some:(fun (s : Selection.snapshot) ->
             Dom.same_node s.anchor.node s.focus.node
             && s.anchor.offset = s.focus.offset)
           (snapshot ())
    then frame_flush view
    else flush_if_ready view
  in
  let pointer_platform =
    if browser.platform = Mac then Pointer.Mac else Pointer.Other
  in
  let pointer_layout view : Pointer.layout =
    let pointer_hit ({ Pointer.x; y } : Pointer.point) =
      Option.map
        (fun ({ Core.pos; assoc } : Core.hit) ->
          {
            Pointer.offset = pos;
            assoc =
              (if assoc < 0 then Before
               else if assoc > 0 then After
               else Neutral);
          })
        (E.pos_and_side_at_coords ~precise:false view { x; y })
    in
    let doc = State.Editor_state.doc (E.state view) in
    let line_bounds (hit : Pointer.hit) =
      let visible = E.line_block_at view hit.offset in
      let to_ = visible.from + visible.length in
      let logical = State.Text.line_bounds_at doc to_ in
      Some
        {
          Pointer.logical = { from_ = logical.from; to_ = logical.to_ };
          visual = Some { from_ = visible.from; to_ };
          has_break = logical.to_ < State.Text.length doc;
        }
    in
    let scroll_bounds =
      let box = Geometry.element_box scroller in
      Some
        {
          Pointer.left = Geometry.left box;
          top = Geometry.top box;
          right = Geometry.right box;
          bottom = Geometry.bottom box;
        }
    in
    { hit_test = pointer_hit; line_bounds; scroll_bounds }
  in
  let rec schedule_pointer_scroll view =
    let { Pointer.dx; dy } = E.pointer_scroll view in
    if dx = 0. && dy = 0. then cancel_timer pointer_timer
    else if Option.is_none !pointer_timer then
      pointer_timer :=
        Some
          (set_timeout
             (fun () ->
               pointer_timer := None;
               let { Pointer.dx; dy } = E.pointer_scroll view in
               if E.input_ready view && (dx <> 0. || dy <> 0.) then (
                 Dom.set_scroll_left scroller (Dom.scroll_left scroller +. dx);
                 Dom.set_scroll_top scroll_y (Dom.scroll_top scroll_y +. dy);
                 ignore
                   (E.run_pointer view ~platform:pointer_platform
                      ~layout:(pointer_layout view) Pointer.Scrolled);
                 schedule_pointer_scroll view))
             Pointer.scroll_interval_ms)
  in
  let run_pointer ?alt view event =
    let prevent =
      E.run_pointer ?alt view ~platform:pointer_platform
        ~layout:(pointer_layout view) event
    in
    schedule_pointer_scroll view;
    prevent
  in
  let before view name = function
    | Keyboard raw when name = "keydown" || name = "keyup" -> (
        let synthetic = synthetic_key raw in
        let code = Input.key_code raw in
        if name = "keydown" then last_key := Some (code, now_ms ());
        match
          E.route_input_key view ~safari_desktop:browser.safari_desktop
            ~synthetic
        with
        | View.Input.Ignore_for_composition -> false
        | Dispatch when name = "keydown" ->
            if not (Input.is_composing raw) then end_composition view;
            let keyboard = Key_event.normalize keys raw in
            if
              E.route_tab_key view
                ~tab:(keyboard.key = View.Keymap.key_of_name "Tab")
                ~escape:(keyboard.key = View.Keymap.key_of_name "Escape")
                ~modifier:keyboard.is_modifier
            then false
            else if android_chrome && (not synthetic) && (code = 8 || code = 13)
            then (
              delay_android_key view
                (if code = 8 then "Backspace" else "Enter")
                code;
              false)
            else (
              if (not synthetic) && code <> 229 then force_flush view;
              E.observe_selection_origin view View.Domchange.Keyboard;
              true)
        | Dispatch -> true)
    | Composition _ ->
        (match name with
        | ("compositionstart" | "compositionupdate")
          when not (edit_context_active ()) ->
            cancel_timer composition_timer;
            if not (E.input_started view) then force_flush view;
            E.begin_composition view
        | "compositionend" when not (edit_context_active ()) ->
            end_composition view
        | _ -> ());
        true
    | Plain _ when name = "focus" ->
        last_focus := now_ms ();
        !set_selection (selection (E.state view));
        true
    | Plain _ when name = "blur" ->
        (* A blur can precede the delivery of the last native edit. *)
        flush_if_ready view;
        ignore (run_pointer view Pointer.Cancel);
        Option.iter Editor_mobile.end_selection !mobile;
        true
    | Plain _ when name = "selectionchange" ->
        select_changed view;
        true
    | Touch _ when name = "touchcancel" ->
        Option.iter Editor_mobile.touch_cancel !mobile;
        true
    | Plain _ when name = "contextmenu" ->
        Option.iter Editor_mobile.end_selection !mobile;
        true
    | Clipboard raw when name = "paste" ->
        if not (Input.default_prevented raw)
           && not (State.Editor_state.read_only (E.state view))
        then force_flush view;
        true
    | _ -> true
  in
  let with_transfer callback raw =
    Option.fold ~none:false
      ~some:(fun transfer -> callback transfer raw)
      !transfer
  in
  let handle view name event = function
    | Text_input raw when name = "beforeinput" ->
        if not (Input.is_composing raw) then end_composition view;
        let kind = Input.input_type raw in
        if kind = "insertText" || kind = "insertCompositionText" then
          inserting_text :=
            Option.map (fun text -> (text, now_ms ())) (Input.input_data raw);
        (if android_chrome && not (edit_context_active ()) then
           match kind with
           | "deleteContentBackward" -> delay_android_key view "Backspace" 8
           | "deleteContentForward" -> delay_android_key view "Delete" 46
           | "insertParagraph" -> delay_android_key view "Enter" 13
           | _ -> ());
        if browser.ios && kind = "deleteContentForward" then frame_flush view;
        if
          browser.safari && kind = "insertText" && E.input_started view
          && not (edit_context_active ())
        then (
          cancel_timer composition_timer;
          composition_timer :=
            Some
              (set_timeout
                 (fun () ->
                   composition_timer := None;
                   if E.input_ready view then end_composition view)
                 20));
        Option.fold ~none:false
          ~some:(fun ec ->
            Editor_edit_context.active ec
            && Editor_edit_context.handle_beforeinput ec ~pos_from_dom raw)
          !ec
    | Text_input _ when name = "input" ->
        flush_if_ready view;
        false
    | Mouse raw when name = "mousedown" ->
        force_flush view;
        last_focus := neg_infinity;
        let mouse = Input.mouse raw and mods = Input.modifiers raw in
        let range = selection (E.state view) in
        let position = E.pos_at_coords view { Core.x = mouse.x; y = mouse.y } in
        let inside_primary_selection =
          Option.map
            (fun pos -> pos > Range.from range && pos < Range.to_ range)
            position
        in
        run_pointer ~alt:mods.alt view
          (Pointer.Mouse_down
             {
               at = { x = mouse.x; y = mouse.y };
               time_ms = now_ms ();
               button = (if mouse.button = 0 then Primary else Non_primary);
               click =
                 (if mouse.detail <= 1 then Single
                  else if mouse.detail = 2 then Double
                  else Line);
               modifiers =
                 { shift = mods.shift; meta = mods.meta; ctrl = mods.ctrl };
               inside_primary_selection;
               adds_range_override = None;
             })
    | Mouse raw when name = "mousemove" && E.pointer_active view ->
        let mouse = Input.mouse raw in
        run_pointer view
          (Pointer.Mouse_move
             {
               at = { x = mouse.x; y = mouse.y };
               any_button_down = mouse.buttons <> 0;
             })
    | Mouse _ when name = "mouseup" && E.pointer_active view ->
        run_pointer view Pointer.Mouse_up
    | Touch raw when name = "touchstart" ->
        last_touch := now_ms ();
        let at =
          Option.map
            (fun point ->
              { Pointer.x = Input.touch_x point; y = Input.touch_y point })
            (Input.touch_at (Input.target_touches raw) 0)
        in
        run_pointer view (Pointer.Touch_start { time_ms = !last_touch; at })
    | Touch _ when name = "touchmove" -> run_pointer view Pointer.Touch_move
    | Touch _ when name = "touchend" -> run_pointer view Pointer.Touch_end
    | Touch _ when name = "touchcancel" -> run_pointer view Pointer.Touch_cancel
    | Clipboard raw when name = "copy" -> with_transfer Editor_transfer.copy raw
    | Clipboard raw when name = "cut" -> with_transfer Editor_transfer.cut raw
    | Clipboard _ when name = "paste" ->
        E.destroyed view
        || Option.fold ~none:false
             ~some:(with_transfer Editor_transfer.paste_data)
             (Event.get Event.paste event)
    | Drag raw when name = "dragstart" ->
        let handled = with_transfer Editor_transfer.dragstart raw in
        if Option.fold ~none:false ~some:Editor_transfer.is_dragging !transfer
        then ignore (run_pointer view Pointer.Host_drag_started);
        handled
    | Drag raw when name = "dragend" ->
        ignore (run_pointer view Pointer.Cancel);
        with_transfer Editor_transfer.dragend raw
    | Drag raw when name = "dragover" ->
        with_transfer Editor_transfer.dragover raw
    | Drag raw when name = "dragleave" ->
        with_transfer Editor_transfer.dragleave raw
    | Drag raw when name = "drop" -> with_transfer Editor_transfer.drop raw
    | _ -> false
  in
  let input_events =
    {
      names =
        [
          "keydown";
          "keyup";
          "mousedown";
          "mousemove";
          "mouseup";
          "touchstart";
          "touchmove";
          "touchend";
          "touchcancel";
          "contextmenu";
          "beforeinput";
          "input";
          "compositionstart";
          "compositionupdate";
          "compositionend";
          "copy";
          "cut";
          "paste";
          "dragstart";
          "dragend";
          "dragover";
          "dragleave";
          "drop";
          "focus";
          "blur";
          "selectionchange";
        ];
      before;
      handle;
      pointer_active = E.pointer_active;
      same_selection;
      defer_selection =
        (fun () ->
          Option.is_some !input_frame
          || Option.fold ~none:false ~some:Editor_mobile.defer_selection_write
               !mobile);
      before_selection_write =
        (fun dom_focus ->
          Option.iter
            (fun mobile ->
              Editor_mobile.before_selection_write mobile ~dom_focus)
            !mobile);
    }
  in
  let line_at pos = Editor_render.line_element !renderer ~pos in
  let hover_widget_at node = Editor_render.widget_at !renderer node in
  let widget_target node = Editor_render.widget_target !renderer node in
  let host, attach, write_selection =
    bind_host ~root ~editor ~scroller ~content ~input_events ?nonce
      ~last_written_selection ~measure_blocks
      ~position ~hit_test ~caret_rect ~grapheme_rect ~line_direction ~line_at
      ~hover_widget_at ~widget_target ~covered ?vertical_scroller ~destroy ~render ()
  in
  set_selection := write_selection;
  let attach view =
    if (not !disposed) && Option.is_none !attached then (
      attached := Some view;
      (flush_callback := fun () -> flush_if_ready view);
      start_reader ();
      transfer :=
        Some
          (Editor_transfer.create ~root ~editor ~content ~view
             ~flush:(fun () -> force_flush view)
             ());
      mobile :=
        Editor_mobile.create ~content
          ~flush_selection:(fun () -> flush_if_ready view)
          ();
      let measure_context =
        View.Measure.request ~key:(View.Measure.key ()) (fun _ ->
            Option.iter Editor_edit_context.measure !ec)
      in
      let update_formatting next =
        formatting := next;
        defer (fun () -> if E.input_ready view then ignore (E.update view []))
      in
      let selection_rect () =
        match snapshot () with
        | None -> None
        | Some _ ->
            let rect : Dom.element -> Geometry.rect option =
              [%mel.raw
                {| element => {
                   const root = element.getRootNode()
                   const selection = root.getSelection?.() || element.ownerDocument.getSelection()
                   return selection?.rangeCount ? selection.getRangeAt(0).getBoundingClientRect() : undefined
                 } |}]
            in
            rect content
      in
      ec :=
        Editor_edit_context.create ?enable:edit_context ~content
          ~get_state:(fun () -> E.state view)
          ~editable:(editable (E.state view))
          ~apply_edit:(fun edit new_main ->
            ignore
              (E.apply_input_edit view ~new_main ~composition_span_after:None
                 edit))
          ~apply_selection:(fun selection ->
            ignore
              (E.observe_input_selection view
                 (State.Editor_selection.main selection)))
          ~composition_start:(fun () -> E.begin_composition view)
          ~composition_end:(fun () -> E.end_direct_composition view)
          ~set_formatting:update_formatting
          ~char_rect:(fun pos -> Editor_render.coords_for_char !renderer ~pos)
          ~selection_rect ();
      let request_context_measure () =
        if edit_context_active () then
          E.request_measure ~request:measure_context view
      in
      E.observe_input_updates view (function
        | E.Published update ->
            let changes =
              State.Change_set.desc (View.View_update.changes update)
            in
            (native_composition :=
               if not (E.input_started view) then None
               else
                 match !observed_composition with
                 | Some _ as observed -> observed
                 | None when View.View_update.selection_set update -> None
                 | None ->
                     Option.bind !native_composition (fun (from, to_, node) ->
                         let overlap = ref false in
                         State.Change_desc.iter_changed_ranges changes
                           (fun from_a to_a _ _ ->
                             if from_a < to_ && from < to_a then overlap := true);
                         if !overlap then (
                           E.abort_composition view;
                           None)
                         else
                           Some
                             ( State.Change_desc.map_pos changes ~assoc:1 from,
                               State.Change_desc.map_pos changes ~assoc:(-1) to_,
                               node )));
            if View.View_update.doc_changed update then (
              Option.iter
                (fun observer ->
                  if Dom_reader.has_pending observer then (
                    ignore
                      (Dom_reader.flush observer
                         ~state:(View.View_update.start_state update)
                         ());
                    ignoring_dom (fun () -> Editor_render.restore_dom !renderer)))
                !reader;
              Option.iter
                (fun transfer ->
                  if
                    List.exists
                      (fun tr ->
                        State.Transaction.is_user_event tr "input.type")
                      (View.View_update.transactions update)
                  then Editor_transfer.cancel_drag transfer
                  else Editor_transfer.update transfer changes)
                !transfer;
              if !formatting != View.Decoration.none then
                formatting := View.Decoration.map !formatting changes);
            Option.iter
              (fun ec ->
                Editor_edit_context.sync ec
                  ~editable:(editable (View.View_update.state update))
                  update)
              !ec;
            if not (View.View_update.is_empty update) then
              request_context_measure ()
        | Reset ->
            cancel_input_frame ();
            cancel_timer composition_timer;
            cancel_timer pointer_timer;
            last_key := None;
            inserting_text := None;
            last_change := neg_infinity;
            formatting := View.Decoration.none;
            Option.iter Editor_transfer.destroy !transfer;
            transfer :=
              Some
                (Editor_transfer.create ~root ~editor ~content ~view
                   ~flush:(fun () -> force_flush view)
                   ());
            Option.iter Editor_mobile.end_selection !mobile;
            Option.iter
              (fun ec ->
                Editor_edit_context.reset ec ~editable:(editable (E.state view)))
              !ec;
            request_context_measure ());
      attach view;
      Editor_gutter.attach gutter view;
      Editor_layer.attach ~editor ~scroller ~content view;
      request_context_measure ())
  in
  { host; attach; dom_at_pos; pos_from_dom }
