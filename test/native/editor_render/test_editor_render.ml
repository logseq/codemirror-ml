module Native = Codemirror_ml_native
module Render = Codemirror_ml_native__Editor_render
module State = Codemirror_ml_state
module Decoration = Codemirror_ml_view.Decoration
module Widget = Decoration.Widget.Make (String) ()

let check condition message = if not condition then failwith message
let utf16 = State.Utf16.of_utf8

let () =
  let fake = Native.Fake_host.create () in
  let host = Native.Fake_host.host fake in
  let released = ref [] in
  let widgets : (_, _) Render.widgets =
    {
      mount = (fun ~block:_ widget -> Widget.content widget);
      update = (fun _ ~previous:_ widget -> Widget.content widget);
      destroy = (fun _ widget -> released := Widget.content widget :: !released);
    }
  in
  let render = Render.create ~widgets host in
  let root = host.surface.root Native.Surface.Content in
  let children = Native.Fake_host.children fake in
  let doc = State.Text.of_string (utf16 "abc\ndef\nghi") in
  let ranges = [ (0, 7) ] in
  let decorate value =
    let widget = Decoration.widget (Widget.create value) in
    [ Decoration.set [ Decoration.range widget ~from:1 ~to_:1 ] ]
  in
  let decorations = decorate "before" in
  check (Render.update render ~doc ~ranges ~decorations ()) "first render";
  check
    (not (Render.update render ~doc ~ranges ~decorations ()))
    "identical render should be skipped";
  let first, second, gap =
    match children root with
    | [ first; second; gap ] -> (first, second, gap)
    | _ -> failwith "expected two rendered lines and a gap"
  in
  let widget =
    children first
    |> List.find (fun node ->
        match Native.Fake_host.content fake node with
        | Native.Surface.Custom "before" -> true
        | _ -> false)
  in
  let rect : Native.Geometry.rect =
    { left = 0.; top = 10.; right = 80.; bottom = 20. }
  in
  let range : Native.Geometry.range = { from = 4; to_ = 7 } in
  Native.Fake_host.set_rect fake second (Some rect);
  Native.Fake_host.set_geometry fake
    {
      (Native.Fake_host.empty_geometry ()) with
      rect_for_range =
        (fun requested -> if requested = range then Some rect else None);
    };
  check (Render.rect_for_range render range = Some rect) "range geometry";
  (match Render.measure_blocks render with
  | [ { node; range = { from = 4; to_ = 7 }; rect = measured } ] ->
      check (host.surface.same second node && measured = rect) "measured line"
  | _ -> failwith "expected one measured block");
  Render.place_gaps render ~rect_for_gap:(fun ~from:_ ~to_:_ -> Some rect);
  check (Native.Fake_host.placement fake gap = Some rect) "gap placement";
  let changes =
    State.Change_set.of_spec ~length:(State.Text.length doc)
      (Edit { from = 4; to_ = Some 5; insert = Some (String (utf16 "D")) })
  in
  let doc = State.Change_set.apply changes doc in
  check
    (Render.update render
       ~changes:(State.Change_set.desc changes)
       ~doc ~ranges ~decorations:(decorate "after") ())
    "changed render";
  check (host.surface.same first (List.hd (children root))) "retained line";
  check
    (Native.Fake_host.content fake widget = Native.Surface.Custom "after")
    "retained widget update";
  ignore (Render.update render ~doc ~ranges ~decorations:[] ());
  check (!released = [ Some "after" ]) "destroyed updated widget once";
  let is_released node =
    match Native.Fake_host.content fake node with
    | exception Invalid_argument _ -> true
    | _ -> false
  in
  check (is_released widget) "widget handle released";
  Render.destroy render;
  Render.destroy render;
  check (children root = []) "content root emptied";
  check
    (is_released first && is_released second && is_released gap)
    "nodes released";
  check (!released = [ Some "after" ]) "destroy remained idempotent"

let () =
  let fake = Native.Fake_host.create () in
  let host = Native.Fake_host.host fake in
  let render = Render.create host in
  let doc = State.Text.of_string (utf16 "a\nb\nc") in
  ignore (Render.update render ~doc ~ranges:[ (0, 5) ] ~decorations:[] ());
  let content = host.surface.root Native.Surface.Content in
  let range : Native.Geometry.range = { from = 0; to_ = 5 } in
  let rect top bottom : Native.Geometry.rect =
    { left = 0.; right = 40.; top; bottom }
  in
  (match Native.Fake_host.children fake content with
  | [ first; second; third ] ->
      Native.Fake_host.set_rect fake first (Some (rect 0. 10.));
      Native.Fake_host.set_rect fake third (Some (rect 30. 60.));
      check (List.length (Render.measure_blocks ~range render) = 1)
        "a missing block terminates the height-map measurement prefix";
      Native.Fake_host.set_rect fake second (Some (rect 10. 30.));
      check (List.length (Render.measure_blocks ~range render) = 3)
        "measurement resumes after the missing block is supplied"
  | _ -> failwith "expected three rendered lines");
  Render.destroy render
