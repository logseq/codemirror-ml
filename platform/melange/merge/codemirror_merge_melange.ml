(* Split view DOM follows @codemirror/merge src/mergeview.ts at
   d206cc871bf9f8bdaaa46e1030265da8bce468b5.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT license. *)

module Browser = Codemirror_ml_melange
module Dom = Browser.Dom
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Merge = Codemirror_merge
module Split = Merge.Merge_view
module Editor = View.Editor_view
module Host = View.View_host
module Geometry = Browser.Geometry
module Input = Browser.Input
module D = Browser_dom

let root ?parent = function
  | Some root -> root
  | None -> (
      let from_parent parent =
        match Dom.root parent with
        | Some _ as root -> root
        | None ->
            Option.map (fun doc -> Dom.Document doc) (Dom.owner_document parent)
      in
      match Option.bind parent from_parent with
      | Some root -> root
      | None -> (
          match Dom.global_document () with
          | Some document -> Dom.Document document
          | None -> invalid_arg "Merge browser mount requires a document"))

let append_to parent element =
  Option.iter (fun node -> Dom.append_child node (D.node element)) parent

type resize_observer

let resize_observer :
    Dom.window -> (unit -> unit) -> resize_observer Js.Nullable.t =
  [%mel.raw
    {| (window, callback) => typeof window.ResizeObserver === "function"
          ? new window.ResizeObserver(callback) : null |}]

external observe : resize_observer -> Dom.element -> unit = "observe"
[@@mel.send]

external disconnect : resize_observer -> unit = "disconnect" [@@mel.send]

let observe_sizes document elements callback =
  let observer =
    Option.bind (Dom.window document) (fun window ->
        Js.Nullable.toOption (resize_observer window callback))
  in
  Option.iter (fun observer -> List.iter (observe observer) elements) observer;
  fun () -> Option.iter disconnect observer

let on_ancestor_scroll document element callback =
  Option.map
    (fun window ->
      Input.listen ~capture:true ~passive:true (Dom.target_of_window window)
        Input.scroll (fun event ->
          match Option.bind (Input.target event) Dom.node_of_target with
          | None -> callback ()
          | Some target when Dom.contains target (D.node element) -> callback ()
          | Some _ -> ()))
    (Dom.window document)

type binding = {
  element : Dom.element;
  scroller : Dom.element;
  host : Host.t;
  request_frame : (unit -> unit) -> unit -> unit;
  attach : Editor.t -> unit;
}

let clip_to element (layout : Host.layout) =
  let box = Geometry.element_box element in
  let scale = D.client_scale_y element box in
  let top = Geometry.top box +. (D.client_top element *. scale) in
  let bottom = top +. (D.client_height element *. scale) in
  let viewport = layout.viewport in
  {
    layout with
    viewport =
      {
        viewport with
        top = max top viewport.top;
        bottom = min bottom viewport.bottom;
      };
  }

let bind_editor ~root ~document ?clip ?nonce () =
  let element = Dom.create_element document "div" in
  let scroller = Dom.create_element document "div" in
  let content = Dom.create_element document "div" in
  D.append element scroller;
  D.append scroller content;
  let view = ref None in
  let pos_from_dom = ref (fun _ -> None) in
  let position node =
    Option.bind !view (fun view ->
        try
          Option.map
            (fun pos -> (view, pos))
            (!pos_from_dom { Dom.node; offset = 0 })
        with Invalid_argument _ | Not_found -> None)
  in
  let measure () = Option.iter Editor.request_measure !view in
  let widgets = Widget_dom.editor_host ~document ~position ~changed:measure in
  let retained =
    Browser.Editor_host.bind_retained ~root ~editor:element ~scroller ~content
      ~widgets ?nonce ()
  in
  pos_from_dom := retained.pos_from_dom;
  let baseline = retained.host in
  let gutter = Gutter_dom.create ~document ~scroller in
  let layout = ref None
  and gutter_pending = ref false
  and last_scale = ref 1. in
  let schedule_gutter () =
    if (not !gutter_pending) && Option.is_some !view then (
      gutter_pending := true;
      baseline.defer (fun () ->
          gutter_pending := false;
          Option.iter
            (fun view ->
              Option.iter
                (fun (sample : Host.layout) ->
                  if sample.scale.y <> !last_scale then (
                    last_scale := sample.scale.y;
                    D.property scroller "--cm-merge-scale-y"
                      (Js.Float.toString sample.scale.y)))
                !layout;
              gutter view !layout)
            !view))
  in
  let read_layout () =
    let sample = baseline.read_layout () in
    let sample =
      match clip with
      | None -> sample
      | Some element -> Option.map (clip_to element) sample
    in
    layout := sample;
    sample
  in
  let stop_observing = observe_sizes document [ scroller; content ] measure in
  let scrolling =
    match clip with
    | Some _ -> None
    | None -> on_ancestor_scroll document element measure
  in
  let host : Host.t =
    {
      baseline with
      read_layout;
      request_frame =
        (fun callback ->
          baseline.request_frame (fun () ->
              callback ();
              schedule_gutter ()));
      render =
        (fun request ->
          let changed = baseline.render request in
          schedule_gutter ();
          changed);
      destroy =
        (fun () ->
          view := None;
          stop_observing ();
          Option.iter Input.remove scrolling;
          baseline.destroy ();
          D.remove (D.node element));
    }
  in
  let attach editor =
    view := Some editor;
    retained.attach editor;
    schedule_gutter ()
  in
  { element; scroller; host; attach; request_frame = baseline.request_frame }

type editor = { view : Editor.t; dom : Dom.element }

let mount_editor ?parent ?root:explicit_root ?nonce ?state ?doc ?selection
    ?extensions () =
  let root = root ?parent explicit_root in
  let document = Dom.document_of_root root in
  Merge_style.mount root ?nonce ();
  let editor = bind_editor ~document ~root ?nonce () in
  append_to parent editor.element;
  let view =
    match
      Editor.create ?state ?doc ?selection ?extensions ~host:editor.host ()
    with
    | view -> view
    | exception exn ->
        editor.host.destroy ();
        raise exn
  in
  editor.attach view;
  { view; dom = editor.element }

let editor_view editor = editor.view
let editor_dom editor = editor.dom
let destroy_editor editor = Editor.destroy editor.view

type mounted_control = {
  element : Dom.element;
  release : unit -> unit;
  mutable control : Split.control;
  mutable css_top : float;
}

external attribute : Dom.element -> string -> string option = "getAttribute"
[@@mel.send] [@@mel.return null_to_opt]

let render_controls ~document ~row ~right ~position =
  let column = D.div document "cm-merge-revert" in
  let parent = D.node column in
  let visible = Hashtbl.create 8 in
  let release node =
    node.release ();
    D.remove (D.node node.element)
  in
  let reset () =
    Hashtbl.iter (fun _ node -> release node) visible;
    Hashtbl.clear visible
  in
  let mouse_down =
    Input.listen (D.target column) Input.mousedown (fun event ->
        let rec direct_child node =
          match Dom.parent node with
          | Some ancestor when Dom.same_node ancestor parent -> Some node
          | Some ancestor when not (Dom.same_node node parent) ->
              direct_child ancestor
          | _ -> None
        in
        let open Option.Syntax in
        let activation =
          let* target = Input.target event in
          let* node = Dom.node_of_target target in
          let* node = direct_child node in
          let* element = Dom.as_element node in
          let* index = attribute element "data-chunk" in
          let* index = int_of_string_opt index in
          let* entry = Hashtbl.find_opt visible index in
          if Dom.same_node (D.node entry.element) node then
            Some entry.control.activate
          else None
        in
        if
          (not (Input.default_prevented event))
          && Option.fold ~none:false
               ~some:(fun activate -> activate ())
               activation
        then Input.prevent_default event)
  in
  let create (control : Split.control) =
    let description =
      match control.content with
      | Some node -> node
      | None ->
          Merge.Merge_widget.element
            ~attributes:
              [ ("aria-label", control.label); ("title", control.label) ]
            "button"
            [
              Merge.Merge_widget.Text
                (State.Utf16.of_utf8 (if control.points_left then "⇜" else "⇝"));
            ]
    in
    let element, release =
      Widget_dom.render ~document
        ~position:(fun _ -> position control.index)
        ~changed:(fun () -> ())
        description
    in
    Dom.set_attribute element "data-chunk" (string_of_int control.index);
    { element; release; control; css_top = nan }
  in
  let same_button (before : Split.control) (after : Split.control) =
    match (before.content, after.content) with
    | None, None ->
        before.points_left = after.points_left && before.label = after.label
    | Some a, Some b -> a == b
    | _ -> false
  in
  let render = function
    | None ->
        reset ();
        D.remove parent
    | Some controls ->
        if Option.is_none (Dom.parent parent) then
          Dom.insert_before (D.node row) parent
            ~before:(Some (D.node (right ())));
        let scale = D.client_scale_y column (Geometry.element_box column) in
        let next = ref (Dom.first_child parent) in
        let advance () = next := Option.bind !next Dom.next_sibling in
        List.iter
          (fun (control : Split.control) ->
            let entry =
              match Hashtbl.find_opt visible control.index with
              | Some entry when same_button entry.control control ->
                  entry.control <- control;
                  entry
              | known ->
                  Option.iter
                    (fun previous ->
                      if
                        Option.exists
                          (Dom.same_node (D.node previous.element))
                          !next
                      then advance ();
                      release previous)
                    known;
                  let entry = create control in
                  Hashtbl.replace visible control.index entry;
                  entry
            in
            let css_top = control.top /. scale in
            if css_top <> entry.css_top then (
              D.top entry.element css_top;
              entry.css_top <- css_top);
            let node = D.node entry.element in
            if Option.exists (Dom.same_node node) !next then advance ()
            else Dom.insert_before parent node ~before:!next)
          controls;
        let live = Hashtbl.create (List.length controls) in
        List.iter
          (fun (control : Split.control) -> Hashtbl.add live control.index ())
          controls;
        Hashtbl.filter_map_inplace
          (fun index entry ->
            if Hashtbl.mem live index then Some entry
            else (
              release entry;
              None))
          visible
  in
  let destroy () =
    Input.remove mouse_down;
    render None
  in
  (render, reset, destroy)

type split = { merge : Split.t; dom : Dom.element }

let mount_split ?parent ?root:explicit_root ?nonce ?config ~a ~b () =
  let root = root ?parent explicit_root in
  let document = Dom.document_of_root root in
  Merge_style.mount root ?nonce ();
  let shell = D.div document "cm-mergeView" in
  let row = D.div document "cm-mergeViewEditors" in
  D.append shell row;
  let wrap_a = D.div document "cm-mergeViewEditor" in
  let wrap_b = D.div document "cm-mergeViewEditor" in
  D.append row wrap_a;
  D.append row wrap_b;
  let pane_a = bind_editor ~root ~document ~clip:shell ?nonce () in
  let pane_b = bind_editor ~root ~document ~clip:shell ?nonce () in
  D.append wrap_a pane_a.element;
  D.append wrap_b pane_b.element;
  let orientation = ref Split.A_b in
  let right () = match !orientation with A_b -> wrap_b | B_a -> wrap_a in
  let current_merge = ref None in
  let position index =
    Option.bind !current_merge (fun merge ->
        Option.map
          (fun chunk -> (Split.a merge, fst (Merge.Merge_state.bounds A chunk)))
          (List.nth_opt (Split.chunks merge) index))
  in
  let render_controls, reset_controls, destroy_controls =
    render_controls ~document ~row ~right ~position
  in
  let set_orientation next =
    if !orientation <> next then (
      orientation := next;
      let left = match next with Split.A_b -> wrap_a | B_a -> wrap_b in
      Dom.insert_before (D.node row) (D.node left)
        ~before:(Dom.first_child (D.node row));
      D.append row (right ());
      reset_controls ())
  in
  let geometry side =
    let pane = match side with Merge.Merge_state.A -> pane_a | B -> pane_b in
    Option.map
      (fun (layout : Host.layout) ->
        {
          Split.document_top = layout.document_origin.y;
          scroller_offset_top =
            Geometry.top (Geometry.element_box pane.scroller)
            -. Geometry.top (Geometry.element_box row);
        })
      (pane.host.read_layout ())
  in
  let subscriptions = ref [] and stop_observing = ref (fun () -> ()) in
  let destroy () =
    current_merge := None;
    List.iter Input.remove !subscriptions;
    !stop_observing ();
    destroy_controls ();
    D.remove (D.node shell)
  in
  let host : Split.host =
    {
      a = pane_a.host;
      b = pane_b.host;
      request_frame = pane_a.request_frame;
      geometry;
      set_orientation;
      render_controls;
      destroy;
    }
  in
  append_to parent shell;
  let merge =
    match Split.create ?config ~host ~a ~b () with
    | merge -> merge
    | exception exn ->
        pane_a.host.destroy ();
        pane_b.host.destroy ();
        destroy ();
        raise exn
  in
  current_merge := Some merge;
  let view_a = Split.a merge and view_b = Split.b merge in
  pane_a.attach view_a;
  pane_b.attach view_b;
  let measure () =
    Editor.request_measure view_a;
    Editor.request_measure view_b
  in
  let shared_scroll =
    Input.listen ~passive:true (D.target shell) Input.scroll (fun _ ->
        measure ())
  in
  subscriptions :=
    shared_scroll :: Option.to_list (on_ancestor_scroll document shell measure);
  stop_observing := observe_sizes document [ shell ] measure;
  { merge; dom = shell }

let merge_view split = split.merge
let split_dom split = split.dom
let destroy_split split = Split.destroy split.merge
