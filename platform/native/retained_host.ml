module View = Codemirror_ml_view
module State = Codemirror_ml_state
module G = Geometry
module Layout = Retained_layout

type insets = {
  panel_top : float;
  panel_bottom : float;
  gutter_before : float;
  gutter_after : float;
}

type paint =
  | Glyph of G.range
  | Selection
  | Caret
  | Surface of int

type draw = { rect : G.rect; paint : paint }

type 'a layout = {
  fake : 'a Fake_host.t;
  flow : 'a Layout.t;
  base : ('a, 'a Fake_host.node) Host.t;
  shaper : Layout_shaper.t;
  insets : insets;
  mutable gutter_width_units : int;
  scale : G.point;
  direction : G.direction;
  mutable wrapping : bool;
  mutable bounds : G.rect;
  mutable offset : G.point;
  mutable alive : bool;
  mutable tiles : 'a Fake_host.node Editor_render.Mounted.t list;
  mutable gap_heights : float list;
  mutable tab_size : int;
}

type 'a t = {
  layout : 'a layout;
  host : ('a, 'a Fake_host.node) Host.t;
  editor : View.Editor_view.t;
}

let width (r : G.rect) = r.right -. r.left
let height (r : G.rect) = r.bottom -. r.top

let validate_bounds ~scale ~insets (r : G.rect) =
  let positive x = Float.is_finite x && x > 0. in
  let nonnegative x = Float.is_finite x && x >= 0. in
  if not (List.for_all Float.is_finite [ r.left; r.top; r.right; r.bottom ]
          && positive scale.G.x && positive scale.y
          && List.for_all nonnegative
               [ insets.panel_top; insets.panel_bottom;
                 insets.gutter_before; insets.gutter_after ]
          && positive ((width r /. scale.x) -. insets.gutter_before -. insets.gutter_after)
          && positive ((height r /. scale.y) -. insets.panel_top -. insets.panel_bottom))
  then invalid_arg "Retained_host: invalid bounds, scale or insets"

let scrollport t : G.rect =
  let available = (width t.bounds /. t.scale.x) -. t.insets.gutter_after in
  let automatic =
    min (available /. 2.)
      (float_of_int t.gutter_width_units *. t.shaper.metrics.average_char_width)
  in
  let before = max t.insets.gutter_before automatic in
  let left, right =
    match t.direction with
    | G.Left_to_right -> (before, t.insets.gutter_after)
    | Right_to_left -> (t.insets.gutter_after, before)
  in
  { left = t.bounds.left +. (left *. t.scale.x);
    right = t.bounds.right -. (right *. t.scale.x);
    top = t.bounds.top +. (t.insets.panel_top *. t.scale.y);
    bottom = t.bounds.bottom -. (t.insets.panel_bottom *. t.scale.y) }

let layout_width t = width (scrollport t) /. t.scale.x

let origin t =
  let r = scrollport t in
  { G.x = r.left -. (t.offset.x *. t.scale.x);
    y = r.top -. (t.offset.y *. t.scale.y) }

let transform (anchor : G.point) (scale : G.point) (r : G.rect) : G.rect =
  { left = anchor.x +. (r.left *. scale.x);
    right = anchor.x +. (r.right *. scale.x);
    top = anchor.y +. (r.top *. scale.y);
    bottom = anchor.y +. (r.bottom *. scale.y) }

let client t r = transform (origin t) t.scale r

let contains (r : G.rect) (p : G.point) =
  p.x >= r.left && p.x < r.right && p.y >= r.top && p.y < r.bottom

let intersect (a : G.rect) (b : G.rect) =
  let rect =
    { G.left = max a.left b.left; top = max a.top b.top;
      right = min a.right b.right; bottom = min a.bottom b.bottom }
  in
  if width rect > 0. && height rect > 0. then Some rect else None

let max_offset t =
  let r = scrollport t and size = Layout.size t.flow in
  { G.x = max 0. (size.x -. (width r /. t.scale.x));
    y = max 0. (size.y -. (height r /. t.scale.y)) }

let move t (delta : G.point) =
  let old = t.offset and limit = max_offset t in
  let axis off delta max_ =
    if Float.is_nan delta then off else min max_ (max 0. (off +. delta))
  in
  let x = axis old.x delta.x limit.x and y = axis old.y delta.y limit.y in
  t.offset <- { x; y };
  { G.x = x -. old.x; y = y -. old.y }

let viewport t () =
  if not t.alive then None
  else
    Some
      { G.visible = scrollport t; document_origin = origin t; scale = t.scale;
        content_width = layout_width t; content_height = (Layout.size t.flow).y;
        padding_top = 0.; padding_bottom = 0.; direction = t.direction;
        wrapping = t.wrapping }

let caret t affinity pos = Option.map (client t) (Layout.caret t.flow affinity pos)

let range_rects t (range : G.range) =
  if range.from = range.to_ then Option.to_list (caret t Neutral range.from)
  else List.map (client t) (Layout.range_rects t.flow range)

let hit t precision (p : G.point) =
  if not (Float.is_finite p.x && Float.is_finite p.y) then None
  else if precision = G.Precise && not (contains (scrollport t) p) then None
  else
    let o = origin t in
    Layout.hit_test t.flow { x = (p.x -. o.x) /. t.scale.x;
                             y = (p.y -. o.y) /. t.scale.y }

let geometry t =
  let check node = ignore (Fake_host.node_id t.fake node) in
  { G.font_metrics = (fun node -> check node; Some t.shaper.metrics);
    measure_text =
      (fun node (run : G.text_run) ->
        check node;
        let rows =
          t.shaper.shape ~direction:run.direction ~tab_size:t.tab_size
            ~wrap_width:None ~first_x:0. run.text
        in
        let advance =
          Array.fold_left
            (fun width (row : Layout_shaper.row) -> max width row.advance)
            0. rows
        in
        Some { G.advance; height = t.shaper.metrics.text_height });
    viewport = viewport t;
    hit_test = hit t;
    caret_rect = caret t;
    grapheme_rect = (fun pos -> Option.map (client t) (Layout.grapheme t.flow pos));
    rect_for_range =
      (fun range ->
        match range_rects t range with
        | [] -> None
        | first :: rest -> Some (List.fold_left Layout.union first rest));
    visual_rows =
      (fun node ->
        Option.map
          (fun rows ->
            Array.to_list rows
            |> List.map (fun (row : _ Layout.row) ->
                let clusters =
                  Array.fold_right
                    (fun (cell : _ Layout.cell) rest ->
                      match cell.piece with
                      | Text ->
                          let cluster = cell.cluster in
                          { cluster with rect = client t cluster.rect } :: rest
                      | Widget _ | Gap _ -> rest)
                    row.cells []
                in
                { G.range = row.range; rect = client t row.rect; clusters }))
          (Layout.line_rows t.flow node));
    scroll_targets =
      (fun () ->
        if not t.alive then []
        else
          let max_offset = max_offset t in
          [ { G.element = Some (t.base.surface.root Surface.Content);
              bounds = scrollport t; scale = t.scale; offset = (fun () -> t.offset);
              min_offset = { x = 0.; y = 0. }; max_offset; scroll_by = move t;
              scroll_x = max_offset.x > 0.; scroll_y = max_offset.y > 0.;
              stop_at_boundary = true } ]) }

let region t slot =
  let body = scrollport t and bounds = t.bounds in
  let gutter side =
    let left = side = (t.direction = G.Left_to_right) in
    if left then { body with left = bounds.left; right = body.left }
    else { body with left = body.right; right = bounds.right }
  in
  match slot with
  | Surface.Content | Layer _ -> body
  | Panel `Top -> { bounds with bottom = body.top }
  | Panel `Bottom -> { bounds with top = body.bottom }
  | Gutter `Before -> gutter true
  | Gutter `After -> gutter false
  | Tooltip | External _ -> bounds

let place_in t (parent : G.rect) rect =
  transform { x = parent.left; y = parent.top } t.scale rect

let root_slots =
  [ Surface.Panel `Top; Panel `Bottom; Gutter `Before; Gutter `After;
    Layer `Below; Layer `Above; Tooltip ]

let surface t =
  let base = t.base.surface in
  let content = base.root Surface.Content in
  let slots =
    List.map (fun slot -> (base.root slot, slot)) root_slots
  in
  let placement = Fake_host.placement t.fake in
  let rec external_rect node =
    match List.find_opt (fun (root, _) -> base.same root node) slots with
    | Some (_, slot) -> Some (region t slot)
    | None ->
        Option.bind (base.parent node) external_rect
        |> Option.map (fun (outer : G.rect) ->
               match placement node with
               | None -> outer
               | Some rect -> place_in t outer rect)
  in
  { base with rect =
      (fun node ->
        if base.same node content then Some (scrollport t)
        else
          match base.rect node with
          | Some rect -> Some (client t rect)
          | None -> external_rect node) }

let reflow t =
  Layout.update t.flow ~width:(layout_width t) ~tab_size:t.tab_size
    ~wrapping:t.wrapping t.tiles;
  ignore (move t { x = 0.; y = 0. })

let after_render t (request : View.View_host.render) tiles =
  let tab_size = State.Editor_state.tab_size request.state in
  let gutter_width_units = Editor_gutter.width_units request.state in
  let gap_heights =
    List.filter_map
      (fun tile ->
        match Editor_render.Mounted.content tile with
        | View.Tile.Gap _ ->
            let node = Editor_render.Mounted.node tile in
            Option.map height (Fake_host.placement t.fake node)
        | Line _ | Mark _ | Text _ | Widget _ | Buffer _ | Break | Block_wrapper _ ->
            None)
      tiles
  in
  if tiles != t.tiles || gap_heights <> t.gap_heights || tab_size <> t.tab_size
     || gutter_width_units <> t.gutter_width_units
  then (
    t.tiles <- tiles;
    t.gap_heights <- gap_heights;
    t.tab_size <- tab_size;
    t.gutter_width_units <- gutter_width_units;
    reflow t)

let create ~bounds ?(scale = { G.x = 1.; y = 1. })
    ?(insets = { panel_top = 0.; panel_bottom = 0.; gutter_before = 0.; gutter_after = 0. })
    ?(direction = G.Left_to_right) ?wrapping
    ?(shaper = Layout_shaper.monospace ~advance:7. ~line_height:14.)
    ?(widget_size = fun _ -> { G.x = 0.; y = shaper.metrics.line_height })
    ?clock ?request_focus ?keyboard_platform ?clipboard ?widgets ?state ?doc
    ?selection ?extensions ?scroll_to () =
  validate_bounds ~scale ~insets bounds;
  let fake = Fake_host.create ?clipboard () in
  let base = Fake_host.host fake in
  let initial_wrapping = Option.value wrapping ~default:false in
  let width = width bounds /. scale.x -. insets.gutter_before -. insets.gutter_after in
  let flow =
    Layout.create fake ~shaper ~widget_size ~direction ~wrapping:initial_wrapping
      ~width
  in
  let layout =
    { fake; flow; base; shaper; scale; insets; gutter_width_units = 0; bounds; direction;
      wrapping = initial_wrapping;
      offset = { x = 0.; y = 0. }; alive = true; tiles = []; gap_heights = [];
      tab_size = 4 }
  in
  let input =
    match request_focus with
    | None -> base.input
    | Some request_focus ->
        { base.input with
          request_focus =
            (fun node ~prevent_scroll ->
              if base.surface.same node (base.surface.root Surface.Content)
              then request_focus ~prevent_scroll
              else base.input.request_focus node ~prevent_scroll) }
  in
  let host =
    { Host.clock = Option.value clock ~default:base.clock; input;
      geometry = geometry layout; surface = surface layout }
  in
  let binding, bind_input =
    Editor_host.bind_retained ?widgets ?keyboard_platform ~native_text_input:true
      ~after_render:(after_render layout) host
  in
  let destroy () =
    layout.alive <- false;
    Fun.protect ~finally:(fun () ->
        layout.tiles <- [];
        layout.gap_heights <- [];
        Layout.clear flow)
      binding.destroy
  in
  let editor =
    let doc = Option.map (fun text -> State.Change_set.Text text) doc in
    let set_attributes ~editor ~content =
      binding.set_attributes ~editor ~content;
      if Option.is_none wrapping then (
        let next =
          match List.assoc_opt "class" content with
          | Some classes ->
              List.mem "cm-lineWrapping" (String.split_on_char ' ' classes)
          | None -> false
        in
        if next <> layout.wrapping then (
          layout.wrapping <- next;
          reflow layout))
    in
    View.Editor_view.create ?state ?doc ?selection ?extensions ?scroll_to
      ~host:{ binding with destroy; set_attributes } ()
  in
  bind_input editor;
  { layout; host; editor }

let editor t = t.editor
let host t = t.host
let children t = Fake_host.children t.layout.fake
let node_id t = Fake_host.node_id t.layout.fake
let selection_rects t = range_rects t.layout
let surrounding_text t = Fake_host.surrounding_text t.layout.fake
let emit t ?route ?target ?related_target ?default_prevented event =
  Fake_host.emit t.layout.fake ~time_ms:(t.host.clock.now_ms ()) ?route ?target
    ?related_target ?default_prevented event
let run_frame t = Fake_host.run_frame t.layout.fake
let advance_to t = Fake_host.advance_to t.layout.fake

let resize t ~bounds =
  let layout = t.layout in
  validate_bounds ~scale:layout.scale ~insets:layout.insets bounds;
  if layout.alive && layout.bounds <> bounds then (
    layout.bounds <- bounds;
    reflow layout;
    View.Editor_view.request_measure t.editor)

let scroll_by t delta =
  if not t.layout.alive then { G.x = 0.; y = 0. }
  else
    let moved = move t.layout delta in
    if moved.x <> 0. || moved.y <> 0. then ignore (emit t Input.Scrolled);
    moved

let snapshot t =
  let l = t.layout in
  if not l.alive then []
  else
    let clip = scrollport l in
    let draws = ref [] in
    let paint clip paint rect =
      Option.iter (fun rect -> draws := { rect; paint } :: !draws)
        (intersect rect clip)
    in
    let draw_slot slot =
      let clip = region l slot in
      let root = t.host.surface.root slot in
      let rec walk outer node =
        let rect =
          match Fake_host.placement l.fake node with
          | None -> outer
          | Some placement ->
              let rect = place_in l outer placement in
              paint clip (Surface (node_id t node)) rect;
              rect
        in
        List.iter (walk rect) (children t node)
      in
      List.iter (walk clip) (children t root)
    in
    let selection =
      View.Editor_view.state t.editor |> State.Editor_state.selection
      |> State.Editor_selection.ranges
    in
    let range s : G.range =
      { from = State.Selection_range.from s; to_ = State.Selection_range.to_ s }
    in
    draw_slot (Layer `Below);
    List.iter (fun s ->
        if not (State.Selection_range.is_empty s) then
          List.iter (paint clip Selection) (selection_rects t (range s))) selection;
    List.iter (fun (node, rect) ->
        paint clip (Surface (node_id t node)) (client l rect))
      (Layout.block_widgets l.flow);
    Array.iter (fun (row : _ Layout.row) ->
        let box = client l row.rect in
        if box.bottom > clip.top && box.top < clip.bottom then
          Array.iter (fun (cell : _ Layout.cell) ->
              match cell.piece with
              | Text ->
                  let r = client l cell.cluster.rect in
                  (* Leave one logical pixel of inset when the cell permits. *)
                  let x = if width r > 2. *. l.scale.x then l.scale.x else 0. in
                  let y = if height r > 2. *. l.scale.y then l.scale.y else 0. in
                  paint clip (Glyph cell.cluster.range)
                    { left = r.left +. x; right = r.right -. x;
                      top = r.top +. y; bottom = r.bottom -. y }
              | Widget node -> paint clip (Surface (node_id t node)) (client l cell.cluster.rect)
              | Gap _ -> ()) row.cells) (Layout.rows l.flow);
    List.iter (fun s ->
        if State.Selection_range.is_empty s then
          let affinity =
            match State.Selection_range.assoc s with
            | n when n < 0 -> G.Before
            | 0 -> Neutral
            | _ -> After
          in
          Option.iter (fun (r : G.rect) ->
              paint clip Caret { r with right = r.left +. l.scale.x })
            (caret l affinity (State.Selection_range.head s))) selection;
    draw_slot (Layer `Above);
    draw_slot (Gutter `Before);
    draw_slot (Gutter `After);
    draw_slot (Panel `Top);
    draw_slot (Panel `Bottom);
    draw_slot Tooltip;
    List.rev !draws

let pixel_at draws p =
  List.fold_left
    (fun top draw -> if contains draw.rect p then Some draw.paint else top)
    None draws
