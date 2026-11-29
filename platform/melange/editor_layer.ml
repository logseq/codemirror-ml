(* Adapted from CodeMirror View 6.44.2 layer.ts, draw-selection.ts, and theme.ts,
   MIT licensed. *)
module View = Codemirror_ml_view
module State = Codemirror_ml_state
module E = View.Editor_view
module U = View.View_update
module Layer = View.Layer
module Draw = View.Draw_selection

type style

external element_style : Dom.element -> style = "style" [@@mel.get]

external set_property : style -> string -> string -> unit = "setProperty"
[@@mel.send]

let set_style element = set_property (element_style element)
let px value = Js.Float.toString value ^ "px"

type 'marker marker_ops = {
  equal : 'marker -> 'marker -> bool;
  draw : Dom.document -> 'marker -> Dom.element;
  update : old:'marker -> next:'marker -> Dom.element -> bool;
}

let adjust_rectangle (marker : Layer.rectangle) element =
  let css = set_style element in
  css "left" (px marker.left);
  css "top" (px marker.top);
  Option.iter (fun width -> css "width" (px width)) marker.width;
  css "height" (px marker.height)

let rectangle =
  {
    equal = Layer.equal_rectangle;
    draw =
      (fun document (marker : Layer.rectangle) ->
        let element = Dom.create_element document "div" in
        Dom.set_attribute element "class" marker.class_name;
        adjust_rectangle marker element;
        element);
    update =
      (fun ~old ~next element ->
        let can_update = Layer.can_update_rectangle ~old ~next in
        if can_update then adjust_rectangle next element;
        can_update);
  }

type 'marker config = {
  key : Layer.order_key;
  placement : Layer.placement;
  class_name : string option;
  update_on_document_render : bool;
  mount : Dom.element -> E.t -> unit;
  update : E.update -> Dom.element -> bool;
  destroy : Dom.element -> E.t -> unit;
  marker_ops : 'marker marker_ops;
  markers : E.t -> 'marker list;
}

type config_entry = Config : 'marker config -> config_entry

let configs : (config_entry, config_entry list) State.Facet.t =
  State.Facet.define_list ()

let extension ~placement ?class_name ?(update_on_document_render = true)
    ?(mount = fun _ _ -> ()) ?(update = fun _ _ -> false)
    ?(destroy = fun _ _ -> ()) ~marker_ops ~markers () =
  let key = Layer.order_key () in
  State.Extension.group
    [
      Layer.register_order key;
      State.Facet.of_ configs
        (Config
           {
             key;
             placement;
             class_name;
             update_on_document_render;
             mount;
             update;
             destroy;
             marker_ops;
             markers;
           });
    ]

type browser

let classify : Dom.document -> browser =
  [%mel.raw
    {| doc => {
      const nav = doc.defaultView?.navigator
      const agent = nav?.userAgent || ""
      const ios = /Apple Computer/.test(nav?.vendor || "") &&
        (new RegExp("Mobile/[A-Za-z0-9_]+").test(agent) || nav.maxTouchPoints > 2)
      return {
        ios,
        webkit: !!doc.documentElement && "webkitFontSmoothing" in doc.documentElement.style,
        gecko153: new RegExp("gecko/[0-9]+", "i").test(agent) &&
                  new RegExp("Firefox/153(?:[^0-9]|$)").test(agent)
      }
    } |}]

external is_ios : browser -> bool = "ios" [@@mel.get]
external is_webkit : browser -> bool = "webkit" [@@mel.get]
external is_gecko_153 : browser -> bool = "gecko153" [@@mel.get]

let style_module =
  let entries declarations =
    List.map (fun (name, value) -> (name, Style_mod.Value value)) declarations
  in
  let rule selector declarations = (selector, Some (entries declarations)) in
  let blink name =
    ( "@keyframes " ^ name,
      Some
        [
          ("0%", Style_mod.Rules []);
          ("50%", Style_mod.Rules (entries [ ("opacity", "0") ]));
          ("100%", Style_mod.Rules []);
        ] )
  in
  let cursor = ".cm-editor.cm-focused > .cm-scroller > .cm-cursorLayer" in
  let background =
    "> .cm-scroller > .cm-selectionLayer .cm-selectionBackground"
  in
  let surface mode =
    ".cm-editor[data-cm-draw-selection" ^ mode ^ "] .cm-content"
  in
  let native_overlay =
    ".cm-editor[data-cm-draw-selection]:not([data-cm-draw-selection='ios']) \
     .cm-content"
  in
  let native_clear mode value =
    let line = surface mode ^ " .cm-line" in
    rule
      (line ^ "::selection, " ^ line ^ " ::selection")
      [ ("background-color", value ^ " !important") ]
  in
  lazy
    (Result.get_ok
       (Style_mod.create
          [
            rule ".cm-editor > .cm-scroller > .cm-layer"
              [
                ("user-select", "none");
                ("position", "absolute");
                ("left", "0");
                ("top", "0");
                ("contain", "size style");
              ];
            rule ".cm-editor > .cm-scroller > .cm-layer > *"
              [ ("position", "absolute") ];
            rule (".cm-editor " ^ background) [ ("background", "#d9d9d9") ];
            rule
              (".cm-editor.cm-focused " ^ background)
              [ ("background", "#d7d4f0") ];
            rule (".cm-editor.cm-dark " ^ background) [ ("background", "#222") ];
            rule
              (".cm-editor.cm-dark.cm-focused " ^ background)
              [ ("background", "#233") ];
            rule ".cm-editor .cm-cursorLayer" [ ("pointer-events", "none") ];
            rule cursor [ ("animation", "steps(1) cm-blink 1.2s infinite") ];
            blink "cm-blink";
            blink "cm-blink2";
            rule ".cm-editor .cm-cursor"
              [
                ("border-left", "1.2px solid black");
                ("margin-left", "-0.6px");
                ("pointer-events", "none");
                ("display", "none");
              ];
            rule ".cm-editor.cm-dark .cm-cursor"
              [ ("border-left-color", "#ddd") ];
            rule (cursor ^ " .cm-cursor") [ ("display", "block") ];
            rule ".cm-editor .cm-selectionHandle"
              [ ("background-color", "currentColor"); ("width", "1.5px") ];
            rule
              ".cm-editor .cm-selectionHandle-start::before, .cm-editor \
               .cm-selectionHandle-end::before"
              [
                ("content", "\"\"");
                ("background-color", "inherit");
                ("border-radius", "50%");
                ("width", "8px");
                ("height", "8px");
                ("position", "absolute");
                ("left", "-3.25px");
              ];
            rule ".cm-editor .cm-selectionHandle-start::before"
              [ ("top", "-8px") ];
            rule ".cm-editor .cm-selectionHandle-end::before"
              [ ("bottom", "-8px") ];
            rule
              (surface "" ^ ", " ^ surface "" ^ " .cm-line")
              [ ("caret-color", "transparent !important") ];
            rule
              (surface "" ^ " :focus")
              [ ("caret-color", "initial !important") ];
            native_clear "='default'" "transparent";
            native_clear "='gecko153'" "#ffffff01";
            rule
              (native_overlay ^ " :focus::selection, " ^ native_overlay
             ^ " :focus ::selection")
              [ ("background-color", "Highlight !important") ];
          ]))

let styles () = Lazy.force style_module

type surface = {
  editor : Dom.element;
  scroller : Dom.element;
  content : Dom.element;
  document : Dom.document;
  browser : browser;
}

type 'marker mounted = {
  config : 'marker config;
  element : Dom.element;
  request :
    (E.t, (View.View_host.point * 'marker list) option) View.Measure.request;
  dispose : unit -> unit;
  active : bool ref;
}

type entry = Entry : 'marker mounted -> entry

let detach node =
  Option.iter (fun parent -> Dom.remove_child parent node) (Dom.parent node)

let set_order (mounted : _ mounted) state =
  let index = Layer.order_index state mounted.config.key in
  let depth = Layer.z_index mounted.config.placement ~index in
  set_style mounted.element "z-index" (string_of_int depth)

let mount surface view config =
  let element = Dom.create_element surface.document "div" in
  let node = Dom.node_of_element element in
  let classes =
    "cm-layer"
    :: ((if config.placement = Above then [ "cm-layer-above" ] else [])
       @ Option.to_list config.class_name)
  in
  Dom.set_attribute element "class" (String.concat " " classes);
  Dom.set_attribute element "aria-hidden" "true";
  Dom.append_child (Dom.node_of_element surface.scroller) node;
  let active = ref true in
  let drawn = ref Layer.empty in
  let scale = ref ({ x = 1.; y = 1. } : View.View_host.point) in
  let dispose () =
    if !active then (
      active := false;
      drawn := Layer.empty;
      match config.destroy element view with
      | () -> detach node
      | exception exn ->
          detach node;
          raise exn)
  in
  let reconcile =
    let ops = config.marker_ops in
    Layer.reconcile ~equal:ops.equal ~update:ops.update
      ~draw:(fun marker ~before ->
        let child = ops.draw surface.document marker in
        Dom.insert_before node
          (Dom.node_of_element child)
          ~before:(Option.map Dom.node_of_element before);
        child)
      ~remove:(fun element ->
        Dom.remove_child node (Dom.node_of_element element))
  in
  let write sample view =
    match sample with
    | Some ((next_scale : View.View_host.point), markers) when !active -> (
        try
          if !scale <> next_scale then (
            scale := next_scale;
            set_style element "transform"
              ("scale("
              ^ Js.Float.toString (1. /. next_scale.x)
              ^ ", "
              ^ Js.Float.toString (1. /. next_scale.y)
              ^ ")"));
          let next = reconcile !drawn markers in
          if is_webkit surface.browser && next != !drawn then
            set_style element "display" (if markers = [] then "none" else "");
          drawn := next
        with exn ->
          (try dispose ()
           with cleanup -> E.report_exception view "layer destroy" cleanup);
          raise exn)
    | _ -> ()
  in
  let request =
    View.Measure.request ~key:(View.Measure.key ()) ~write (fun view ->
        if !active then Some (E.layout_scale view, config.markers view)
        else None)
  in
  let mounted = { config; element; request; dispose; active } in
  set_order mounted (E.state view);
  (try config.mount element view
   with exn ->
     detach node;
     raise exn);
  E.request_measure ~request view;
  mounted

let draw_selection_attribute = "data-cm-draw-selection"

let selection_configs surface =
  let ios = is_ios surface.browser in
  let blink = ref Draw.Initial in
  let set_blink_rate state element =
    set_style element "animation-duration"
      (string_of_int (Draw.config state).cursor_blink_rate ^ "ms")
  in
  let markers get view =
    let state = E.state view in
    let geometry =
      Editor_layer_geometry.read ~editor:surface.editor
        ~scroller:surface.scroller ~content:surface.content view
    in
    get ~ios (Draw.config state) geometry (State.Editor_state.selection state)
  in
  let backgrounds view =
    let selection = State.Editor_state.selection (E.state view) in
    if
      List.for_all State.Selection_range.is_empty
        (State.Editor_selection.ranges selection)
    then []
    else markers Draw.backgrounds view
  in
  let base =
    {
      key = Draw.background_order;
      placement = Below;
      class_name = Some "cm-selectionLayer";
      update_on_document_render = true;
      mount = (fun _ _ -> ());
      destroy = (fun _ _ -> ());
      update =
        (fun update _ ->
          Draw.selection_changed ~doc_changed:(U.doc_changed update)
            ~selection_set:(U.selection_set update)
            ~viewport_changed:(U.viewport_changed update)
            ~config_changed:
              (Draw.config (U.start_state update)
              <> Draw.config (U.state update)));
      marker_ops = rectangle;
      markers = backgrounds;
    }
  in
  let cursor =
    {
      base with
      key = Draw.cursor_order;
      placement = Above;
      class_name = Some "cm-cursorLayer";
      markers = markers Draw.cursors;
      mount =
        (fun element view ->
          blink := Draw.Initial;
          set_blink_rate (E.state view) element);
      update =
        (fun update element ->
          let selection_set = U.selection_set update in
          if selection_set then (
            blink := Draw.next_blink ~selection_transaction:true !blink;
            set_style element "animation-name"
              (match !blink with Blink_again -> "cm-blink2" | _ -> "cm-blink"));
          let config_changed =
            Draw.config (U.start_state update) <> Draw.config (U.state update)
          in
          if config_changed then set_blink_rate (U.state update) element;
          Draw.cursor_changed ~doc_changed:(U.doc_changed update) ~selection_set
            ~config_changed);
    }
  in
  [ Config cursor; Config base ]

type lifecycle = {
  view : E.t;
  surface : surface;
  selection_configs : config_entry list;
  mutable mounted : entry list;
}

let protect view context f =
  try f () with exn -> E.report_exception view context exn

let sync lifecycle view =
  let state = E.state view in
  let surface = lifecycle.surface in
  let wanted = State.Editor_state.facet state configs in
  let wanted =
    if Draw.enabled state then (
      let mode =
        if is_ios surface.browser then "ios"
        else if is_gecko_153 surface.browser then "gecko153"
        else "default"
      in
      Dom.set_attribute surface.editor draw_selection_attribute mode;
      lifecycle.selection_configs @ wanted)
    else (
      Dom.remove_attribute surface.editor draw_selection_attribute;
      wanted)
  in
  let index (Config config) = Layer.order_index state config.key in
  let wanted = List.sort (fun a b -> Int.compare (index a) (index b)) wanted in
  let existing = lifecycle.mounted in
  let keep key =
    List.exists
      (fun (Config config) -> Layer.same_order_key key config.key)
      wanted
  in
  List.iter
    (fun (Entry layer) ->
      if not (keep layer.config.key) then
        protect view "layer destroy" layer.dispose)
    existing;
  lifecycle.mounted <-
    List.filter_map
      (fun (Config config) ->
        match
          List.find_opt
            (fun (Entry layer) ->
              Layer.same_order_key layer.config.key config.key)
            existing
        with
        | Some _ as existing -> existing
        | None -> (
            try Some (Entry (mount surface view config))
            with exn ->
              E.report_exception view "layer mount" exn;
              None))
      wanted

let plugin =
  let update lifecycle update =
    let view = U.view update in
    let state = U.state update and before = U.start_state update in
    let order_changed = Layer.order_changed before state in
    let previous = lifecycle.mounted in
    if order_changed then sync lifecycle view;
    List.iter
      (fun (Entry layer as entry) ->
        if !(layer.active) then (
          if order_changed then set_order layer state;
          if
            (not order_changed)
            || List.exists (fun old -> entry == old) previous
          then (
            try
              if
                Layer.needs_measure
                  ~update_requested:(layer.config.update update layer.element)
                  ~geometry_changed:(U.geometry_changed update)
              then E.request_measure ~request:layer.request view
            with exn ->
              protect view "layer destroy" layer.dispose;
              E.report_exception view "layer update" exn)))
      lifecycle.mounted
  in
  let doc_view_update lifecycle view =
    List.iter
      (fun (Entry layer) ->
        if !(layer.active) && layer.config.update_on_document_render then
          E.request_measure ~request:layer.request view)
      lifecycle.mounted
  in
  View.View_plugin.define
    (fun view surface ->
      let lifecycle =
        {
          view;
          surface;
          selection_configs = selection_configs surface;
          mounted = [];
        }
      in
      sync lifecycle view;
      lifecycle)
    {
      View.View_plugin.default_spec with
      update;
      doc_view_update;
      destroy =
        (fun lifecycle ->
          Dom.remove_attribute lifecycle.surface.editor draw_selection_attribute;
          List.iter
            (fun (Entry layer) ->
              protect lifecycle.view "layer destroy" layer.dispose)
            lifecycle.mounted;
          lifecycle.mounted <- []);
    }

let attach ~editor ~scroller ~content view =
  match Dom.owner_document (Dom.node_of_element scroller) with
  | None -> ()
  | Some document ->
      let surface =
        { editor; scroller; content; document; browser = classify document }
      in
      ignore (E.attach_host_plugin view plugin surface)
