module Native_merge = Codemirror_ml_native_merge
module Native = Native_merge.Native
module State = Native_merge.State
module View = Native_merge.View
module Merge = Native_merge.Merge

let check condition message = if not condition then failwith message
let utf16 = State.Utf16.of_utf8
let insert text = State.Change_set.String (utf16 text)

let rec reject = function
  | Native_merge.Element { attributes; on_mouse_down; children; _ } ->
      if List.assoc_opt "name" attributes = Some "reject" then on_mouse_down
      else List.find_map reject children
  | _ -> None

let gutter_classes fake host =
  host.Native.Host.surface.root (Native.Surface.Gutter `Before)
  |> Native.Fake_host.children fake
  |> List.concat_map (Native.Fake_host.children fake)
  |> List.filter_map (fun node ->
      List.assoc_opt "class" (Native.Fake_host.attributes fake node))

let unified_retained_action () =
  let fake = Native.Fake_host.create () in
  let host = Native.Fake_host.host fake in
  let root = host.surface.root Native.Surface.Content in
  let children = Native.Fake_host.children fake in
  let edited_doc view =
    View.Editor_view.state view
    |> State.Editor_state.doc |> State.Text.to_string
  in
  let prefix = "header\n" ^ String.make 1200 'x' ^ "\n" in
  let original = prefix ^ "old\ntrailer" in
  let edited = prefix ^ "new value\ntrailer" in
  let extensions =
    Merge.Unified.unified_merge_view ~original:(insert original) ()
  in
  let state = State.Editor_state.create ~doc:(insert edited) ~extensions () in
  let pane =
    Native_merge.pane ~render_widget:(fun ~block node -> (block, node)) host
  in
  let view = Native_merge.mount_unified pane ~state in
  check (View.Editor_view.state view == state) "mount keeps the supplied state";
  let widget, reject =
    children root
    |> List.find_map (fun handle ->
        match Native.Fake_host.content fake handle with
        | Native.Surface.Custom (true, node) ->
            Option.map (fun activate -> (handle, activate)) (reject node)
        | _ -> None)
    |> Option.get
  in
  let classes = gutter_classes fake host in
  check
    (List.mem "cm-gutterElement cm-deletedLineGutter" classes
    && List.mem "cm-gutterElement cm-changedLineGutter" classes)
    "unified gutter includes removed-block and changed-line rows";
  let first = "added 😀 first line\n" in
  let change =
    State.Change_set.Edit { from = 0; to_ = None; insert = Some (insert first) }
  in
  let specs = [ State.Transaction.spec ~changes:change () ] in
  check
    (View.Editor_view.dispatch_specs view specs = Ok ())
    "insert earlier text";
  check
    (List.exists (host.surface.same widget) (children root))
    "moved widget still uses its retained handle";
  check (reject ()) "the retained action handles rejection";
  check
    (State.Utf16.equal (edited_doc view) (utf16 (first ^ original)))
    "rejection targets the moved hunk";
  check (not (reject ())) "retired widget cannot handle another action";
  check (View.Editor_view.destroy view = Ok ()) "destroy unified editor";
  check
    (children root = [] && gutter_classes fake host = [])
    "native surfaces released"

let () = unified_retained_action ()
