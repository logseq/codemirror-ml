module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Native = Codemirror_ml_native
module Merge = Codemirror_merge

type node =
  | Text of State.Utf16.t
  | Element of {
      tag : string;
      attributes : (string * string) list;
      children : node list;
      on_mouse_down : (unit -> bool) option;
      on_click : (unit -> bool) option;
    }
  | Reveal of { placeholder : node; content : unit -> node list }

type ('custom, 'handle) pane = {
  editor_node : 'handle option;
  widgets : ('custom, 'handle) Native.Editor_render.widgets option;
  render_widget : block:bool -> node -> 'custom;
  native : ('custom, 'handle) Native.Host.t;
}

let pane ?editor_node ?widgets ~render_widget native =
  { editor_node; widgets; render_widget; native }

let rec bind_actions resolve : Merge.Merge_widget.node -> node = function
  | Text text -> Text text
  | Element { tag; attributes; children; on_mouse_down; on_click } ->
      let run action () =
        Option.fold ~none:false
          ~some:(fun (view, pos) -> action view ~pos)
          (resolve ())
      in
      Element
        {
          tag;
          attributes;
          children = List.map (bind_actions resolve) children;
          on_mouse_down = Option.map run on_mouse_down;
          on_click = Option.map run on_click;
        }
  | Reveal { placeholder; content } ->
      Reveal
        {
          placeholder = bind_actions resolve placeholder;
          content =
            (fun () ->
              match resolve () with
              | None -> []
              | Some _ -> List.map (bind_actions resolve) (content ()));
        }

let bind pane =
  let current = ref None and layout = ref None and disposed = ref false in
  let gutter = Gutter_surface.create pane.native.surface in
  let positioned_widget ~block ~position widget =
    let resolve () =
      match !current with
      | Some view when not (View.Editor_view.destroyed view) ->
          Option.map (fun pos -> (view, pos)) (position ())
      | _ -> None
    in
    Option.map
      (fun (description, _) ->
        pane.render_widget ~block (bind_actions resolve description))
      (Merge.Merge_widget.describe widget)
  in
  let inner, bind_input =
    Native.Editor_host.bind_retained ?editor_node:pane.editor_node
      ?widgets:pane.widgets ~positioned_widget pane.native
  in
  let read_layout () =
    let sample = inner.read_layout () in
    layout := sample;
    sample
  in
  let update_gutter view = Gutter_surface.update gutter ~layout:!layout view in
  let render (request : View.View_host.render) =
    if Option.is_none request.changes then layout := None;
    let changed = inner.render request in
    let gutter_changed = Option.fold ~none:false ~some:update_gutter !current in
    changed || gutter_changed
  in
  let destroy () =
    if not !disposed then (
      disposed := true;
      current := None;
      Fun.protect ~finally:inner.destroy (fun () ->
          Gutter_surface.destroy gutter))
  in
  let attach view =
    current := Some view;
    bind_input view;
    ignore (update_gutter view)
  in
  ({ inner with read_layout; render; destroy }, attach)

let mount_unified pane ~state =
  let host, attach = bind pane in
  let mount view =
    match attach view with
    | () -> view
    | exception exn ->
        ignore (View.Editor_view.destroy view);
        raise exn
  in
  match View.Editor_view.create ~state ~host () with
  | view -> mount view
  | exception exn ->
      host.destroy ();
      raise exn

type split_host = {
  request_frame : (unit -> unit) -> unit -> unit;
  geometry : Merge.Merge_state.side -> Merge.Merge_view.geometry option;
  set_orientation : Merge.Merge_view.orientation -> unit;
  render_controls : Merge.Merge_view.control list option -> unit;
  destroy : unit -> unit;
}

let mount_split ?config ~host ~a:(pane_a, a) ~b:(pane_b, b) () =
  let host_a, attach_a = bind pane_a and host_b, attach_b = bind pane_b in
  let outer_destroyed = ref false in
  let destroy () =
    if not !outer_destroyed then (
      outer_destroyed := true;
      host.destroy ())
  in
  let merge_host : Merge.Merge_view.host =
    {
      a = host_a;
      b = host_b;
      request_frame = host.request_frame;
      geometry = host.geometry;
      set_orientation = host.set_orientation;
      render_controls = host.render_controls;
      destroy;
    }
  in
  match Merge.Merge_view.create ?config ~host:merge_host ~a ~b () with
  | merge -> (
      match
        attach_a (Merge.Merge_view.a merge);
        attach_b (Merge.Merge_view.b merge)
      with
      | () -> merge
      | exception exn ->
          Merge.Merge_view.destroy merge;
          raise exn)
  | exception exn ->
      Fun.protect ~finally:destroy (fun () ->
          Fun.protect ~finally:host_b.destroy host_a.destroy);
      raise exn
