module State = Codemirror_ml_state
module Editor = Codemirror_ml_view.Editor_view
module Widget = Codemirror_ml_view.Decoration.Widget
module Native = Codemirror_ml_native
module Host = Native.Retained_host
module Unified = Codemirror_merge.Unified

let text input = State.Text.of_string (State.Utf16.of_utf8 input)
let expect condition message = if not condition then failwith message

let retained_deletion () =
  let widget = ref None and removed = ref false in
  let widgets :
      (Widget.t, Widget.t Native.Fake_host.node) Native.Editor_render.widgets =
    {
      mount =
        (fun ~block value ->
          if block && Unified.is_deletion value then widget := Some value;
          Some value);
      update = (fun _ ~previous:_ value -> Some value);
      destroy =
        (fun _ value -> if Unified.is_deletion value then removed := true);
    }
  in
  let bounds : Native.Geometry.rect =
    { left = 0.; top = 0.; right = 400.; bottom = 200. }
  in
  let original = text "common\nold 🦊\nend"
  and current = text "common\nnew 🐯\nend" in
  let host =
    Host.create ~bounds ~widgets
      ~widget_size:(fun _ -> { x = 200.; y = 18. })
      ~doc:current
      ~extensions:(Unified.unified_merge_view ~original:(Text original) ())
      ()
  in
  Host.run_frame host;
  let editor = Host.editor host in
  let deletion =
    Unified.deletion ~view:editor (Option.get !widget) |> Option.get
  in
  let deleted_line =
    List.concat deletion.lines_before
    |> List.map (fun (segment : Unified.segment) ->
        State.Utf16.to_utf8 segment.text)
    |> String.concat ""
  in
  expect
    (deleted_line = "old 🦊" && deletion.controls)
    "native mounted the typed deleted block";
  expect
    (List.exists
       (fun (draw : Host.draw) ->
         match draw.paint with Surface _ -> true | _ -> false)
       (Host.snapshot host))
    "the block is present in the retained native scene";
  expect
    (Unified.reject_chunk ~pos:7 editor)
    "the native host can invoke Reject";
  Host.run_frame host;
  expect !removed "native released the obsolete block";
  expect
    (State.Text.equal (State.Editor_state.doc (Editor.state editor)) original)
    "native reject restored the original document";
  expect
    (Result.is_ok (Editor.destroy editor))
    "destroy the retained native editor"

let cases =
  [
    ( "Native retained scene mounts and removes deleted widgets",
      retained_deletion );
  ]

let () = List.iter (fun (_, run) -> run ()) cases
