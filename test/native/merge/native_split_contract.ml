module Native_merge = Codemirror_ml_native_merge
module Native = Native_merge.Native
module State = Native_merge.State
module View = Native_merge.View
module Merge_view = Native_merge.Merge.Merge_view

let check condition message = if not condition then failwith message
let utf16 = State.Utf16.of_utf8

let config_doc text =
  Merge_view.editor_config ~doc:(State.Change_set.String (utf16 text)) ()

let doc view =
  View.Editor_view.state view |> State.Editor_state.doc |> State.Text.to_string

let () =
  let fake_a = Native.Fake_host.create ()
  and fake_b = Native.Fake_host.create () in
  let host_a = Native.Fake_host.host fake_a
  and host_b = Native.Fake_host.host fake_b in
  let root_a = host_a.surface.root Native.Surface.Content in
  let root_b = host_b.surface.root Native.Surface.Content in
  let pane_a =
    Native_merge.pane ~render_widget:(fun ~block:_ node -> node) host_a
  in
  let pane_b =
    Native_merge.pane ~render_widget:(fun ~block:_ _node -> ()) host_b
  in
  let orientation = ref None and controls = ref None and destroys = ref 0 in
  let host : Native_merge.split_host =
    {
      request_frame = (fun run -> host_a.clock.request_frame (fun _ -> run ()));
      geometry =
        (function
        | A -> Some { document_top = 7.; scroller_offset_top = 7. }
        | B -> Some { document_top = 15.; scroller_offset_top = 15. });
      set_orientation = (fun value -> orientation := Some value);
      render_controls = (fun value -> controls := value);
      destroy = (fun () -> incr destroys);
    }
  in
  let left_doc = "header\nupdated\ntrailer"
  and right_doc = "header\noriginal\ntrailer" in
  let config = Merge_view.config ~orientation:B_a ~revert_controls:A_to_b () in
  let merge =
    Native_merge.mount_split ~config ~host
      ~a:(pane_a, config_doc right_doc)
      ~b:(pane_b, config_doc left_doc)
      ()
  in
  Native.Fake_host.run_frame fake_a;
  check (!orientation = Some B_a)
    "outer layout uses requested split orientation";
  let has_top_spacer node =
    match Native.Fake_host.content fake_a node with
    | Native.Surface.Custom (Native_merge.Element { attributes; _ }) ->
        List.assoc_opt "class" attributes = Some "cm-mergeSpacer"
        && List.assoc_opt "style" attributes = Some "height:8px"
    | _ -> false
  in
  check
    (List.exists has_top_spacer (Native.Fake_host.children fake_a root_a))
    "outer geometry adds a spacer to the higher logical pane";
  let control =
    match !controls with
    | Some [ control ] -> control
    | _ -> failwith "expected one visible revert control"
  in
  check control.points_left "revert control points toward visually left B";
  check (control.activate ()) "outer surface can activate the control";
  check
    (State.Utf16.equal (doc (Merge_view.a merge)) (utf16 right_doc)
    && State.Utf16.equal (doc (Merge_view.b merge)) (utf16 right_doc)
    && Merge_view.chunks merge = [])
    "control copies the hunk from logical A to logical B";
  Merge_view.destroy merge;
  Merge_view.destroy merge;
  check
    (!destroys = 1
    && Native.Fake_host.children fake_a root_a = []
    && Native.Fake_host.children fake_b root_b = []
    && not (control.activate ()))
    "destroy releases both native documents, the outer host and the control"
