(* Based on CodeMirror View 6.44.2 src/gutter.ts and src/theme.ts.
   Copyright (C) Marijn Haverbeke and contributors. MIT license. *)

module View = Codemirror_ml_view
module State = Codemirror_ml_state
module E = View.Editor_view
module Update = View.View_update
module Gutter = View.Gutter
module Layout = View.Scroll_layout
module Facet = State.Facet

type content = {
  key : string option;
  mount : E.t -> Dom.document -> Dom.node;
  destroy : Dom.node -> unit;
}

type marker = content Gutter.value
type marker_set = content Gutter.marker State.Range_set.t
type side = Before | After

type handler =
  | Handler :
      'kind Input.name
      * ('kind Input.event -> float) option
      * (E.t -> View.Heightmap.block_info -> 'kind Input.event -> bool)
      -> handler

let on ?client_y name handle = Handler (name, client_y, handle)

type widget_marker =
  E.t -> View.Decoration.Widget.t -> View.Heightmap.block_info -> marker option

type config = {
  class_name : string;
  side : side;
  render_empty_elements : bool;
  markers : E.t -> marker_set list;
  line_marker :
    E.t -> View.Heightmap.block_info -> marker list -> marker option;
  widget_marker : widget_marker;
  line_marker_change : E.update -> bool;
  initial_spacer : (E.t -> marker) option;
  update_spacer : marker -> E.update -> marker;
  event_handlers : handler list;
}

let default_config =
  {
    class_name = "";
    side = Before;
    render_empty_elements = false;
    markers = (fun _ -> []);
    line_marker = (fun _ _ _ -> None);
    widget_marker = (fun _ _ _ -> None);
    line_marker_change = (fun _ -> false);
    initial_spacer = None;
    update_spacer = (fun spacer _ -> spacer);
    event_handlers = [];
  }

let configs : (config, config list) Facet.t = Facet.define_list ()
let line_classes : (marker_set, marker_set list) Facet.t = Facet.define_list ()

let widget_classes : (widget_marker, widget_marker list) Facet.t =
  Facet.define_list ()

let unfixed = Facet.define ~combine:(List.exists Fun.id) ()
let facet view facet = State.Editor_state.facet (E.state view) facet

type style

external style : Dom.element -> style = "style" [@@mel.get]

external set_property : style -> string -> string -> unit = "setProperty"
[@@mel.send]

let css element name value = set_property (style element) name value
let px value = Printf.sprintf "%.12gpx" value
let node = Dom.node_of_element
let class_name element value = Dom.set_attribute element "class" value

let remove node =
  Option.iter (fun parent -> Dom.remove_child parent node) (Dom.parent node)

let stylesheet =
  let rule selector declarations =
    ( selector,
      Some (List.map (fun (k, v) -> (k, Style_mod.Value v)) declarations) )
  in
  lazy
    (Result.get_ok
       (Style_mod.create
          [
            rule ".cm-scroller > .cm-gutters"
              [
                ("display", "flex");
                ("flex-shrink", "0");
                ("height", "100%");
                ("box-sizing", "border-box");
                ("z-index", "200");
                ("background-color", "#f5f5f5");
                ("color", "#6c6c6c");
              ];
            rule ".cm-gutters-before" [ ("inset-inline-start", "0") ];
            rule ".cm-gutters-after" [ ("inset-inline-end", "0") ];
            rule ".cm-gutters > .cm-gutter"
              [
                ("display", "flex !important");
                ("flex-direction", "column");
                ("flex-shrink", "0");
                ("box-sizing", "border-box");
                ("min-height", "100%");
                ("overflow", "hidden");
              ];
            rule ".cm-gutter > .cm-gutterElement"
              [ ("box-sizing", "border-box"); ("flex-shrink", "0") ];
            rule ".cm-lineNumbers > .cm-gutterElement"
              [
                ("padding", "0 3px 0 5px");
                ("min-width", "20px");
                ("text-align", "right");
                ("white-space", "nowrap");
              ];
            rule ".cm-gutter > .cm-activeLineGutter"
              [ ("background-color", "#e2f2ff") ];
          ]))

type rendered_marker = { marker : marker; dom : Dom.node option }

type row = {
  element : Dom.element;
  mutable height : float;
  mutable above : float;
  mutable marks : rendered_marker list;
}

let row document =
  let element = Dom.create_element document "div" in
  class_name element "cm-gutterElement";
  { element; height = -1.; above = 0.; marks = [] }

let destroy_marker { marker; dom } =
  match ((State.Range_value.payload marker).content, dom) with
  | Some content, Some dom ->
      Fun.protect
        ~finally:(fun () -> remove dom)
        (fun () -> content.destroy dom)
  | _ -> ()

let destroy_row row =
  remove (node row.element);
  List.iter destroy_marker row.marks;
  row.marks <- []

let sync_row document view row ~height ~above markers =
  if row.height <> height then (
    row.height <- height;
    css row.element "height" (px height));
  if row.above <> above then (
    row.above <- above;
    css row.element "margin-top" (if above = 0. then "" else px above));
  let equal old next = State.Range_value.equal old.marker next in
  let rec all_equal old next =
    match (old, next) with
    | [], [] -> true
    | old :: olds, next :: rest -> equal old next && all_equal olds rest
    | _ -> false
  in
  if all_equal row.marks markers then false
  else
    let rec matching marker = function
      | [] -> None
      | item :: rest ->
          if equal item marker then Some (item, rest) else matching marker rest
    in
    let rec drop_until keep = function
      | [] -> ()
      | item :: rest ->
          if item != keep then (
            destroy_marker item;
            drop_until keep rest)
    in
    let rec sync old = function
      | [] ->
          List.iter destroy_marker old;
          []
      | marker :: rest -> (
          match matching marker old with
          | Some (kept, remaining) ->
              drop_until kept old;
              kept :: sync remaining rest
          | None ->
              let dom =
                Option.map
                  (fun content ->
                    let child = content.mount view document in
                    let before = List.find_map (fun item -> item.dom) old in
                    Dom.insert_before (node row.element) child ~before;
                    child)
                  (State.Range_value.payload marker).content
              in
              { marker; dom } :: sync old rest)
    in
    row.marks <- sync row.marks markers;
    class_name row.element (Gutter.row_class markers);
    true

type column = {
  config : config;
  element : Dom.element;
  listeners : Input.subscription list;
  spacer : row option;
  mutable markers : marker_set list;
  mutable rows : row list;
}

let rect element : Layout.rect =
  let box = Geometry.element_box element in
  {
    top = Geometry.top box;
    bottom = Geometry.bottom box;
    left = Geometry.left box;
    right = Geometry.right box;
  }

let listen view content column (Handler (name, client_y, handle)) =
  let column_node = node column in
  let rec direct_child target =
    match Dom.parent target with
    | Some parent when Dom.same_node parent column_node -> Dom.as_element target
    | Some parent when not (Dom.same_node target column_node) ->
        direct_child parent
    | _ -> None
  in
  Input.listen (Dom.target_of_node column_node) name (fun event ->
      let target = Option.bind (Input.target event) Dom.node_of_target in
      let row_bounds = Option.map rect (Option.bind target direct_child) in
      if Option.is_some row_bounds || Option.is_some client_y then
        let document_top = (rect content).top +. E.document_padding_top view in
        let client_y =
          Option.fold ~none:document_top ~some:(fun read -> read event) client_y
        in
        let height = Gutter.event_height ~document_top ~row_bounds ~client_y in
        if handle view (E.line_block_at_height view height) event then
          Input.prevent_default event)

let make_column document view content (config : config) =
  let markers = config.markers view in
  let element = Dom.create_element document "div" in
  class_name element
    (if config.class_name = "" then "cm-gutter"
     else "cm-gutter " ^ config.class_name);
  let spacer =
    Option.map
      (fun initial ->
        let spacer = row document in
        ignore
          (sync_row document view spacer ~height:0. ~above:0. [ initial view ]);
        css spacer.element "visibility" "hidden";
        css spacer.element "pointer-events" "none";
        Dom.append_child (node element) (node spacer.element);
        spacer)
      config.initial_spacer
  in
  let listeners =
    List.map (listen view content element) config.event_handlers
  in
  { config; element; listeners; spacer; markers; rows = [] }

let destroy_column column =
  List.iter Input.remove column.listeners;
  remove (node column.element);
  Option.iter destroy_row column.spacer;
  List.iter destroy_row column.rows;
  column.rows <- []

let sync_column document view column ~viewport_from ~padding_top ~scale_y
    ~line_classes ~widget_classes blocks =
  let config : content Gutter.config =
    {
      markers = column.markers;
      line_marker = column.config.line_marker view;
      widget_marker = column.config.widget_marker view;
      render_empty_elements = column.config.render_empty_elements;
    }
  in
  let wanted =
    Gutter.rows config ~viewport_from ~padding_top ~scale_y ~line_classes
      ~widget_classes blocks
  in
  let marker_change = ref false in
  let rec sync previous = function
    | [] ->
        if previous <> [] then marker_change := true;
        List.iter destroy_row previous;
        []
    | (wanted : content Gutter.row) :: rest ->
        let current, remaining =
          match previous with
          | current :: remaining -> (current, remaining)
          | [] ->
              let current = row document in
              Dom.append_child (node column.element) (node current.element);
              (current, [])
        in
        if
          sync_row document view current ~height:wanted.height
            ~above:wanted.above wanted.markers
        then marker_change := true;
        current :: sync remaining rest
  in
  column.rows <- sync column.rows wanted;
  !marker_change

type host = {
  root : Dom.root;
  scroller : Dom.element;
  content : Dom.element;
  nonce : Js.String.t option;
  mutable view : E.t option;
}

type mounted = {
  host : host;
  document : Dom.document;
  before : Dom.element;
  mutable after : Dom.element option;
  mutable configurations : config list;
  mutable columns : column list;
  mutable viewport : View.View_host.range;
  mutable fixed : bool;
  mutable min_height : float;
}

let make_group document side =
  let element = Dom.create_element document "div" in
  class_name element
    (match side with
    | Before -> "cm-gutters cm-gutters-before"
    | After -> "cm-gutters cm-gutters-after");
  Dom.set_attribute element "aria-hidden" "true";
  element

let style_group element ~fixed ~height =
  css element "position" (if fixed then "sticky" else "");
  css element "min-height" (px height)

let group (mounted : mounted) = function
  | Before -> mounted.before
  | After -> (
      match mounted.after with
      | Some element -> element
      | None ->
          let element = make_group mounted.document After in
          style_group element ~fixed:mounted.fixed ~height:mounted.min_height;
          Dom.append_child (node mounted.host.scroller) (node element);
          mounted.after <- Some element;
          element)

let reconcile_columns mounted view configurations =
  let previous = mounted.columns in
  let existing config =
    List.find_opt (fun column -> column.config == config) previous
  in
  List.iter
    (fun column ->
      if not (List.exists (( == ) column.config) configurations) then
        destroy_column column)
    previous;
  mounted.columns <-
    List.map
      (fun config ->
        match existing config with
        | Some column -> column
        | None -> make_column mounted.document view mounted.host.content config)
      configurations;
  mounted.configurations <- configurations;
  let before = ref (Dom.first_child (node mounted.before)) in
  let after =
    ref (Option.bind mounted.after (fun elt -> Dom.first_child (node elt)))
  in
  List.iter
    (fun column ->
      let parent = node (group mounted column.config.side) in
      let next =
        match column.config.side with Before -> before | After -> after
      in
      let child = node column.element in
      match !next with
      | Some current when Dom.same_node current child ->
          next := Dom.next_sibling child
      | _ -> Dom.insert_before parent child ~before:!next)
    mounted.columns

let sync_rows mounted view ~detach =
  let viewport = E.viewport view in
  let padding_top = E.document_padding_top view and scale_y = E.scale_y view in
  let blocks = E.viewport_line_blocks view in
  let line_classes = facet view line_classes in
  let widget_classes =
    List.map (fun provider -> provider view) (facet view widget_classes)
  in
  let sync () =
    List.fold_left
      (fun changed column ->
        let next =
          sync_column mounted.document view column ~viewport_from:viewport.from
            ~padding_top ~scale_y ~line_classes ~widget_classes blocks
        in
        changed || next)
      false mounted.columns
  in
  if detach then (
    let before = node mounted.before in
    let after = Option.map node mounted.after in
    let scroller = node mounted.host.scroller in
    let following = Dom.next_sibling before in
    remove before;
    Option.iter remove after;
    Fun.protect
      ~finally:(fun () ->
        Dom.insert_before scroller before ~before:following;
        Option.iter (Dom.append_child scroller) after)
      sync)
  else sync ()

let update_column document view update (viewport : View.View_host.range) column
    =
  let previous = column.markers in
  column.markers <- column.config.markers view;
  let spacer_changed =
    match column.spacer with
    | Some ({ marks = [ { marker; _ } ]; _ } as spacer) ->
        let next = column.config.update_spacer marker update in
        sync_row document view spacer ~height:0. ~above:0. [ next ]
    | _ -> false
  in
  let from = viewport.from and to_ = viewport.to_ in
  let rows_changed =
    (not (State.Range_set.equal ~from ~to_ previous column.markers))
    || column.config.line_marker_change update
  in
  (spacer_changed, rows_changed)

let update_mounted mounted view update =
  let configurations = facet view configs in
  let configs_changed = configurations != mounted.configurations in
  if configs_changed then reconcile_columns mounted view configurations;
  let viewport = E.viewport view in
  let spacer_changed, rows_changed =
    List.fold_left
      (fun (spacer, rows) column ->
        let next_spacer, next_rows =
          update_column mounted.document view update viewport column
        in
        (spacer || next_spacer, rows || next_rows))
      (false, false) mounted.columns
  in
  let previous = Update.start_state update and current = Update.state update in
  let line_classes_changed () =
    not
      (State.Range_set.equal ~from:viewport.from ~to_:viewport.to_
         (State.Editor_state.facet previous line_classes)
         (State.Editor_state.facet current line_classes))
  in
  let markers_changed =
    if
      configs_changed || rows_changed
      || Update.viewport_changed update
      || Update.geometry_changed update
      || line_classes_changed ()
      || State.Editor_state.facet previous widget_classes
         != State.Editor_state.facet current widget_classes
    then
      let interval (range : View.View_host.range) : View.Layer.interval =
        { from = range.from; to_ = range.to_ }
      in
      sync_rows mounted view
        ~detach:
          (Update.viewport_changed update
          && Gutter.detach_for_sync
               ~before:(interval mounted.viewport)
               ~after:(interval viewport))
    else false
  in
  mounted.viewport <- viewport;
  let fixed = not (facet view unfixed) in
  let min_height = E.content_height view /. E.scale_y view in
  if mounted.fixed <> fixed || mounted.min_height <> min_height then (
    mounted.fixed <- fixed;
    mounted.min_height <- min_height;
    let apply element = style_group element ~fixed ~height:min_height in
    apply mounted.before;
    Option.iter apply mounted.after);
  if configs_changed || spacer_changed || markers_changed then
    E.request_measure view

type ('key, 'value) weak_map

external weak_map : unit -> ('key, 'value) weak_map = "WeakMap" [@@mel.new]

external weak_get : ('key, 'value) weak_map -> 'key -> 'value option = "get"
[@@mel.send] [@@mel.return undefined_to_opt]

external weak_set : ('key, 'value) weak_map -> 'key -> 'value -> unit = "set"
[@@mel.send]

external weak_delete : ('key, 'value) weak_map -> 'key -> bool = "delete"
[@@mel.send]

let hosts : (E.t, host) weak_map = weak_map ()

type instance = { mutable mounted : mounted option }

let ensure_mounted instance view =
  match instance.mounted with
  | Some _ -> ()
  | None ->
      Option.iter
        (fun host ->
          let document = Dom.document_of_root host.root in
          let before = make_group document Before in
          let fixed = not (facet view unfixed) in
          let min_height = E.content_height view /. E.scale_y view in
          let mounted =
            {
              host;
              document;
              before;
              after = None;
              configurations = [];
              columns = [];
              viewport = E.viewport view;
              fixed;
              min_height;
            }
          in
          instance.mounted <- Some mounted;
          Style_mod_dom.mount host.root ?nonce:host.nonce
            [ Lazy.force stylesheet ];
          style_group before ~fixed ~height:min_height;
          Dom.insert_before (node host.scroller) (node before)
            ~before:(Some (node host.content));
          reconcile_columns mounted view (facet view configs);
          ignore (sync_rows mounted view ~detach:false);
          E.request_measure view)
        (weak_get hosts view)

let plugin =
  let spec =
    {
      View.View_plugin.default_spec with
      update =
        (fun instance update ->
          let view = Update.view update in
          match instance.mounted with
          | Some mounted -> update_mounted mounted view update
          | None -> ensure_mounted instance view);
      destroy =
        (fun instance ->
          Option.iter
            (fun mounted ->
              remove (node mounted.before);
              Option.iter (fun group -> remove (node group)) mounted.after;
              List.iter destroy_column mounted.columns)
            instance.mounted;
          instance.mounted <- None);
    }
  in
  E.Plugin.define ~spec (fun view () ->
      let instance = { mounted = None } in
      ensure_mounted instance view;
      instance)

let gutters ~fixed =
  State.Extension.group
    [ E.Plugin.extension plugin; Facet.of_ unfixed (not fixed) ]

let gutter config =
  let config = { config with side = config.side } in
  State.Extension.group [ gutters ~fixed:true; Facet.of_ configs config ]

let gutter_if ~deps ~enabled config =
  State.Extension.group
    [
      gutters ~fixed:true;
      Facet.compute_n configs deps (fun state -> if enabled state then [ config ] else []);
    ]

let line_number_markers : (marker_set, marker_set list) Facet.t =
  Facet.define_list ()

let number_kind =
  let equal left right =
    match (left.Gutter.content, right.Gutter.content) with
    | Some left, Some right -> left.key = right.key
    | _ -> false
  in
  State.Range_value.create_kind ~equal

let number_marker text =
  let content =
    {
      key = Some text;
      mount =
        (fun _ document ->
          Dom.node_of_text (Dom.create_text document (Utf16.of_js_string text)));
      destroy = (fun _ -> ());
    }
  in
  Gutter.marker ~kind:number_kind ~content ()

let spacer view =
  let doc = State.Editor_state.doc (E.state view) in
  number_marker (string_of_int (Gutter.max_line_number (State.Text.lines doc)))

let line_numbers =
  gutter
    {
      default_config with
      class_name = "cm-lineNumbers";
      markers = (fun view -> facet view line_number_markers);
      line_marker =
        (fun view block markers ->
          let doc = State.Editor_state.doc (E.state view) in
          let line_number_at pos = (State.Text.line_at doc pos).number in
          Gutter.line_number ~line_number_at ~format:string_of_int block markers
          |> Option.map number_marker);
      initial_spacer = Some spacer;
      update_spacer = (fun _ update -> spacer (Update.view update));
    }

let highlight_active_line =
  let highlighter = Gutter.active_line_highlighter () in
  Facet.compute line_classes [ Facet.doc; Facet.selection ] (fun state ->
      let doc = State.Editor_state.doc state in
      Gutter.active_lines highlighter
        ~line_start_at:(fun pos -> (State.Text.line_at doc pos).from)
        (State.Editor_state.selection state))

let host ~root ~scroller ~content ?nonce () =
  { root; scroller; content; nonce; view = None }

let attach host view =
  if Option.is_none host.view && not (E.destroyed view) then (
    host.view <- Some view;
    weak_set hosts view host;
    Option.iter
      (fun instance -> ensure_mounted instance view)
      (E.plugin view plugin))

let covered host =
  let covered view =
    Option.bind (E.plugin view plugin) (fun instance ->
        Option.bind instance.mounted (fun mounted ->
            if (not mounted.fixed) || mounted.columns = [] then None
            else
              let direction =
                match E.text_direction view with
                | View.Bidi.Ltr -> Layout.Ltr
                | Rtl -> Rtl
              in
              Gutter.covered_margins ~active:true ~fixed:true ~direction
                ~before:(node mounted.before, rect mounted.before)
                ~after:(Option.map rect mounted.after)))
  in
  Option.to_list (Option.bind host.view covered)

let release host =
  Option.iter (fun view -> ignore (weak_delete hosts view)) host.view;
  host.view <- None
