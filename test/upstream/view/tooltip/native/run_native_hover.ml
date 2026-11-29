module Test = Tooltip_cases
module State = Test.State
module E = Test.E
module Native = Codemirror_ml_native
module Fake = Native.Fake_host
module Geo = Native.Geometry
module Surface = Native.Surface

let box left top right bottom : Geo.rect = { left; top; right; bottom }

let setup extensions : Test.fixture =
  let fake = Fake.create () in
  let native = Fake.host fake in
  let viewport : Geo.viewport =
    {
      visible = box 0. 0. 200. 120.;
      document_origin = { x = 10.; y = 10. };
      scale = { x = 1.; y = 1. };
      content_width = 200.;
      content_height = 20.;
      padding_top = 0.;
      padding_bottom = 0.;
      direction = Left_to_right;
      wrapping = false;
    }
  in
  let content = native.surface.root Surface.Content in
  let tooltip_root = native.surface.root Surface.Tooltip in
  Fake.set_geometry fake
    {
      (Fake.empty_geometry ()) with
      viewport = (fun () -> Some viewport);
      hit_test =
        (fun _ (p : Geo.point) ->
          Some
            {
              pos = max 0 (min 4 (int_of_float ((p.x -. 10.) /. 10.)));
              affinity = After;
            });
      caret_rect =
        (fun _ pos ->
          let x = 10. +. (10. *. float_of_int pos) in
          Some (box x 10. x 30.));
      grapheme_rect =
        (fun pos ->
          let x = 10. +. (10. *. float_of_int pos) in
          Some (box x 10. (x +. 10.) 30.));
    };
  let host, attach = Native.Editor_host.bind_retained native in
  let doc = State.Utf16.of_utf8_result "test" |> Result.get_ok in
  let view = E.create ~host ~doc:(State.Change_set.String doc) ~extensions () in
  attach view;
  Fake.run_frame fake;
  let has_class node name =
    List.assoc_opt "class" (Fake.attributes fake node)
    |> Option.exists (fun classes ->
        List.mem name (String.split_on_char ' ' classes))
  in
  let tooltip () =
    List.find_opt
      (fun node -> has_class node "cm-tooltip-hover")
      (Fake.children fake tooltip_root)
  in
  let move pos =
    let at : Geo.point = { x = 11. +. (10. *. float_of_int pos); y = 11. } in
    let pointer : Native.Input.pointer =
      {
        pointer_id = 1;
        device = Mouse;
        at;
        button = None;
        buttons = [];
        click_count = 0;
        modifiers = { alt = false; ctrl = false; meta = false; shift = false };
      }
    in
    ignore
      (Fake.emit fake ~target:content (Native.Input.Pointer (Move, pointer)))
  in
  let later next =
    Fake.advance_to fake (native.clock.now_ms () +. 20.);
    Option.iter
      (fun tooltip -> Fake.set_rect fake tooltip (Some (box 10. 30. 70. 60.)))
      (tooltip ());
    Fake.run_frame fake;
    next ()
  in
  let sections () =
    Option.map
      (fun tooltip ->
        if not (has_class tooltip "cm-tooltip") then
          failwith "Missing tooltip class";
        Fake.children fake tooltip
        |> List.map (fun section ->
            if not (has_class section "cm-tooltip-section") then
              failwith "Missing tooltip section class";
            match Fake.content fake section with
            | Surface.Text text -> State.Utf16.to_utf8 text
            | _ -> failwith "Expected native text node"))
      (tooltip ())
  in
  let destroy () =
    E.destroy view |> Result.get_ok;
    if Fake.children fake tooltip_root <> [] then
      failwith "Tooltip nodes leaked on destroy"
  in
  { view; move; sections; later; destroy }

let () = Test.run setup print_endline ignore
