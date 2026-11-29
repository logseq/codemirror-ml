module Native = Codemirror_ml_native
module Host = Native.Retained_host
module Input = Native.Input
module State = Codemirror_ml_state
module E = Codemirror_ml_view.Editor_view
module Setup = Codemirror_ml_view.Setup_pointer

let check message value = if not value then failwith message
let utf16 = State.Utf16.of_utf8
let bounds : Native.Geometry.rect = { left = 10.; top = 20.; right = 110.; bottom = 100. }

let create ?extensions () =
  let doc = State.Text.of_string (utf16 "abcdef\nabcdef\nabcdef") in
  let host =
    Host.create ~bounds ~doc ?extensions
      ~shaper:(Native.Layout_shaper.monospace ~advance:5. ~line_height:10.) ()
  in
  Host.run_frame host;
  host

let pointer ?(alt = true) ?(ctrl = false) ?(button = Some Input.Primary)
    ?(buttons = [ Input.Primary ]) at : Input.pointer =
  {
    pointer_id = 1;
    device = Mouse;
    at;
    button;
    buttons;
    click_count = 1;
    modifiers = { alt; ctrl; meta = false; shift = false };
  }

let ranges t =
  State.Editor_selection.ranges (State.Editor_state.selection (E.state (Host.editor t)))
  |> List.map (fun r -> State.Selection_range.(anchor r, head r))

let insert_first_line t =
  let changes : State.Change_set.spec =
    Edit { from = 0; to_ = None; insert = Some (String (utf16 "extra!\n")) }
  in
  E.dispatch_specs (Host.editor t) [ State.Transaction.spec ~changes () ] |> Result.get_ok

let rectangular_gesture () =
  let down = Input.Pointer (Down, pointer ~ctrl:true { x = 15.; y = 35. }) in
  let bare = create () in
  check "the default native host leaves the Alt-primary gesture to the toolkit"
    (not (Host.emit bare down).prevent_default && ranges bare = [ (0, 0) ]);
  E.destroy (Host.editor bare) |> Result.get_ok;
  let extensions =
    State.Extension.group
      [ Setup.rectangular_selection ();
        State.Facet.of_ State.Editor_state.allow_multiple_selections true ]
  in
  let host = create ~extensions () in
  check "the opt-in captures Alt-primary down" (Host.emit host down).prevent_default;
  let move = Input.Pointer (Move, pointer ~alt:false ~button:None { x = 25.; y = 45. }) in
  ignore (Host.emit host move);
  check "releasing Alt mid-gesture retains the rectangle and the Ctrl-appended range"
    (ranges host = [ (0, 0); (8, 10); (15, 17) ]);
  insert_first_line host;
  Host.run_frame host;
  let move = Input.Pointer (Move, pointer ~alt:false ~button:None { x = 25.; y = 55. }) in
  ignore (Host.emit host move);
  check "an edit maps the captured start line and saved selection"
    (ranges host = [ (0, 0); (15, 17); (22, 24) ]);
  ignore (Host.emit host (Input.Pointer (Up, pointer ~buttons:[] { x = 25.; y = 55. })));
  check "mouse up releases the rectangular gesture"
    (not (E.pointer_active (Host.editor host)));
  E.destroy (Host.editor host) |> Result.get_ok

let drop_lifecycle () =
  let host = create ~extensions:(Setup.drop_cursor ()) () in
  let view = Host.editor host and surface = (Host.host host).surface in
  let content = surface.root Native.Surface.Content in
  let layer = surface.root (Native.Surface.Layer `Above) in
  let active () = Host.children host layer in
  let first_line = List.hd (Host.children host content) in
  let drag = pointer { x = 20.; y = 25. } in
  let emit ?target ?related_target phase =
    Host.emit host ?target ?related_target (Input.Drag (phase, drag, None))
  in
  check "drag over remains a passive observation" (not (emit Drag_over).prevent_default);
  Host.run_frame host;
  let marker = List.hd (active ()) in
  let marker_id = Host.node_id host marker in
  let follows pos =
    let actual = Option.get (surface.rect marker)
    and caret = Option.get (E.coords_at_pos view pos) in
    Float.abs (((actual.left +. actual.right) /. 2.) -. caret.left) < 0.000001
    && actual.top = caret.top && actual.bottom = caret.bottom
  in
  check "the marker follows the hit's client-space caret" (follows 2);
  ignore (emit ~target:first_line ~related_target:first_line Drag_leave);
  check "moving between content descendants retains the marker" (active () <> []);
  insert_first_line host;
  Host.run_frame host;
  check "document edits reposition the same marker at its mapped offset"
    (Host.node_id host (List.hd (active ())) = marker_id && follows 9);
  ignore (emit ~target:content Drop);
  check "drop removes the marker immediately" (active () = []);
  ignore (emit Drag_over);
  check "a pending measurement has an owned marker" (active () <> []);
  E.destroy view |> Result.get_ok;
  Host.run_frame host;
  check "destroy disposes the marker and cancels its pending work" (active () = [])

let () =
  rectangular_gesture ();
  drop_lifecycle ()
