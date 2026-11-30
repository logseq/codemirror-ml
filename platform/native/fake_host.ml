type 'custom node = 'custom Fake_surface.node

type transfer = {
  capability : Input.transfer;
  actions : Input.drag_action list ref;
}

let format_table entries =
  let values = Hashtbl.create (List.length entries) in
  List.iter (fun (format, text) -> Hashtbl.replace values format text) entries;
  values

let make_clipboard entries =
  let formats = ref (format_table entries) in
  { Input.read_format = (fun format -> Hashtbl.find_opt !formats format);
    replace = (fun entries -> formats := format_table entries; Ok ()) }

let make_transfer ?(files = []) entries =
  let values = format_table entries in
  let actions = ref [] in
  let capability =
    { Input.read = Hashtbl.find_opt values;
      write = (fun format text -> Hashtbl.replace values format text; Ok ());
      files;
      set_drag_actions = (fun allowed -> actions := allowed) }
  in
  { capability; actions }

let transfer t = t.capability
let drag_actions t = !(t.actions)

let empty_geometry () =
  { Geometry.font_metrics = (fun _ -> None); measure_text = (fun _ _ -> None);
    viewport = (fun () -> None); hit_test = (fun _ _ -> None);
    caret_rect = (fun _ _ -> None); grapheme_rect = (fun _ -> None);
    rect_for_range = (fun _ -> None); visual_rows = (fun _ -> None);
    scroll_targets = (fun () -> []) }

type 'custom listener =
  'custom node Input.delivery -> Input.disposition

type 'custom t = {
  scheduler : Fake_clock.t;
  clock : Clock.t;
  surface : 'custom Fake_surface.t;
  mutable geometry : 'custom node Geometry.t;
  mutable listener : 'custom listener option;
  mutable focus : Input.focus;
  mutable focused_node : 'custom node option;
  mutable last_focus_request : ('custom node * bool) option;
  mutable selection : Geometry.selection option;
  mutable editable : bool;
  mutable surrounding_text : Input.surrounding_text option;
  capture : (int, 'custom node) Hashtbl.t;
  clipboard : Input.clipboard;
}

let create ?clipboard () =
  let scheduler = Fake_clock.create () in
  let clipboard = match clipboard with Some clipboard -> clipboard | None -> make_clipboard [] in
  { scheduler; clock = Fake_clock.capability scheduler; surface = Fake_surface.create ();
    geometry = empty_geometry (); listener = None;
    focus = { content_focused = false; window_focused = true };
    focused_node = None; last_focus_request = None; selection = None; editable = true;
    surrounding_text = None; capture = Hashtbl.create 4;
    clipboard }

let listen t callback =
  if Option.is_some t.listener then invalid_arg "Fake_host already has an input listener";
  t.listener <- Some callback;
  let unlink = ref (Some (fun () -> t.listener <- None)) in
  fun () ->
    match !unlink with
    | None -> ()
    | Some remove ->
        unlink := None;
        remove ()

let check_live t = Fake_surface.check_live t.surface

let dispatch t delivery =
  match t.listener with
  | Some listener -> listener delivery
  | None -> Input.pass

let pointer_target t release target (pointer : Input.pointer) =
  let captured = Hashtbl.find_opt t.capture pointer.pointer_id in
  if release then Hashtbl.remove t.capture pointer.pointer_id;
  match captured with Some _ -> captured | None -> target

let emit t ?time_ms ?(route = Input.Direct) ?target ?related_target ?(default_prevented = false) event =
  Option.iter (check_live t) target;
  Option.iter (check_live t) related_target;
  let target =
    match event with
    | Input.Focus_changed focus ->
        t.focus <- focus;
        t.focused_node <- target;
        target
    | Selection_changed change -> t.selection <- change.selection; target
    | Pointer (Move, pointer) -> pointer_target t false target pointer
    | Pointer ((Up | Cancel | Capture_lost), pointer) -> pointer_target t true target pointer
    | _ -> target
  in
  dispatch t { Input.event; route; target; related_target; default_prevented;
               time_ms = Option.value time_ms ~default:(t.clock.now_ms ()) }

let request_focus t node ~prevent_scroll =
  check_live t node;
  t.last_focus_request <- Some (node, prevent_scroll);
  let content = Fake_surface.root t.surface Surface.Content in
  let content_focused = node == content in
  if t.focus.content_focused <> content_focused ||
     not (Option.exists (fun previous -> previous == node) t.focused_node) then
    ignore (emit t ~target:node (Focus_changed { t.focus with content_focused }))

let capture_pointer t node pointer_id =
  check_live t node;
  Hashtbl.replace t.capture pointer_id node;
  Ok ()

let release t (surface : (_, _) Surface.t) node =
  surface.release node;
  if Option.exists (fun focused -> focused == node) t.focused_node then
    t.focused_node <- None;
  Hashtbl.filter_map_inplace
    (fun _ owner -> if node == owner then None else Some owner) t.capture;
  match t.last_focus_request with
  | Some (target, _) when target == node -> t.last_focus_request <- None
  | _ -> ()

let host t =
  let surface = Fake_surface.capability t.surface in
  let geometry =
    { Geometry.font_metrics = (fun node -> t.geometry.font_metrics node);
      measure_text = (fun node run -> t.geometry.measure_text node run);
      viewport = (fun () -> t.geometry.viewport ());
      hit_test = (fun precision point -> t.geometry.hit_test precision point);
      caret_rect = (fun affinity pos -> t.geometry.caret_rect affinity pos);
      grapheme_rect = (fun pos -> t.geometry.grapheme_rect pos);
      rect_for_range = (fun range -> t.geometry.rect_for_range range);
      visual_rows = (fun node -> t.geometry.visual_rows node);
      scroll_targets = (fun () -> t.geometry.scroll_targets ()) }
  in
  let input =
    { Input.listen = listen t; focus = (fun () -> t.focus);
      request_focus = request_focus t; selection = (fun () -> t.selection);
      set_selection = (fun selection -> t.selection <- selection);
      set_editable = (fun editable -> t.editable <- editable);
      set_surrounding_text = (fun text -> t.surrounding_text <- text);
      owns_selection = (fun () -> Option.is_some t.selection);
      capture_pointer = capture_pointer t; release_pointer = Hashtbl.remove t.capture;
      clipboard = t.clipboard }
  in
  { Host.clock = t.clock; geometry; input; surface = { surface with release = release t surface } }

let advance_to t = Fake_clock.advance_to t.scheduler
let run_frame t = Fake_clock.run_frame t.scheduler
let set_geometry t geometry = t.geometry <- geometry
let node_id t node = Fake_surface.node_id t.surface node

let zero = { Geometry.x = 0.; y = 0. }

let clamp limits value =
  match limits with
  | None -> 0.
  | Some (low, high) -> Float.max low (Float.min high value)

let validate_limits = function
  | Some (low, high) when not (Float.is_finite low && Float.is_finite high && low <= high) ->
      invalid_arg "Fake_host scroll limits must be finite and ordered"
  | _ -> ()

let scroll_target ?element ?(initial = zero) ?(stop_at_boundary = false)
    ~bounds ~scale ~x ~y () =
  validate_limits x;
  validate_limits y;
  let normalize (point : Geometry.point) =
    { Geometry.x = clamp x point.x; y = clamp y point.y }
  in
  let offset = ref (normalize initial) in
  let scroll_by (delta : Geometry.point) =
    let previous = !offset in
    let next = normalize { x = previous.x +. delta.x; y = previous.y +. delta.y } in
    offset := next;
    { Geometry.x = next.x -. previous.x; y = next.y -. previous.y }
  in
  let limits = Option.value ~default:(0., 0.) in
  let min_x, max_x = limits x and min_y, max_y = limits y in
  { Geometry.element; bounds; scale; offset = (fun () -> !offset);
    min_offset = { x = min_x; y = min_y }; max_offset = { x = max_x; y = max_y };
    scroll_by; scroll_x = Option.is_some x; scroll_y = Option.is_some y; stop_at_boundary }

let children t = Fake_surface.children t.surface
let content t = Fake_surface.content t.surface
let attributes t = Fake_surface.attributes t.surface
let placement t = Fake_surface.placement t.surface
let set_rect t = Fake_surface.set_rect t.surface
let editable t = t.editable
let surrounding_text t = t.surrounding_text
let last_focus_request t = t.last_focus_request

let file t ?mime_type ~delay_ms ~name result =
  { Input.name; mime_type;
    read_text = (fun callback -> t.clock.set_timeout ~delay_ms (fun () -> callback result)) }
