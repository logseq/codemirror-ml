module View = Codemirror_ml_view
module Core = View.View_host
module Event = View.View_event
module E = View.Editor_view
module Range = Codemirror_ml_state.Selection_range
module U = Codemirror_ml_state.Utf16
module Keymap = View.Keymap
module Overlay = View.Overlay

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

external set_timeout : Dom.window -> (unit -> unit) -> float -> int = "setTimeout"
[@@mel.send]

external clear_timeout : Dom.window -> int -> unit = "clearTimeout"
[@@mel.send]

external defer : (unit -> unit) -> unit = "queueMicrotask"
external inner_width : Dom.window -> float = "innerWidth" [@@mel.get]
external inner_height : Dom.window -> float = "innerHeight" [@@mel.get]
external offset_width : Dom.element -> float = "offsetWidth" [@@mel.get]
external offset_height : Dom.element -> float = "offsetHeight" [@@mel.get]
external client_width : Dom.element -> float = "clientWidth" [@@mel.get]
external client_height : Dom.element -> float = "clientHeight" [@@mel.get]
external client_left : Dom.element -> float = "clientLeft" [@@mel.get]
external client_top : Dom.element -> float = "clientTop" [@@mel.get]
external scroll_height : Dom.element -> float = "scrollHeight" [@@mel.get]
external is_connected : Dom.node -> bool = "isConnected" [@@mel.get]
type navigator
external navigator : Dom.window -> navigator = "navigator" [@@mel.get]
external platform : navigator -> string = "platform" [@@mel.get]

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

let sync_attributes element previous next =
  List.iter
    (fun (name, _) ->
      if not (List.mem_assoc name next) then Dom.remove_attribute element name)
    previous;
  List.iter
    (fun (name, value) ->
      if List.assoc_opt name previous <> Some value then
        Dom.set_attribute element name value)
    next

let to_dom text =
  match Utf16.of_code_units (U.to_code_units text) with
  | Ok text -> text
  | Error _ -> invalid_arg "Editor_host overlay text"

let keyboard raw : Keymap.event =
  let { Input.alt; ctrl; meta; shift } = Input.modifiers raw in
  let key = Input.key raw |> Utf16.to_code_units |> U.of_code_units |> Keymap.key_of_utf16 in
  let code = Input.key_code raw in
  { key; modifiers = { alt; ctrl; meta; shift }; base_key = None;
    shifted_key = None; is_modifier = code >= 16 && code <= 20 || code = 91 || code = 92 }

let keyboard_platform = function
  | None -> Keymap.Other
  | Some window ->
      let value = platform (navigator window) in
      if String.starts_with ~prefix:"Mac" value then Keymap.Mac
      else if String.starts_with ~prefix:"Win" value then Keymap.Windows
      else if String.starts_with ~prefix:"Linux" value then Keymap.Linux
      else Keymap.Other

let add_shared_event event = function
  | Keyboard raw when Event.name event = "keydown" ->
      Event.add Event.keyboard (keyboard raw) event
  | Mouse raw ->
      let add key =
        let { Input.x; y; button; _ } = Input.mouse raw in
        Event.add key { Event.x; y; button } event
      in
      (match Event.name event with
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

let bind_overlays ~root ~editor ~scroller ~content ~caret_rect ~on_blur =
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
            if not (Input.default_prevented raw) then handled raw (run (keyboard raw))))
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

let bind ~root ~editor ~scroller ~content ?(measure_blocks = fun _ -> [])
    ?(position = fun ~assoc:_ _ -> None) ?(hit_test = fun ~precise:_ _ -> None)
    ?caret_rect ?(grapheme_rect = fun _ -> None)
    ?(line_direction = fun _ -> None) ?covered ?scroll_into_view
    ?(destroy = fun () -> ()) ?nonce ~render () =
  let document = Dom.document_of_root root in
  let window = Dom.window document in
  let scratch = lazy (Geometry.scratch document) in
  let node = Dom.node_of_element content in
  let content_target = Dom.target_of_node node in
  let event_target name =
    if name = "scroll" then Dom.target_of_node (Dom.node_of_element scroller)
    else content_target
  in
  let editor_attrs = ref [] and content_attrs = ref [] in
  let subscriptions = Hashtbl.create 12 in
  let disposed = ref false in
  let view = ref None in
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
        let payload = wrap raw in
        let event =
          Event.create
            ~default_prevented:(Input.default_prevented raw)
            (event_key name) payload
        in
        add_shared_event event payload;
        if E.handle_event view event then Input.prevent_default raw;
        if Event.propagation_stopped event then Input.stop_propagation raw
  in
  let subscribe name =
    let target = event_target name in
    let on event wrap = Input.listen target event (deliver name wrap) in
    match name with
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
            Option.iter E.request_measure !view))
      window
  in
  let read_layout () =
    match (window, Dom.parent node) with
    | Some window, Some _ when is_connected node ->
        let content_box = view_rect (Geometry.element_box content) in
        let scroll_box = view_rect (Geometry.element_box scroller) in
        let ratio measured offset =
          if measured > 0. && offset > 0. then measured /. offset else 1.
        in
        let sx =
          ratio (content_box.right -. content_box.left) (offset_width content)
        in
        let sy =
          ratio (content_box.bottom -. content_box.top) (offset_height content)
        in
        let scroll_sx =
          ratio (scroll_box.right -. scroll_box.left) (offset_width scroller)
        in
        let scroll_sy =
          ratio (scroll_box.bottom -. scroll_box.top) (offset_height scroller)
        in
        let scroll_left =
          scroll_box.left +. (client_left scroller *. scroll_sx)
        in
        let scroll_top = scroll_box.top +. (client_top scroller *. scroll_sy) in
        let viewport : Core.rect =
          {
            left = max 0. scroll_left;
            top = max 0. scroll_top;
            right =
              min (inner_width window)
                (scroll_left +. (client_width scroller *. scroll_sx));
            bottom =
              min (inner_height window)
                (scroll_top +. (client_height scroller *. scroll_sy));
          }
        in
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
  let set_selection range =
    match Selection.get root with
    | Some selection
      when has_focus ()
           || Option.fold ~none:false
                ~some:(Selection.is_inside content)
                (Selection.read selection) -> (
        let head = Range.head range and anchor = Range.anchor range in
        let assoc = Range.assoc range in
        match position ~assoc head with
        | Some focus when head = anchor -> Selection.collapse selection focus
        | Some focus -> (
            match position ~assoc:(if anchor < head then 1 else -1) anchor with
            | Some anchor_point ->
                Selection.set selection ~anchor:anchor_point ~focus
                  ~direction:(if anchor <= head then Forward else Backward)
            | None -> ())
        | None -> ())
    | _ -> ()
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
        Editor_scroll.apply ?covered ~scroller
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
  let render_overlays, has_overlay_focus, overlay_rect, destroy_overlays =
    bind_overlays ~root ~editor ~scroller ~content ~caret_rect
      ~on_blur:(fun () ->
        Option.iter (fun view -> ignore (E.handle_event view (Event.plain "blur"))) !view)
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
              let id = set_timeout window callback delay_ms in
              fun () -> clear_timeout window id);
      defer;
      now_ms;
      read_layout;
      measure_blocks;
      render;
      render_overlays;
      overlay_rect;
      compare_text = Some (compare_text ());
      mount_styles = (fun styles -> if styles <> [] then Style_mod_dom.mount root ?nonce styles);
      set_attributes =
        (fun ~editor:outer ~content:inner ->
          sync_attributes editor !editor_attrs outer;
          sync_attributes content !content_attrs inner;
          editor_attrs := outer;
          content_attrs := inner);
      set_selection;
      set_event_names;
      has_focus;
      has_overlay_focus;
      keyboard_platform = keyboard_platform window;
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
          Option.iter Input.remove resize;
          Hashtbl.iter
            (fun _ subscription -> Input.remove subscription)
            subscriptions;
          Hashtbl.clear subscriptions;
          destroy_overlays ();
          destroy ());
    }
  in
  let bind_view editor =
    if (not !disposed) && Option.is_none !view then (
      view := Some editor;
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
            rule ".cm-content .cm-widgetBuffer"
              [
                ("vertical-align", "text-top");
                ("height", "1em");
                ("width", "0");
                ("display", "inline");
              ];
          ]))

type caret_position

external caret_node : caret_position -> Dom.node = "offsetNode" [@@mel.get]
external caret_offset : caret_position -> int = "offset" [@@mel.get]

external caret_range_start : Geometry.scratch -> Dom.node = "startContainer"
[@@mel.get]

external caret_range_offset : Geometry.scratch -> int = "startOffset"
[@@mel.get]

external caret_position_at :
  Dom.document -> float -> float -> caret_position option
  = "caretPositionFromPoint"
[@@mel.send] [@@mel.return null_to_opt]

external caret_range_at :
  Dom.document -> float -> float -> Geometry.scratch option
  = "caretRangeFromPoint"
[@@mel.send] [@@mel.return null_to_opt]

let has_caret_position : Dom.document -> bool =
  [%mel.raw
    {| document => typeof document.caretPositionFromPoint == "function" |}]

let has_caret_range : Dom.document -> bool =
  [%mel.raw {| document => typeof document.caretRangeFromPoint == "function" |}]

let caret_at document x y =
  if has_caret_position document then
    Option.map
      (fun position ->
        { Dom.node = caret_node position; offset = caret_offset position })
      (caret_position_at document x y)
  else if has_caret_range document then
    Option.map
      (fun range ->
        {
          Dom.node = caret_range_start range;
          offset = caret_range_offset range;
        })
      (caret_range_at document x y)
  else None

type retained = {
  host : Core.t;
  attach : E.t -> unit;
  dom_at_pos : pos:int -> side:int -> Dom.point option;
  pos_from_dom : Dom.point -> int option;
}

let bind_retained ~root ~editor ~scroller ~content ?widgets ?covered ?nonce () =
  Style_mod_dom.mount root ?nonce [ Lazy.force base_style ];
  add_class (class_list scroller) "cm-scroller";
  let document = Dom.document_of_root root in
  let window = Dom.window document in
  let make_renderer () = Editor_render.create ?widgets ~root:content () in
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
    Editor_render.set_gap_heights !renderer ~height:(fun ~from ~to_ ->
        let gap = request.gap_rect ~from ~to_ in
        gap.bottom -. gap.top);
    changed
  in
  let dom_at_pos ~pos ~side = Editor_render.dom_at_pos !renderer ~pos ~side in
  let pos_from_dom point = Editor_render.pos_from_dom !renderer point in
  let position ~assoc pos = dom_at_pos ~pos ~side:assoc in
  let hit_test ~precise:_ (p : Core.point) =
    Option.bind (caret_at document p.x p.y) (fun point ->
        Option.map
          (fun pos ->
            { Core.pos; assoc = (if point.offset > 0 then -1 else 1) })
          (pos_from_dom point))
  in
  let caret_rect ~assoc pos =
    Option.map view_rect
      (Editor_render.coords_at_pos !renderer ~pos ~side:assoc ())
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
          (Editor_render.line_element !renderer ~pos))
  in
  let measure_blocks (range : Core.range) =
    Editor_render.measure_visible_line_heights !renderer ~from:range.from
      ~to_:range.to_
  in
  let host, attach =
    bind ~root ~editor ~scroller ~content ~measure_blocks ~position ~hit_test
      ~caret_rect ~grapheme_rect ~line_direction ?covered ~destroy ?nonce ~render ()
  in
  { host; attach; dom_at_pos; pos_from_dom }
