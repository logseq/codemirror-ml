open Codemirror_ml_native
module Scroll = Codemirror_ml_native__Editor_scroll
module Target = Codemirror_ml_view__Scroll_target
module State = Codemirror_ml_state

let near actual expected = assert (abs_float (actual -. expected) < 1e-8)

let () =
  let fake = Fake_host.create () in
  let host = Fake_host.host fake in
  let scroller = host.surface.root Surface.Content in
  let bounds : Geometry.rect =
    { left = 0.; right = 100.; top = 0.; bottom = 100. }
  in
  let editor =
    Fake_host.scroll_target ~element:scroller ~bounds
      ~scale:{ x = 1.; y = 1.003 }
      ~x:(Some (-200., 0.))
      ~y:(Some (0., 200.))
      ()
  in
  let outer =
    Fake_host.scroll_target ~bounds ~scale:{ x = 1.; y = 1. } ~x:None
      ~y:(Some (0., 200.))
      ()
  in
  let viewport : Geometry.viewport =
    {
      visible = bounds;
      document_origin = { x = 0.; y = 0. };
      scale = { x = 1.; y = 1.003 };
      content_width = 300.;
      content_height = 300.;
      padding_top = 0.;
      padding_bottom = 0.;
      direction = Right_to_left;
      wrapping = false;
    }
  in
  Fake_host.set_geometry fake
    {
      (Fake_host.empty_geometry ()) with
      viewport = (fun () -> Some viewport);
      scroll_targets = (fun () -> [ editor; outer ]);
    };
  let apply =
    Scroll.apply host
      ~coords_at:(fun affinity pos ->
        assert (affinity = Geometry.After && pos = 7);
        let top = 190. -. ((editor.offset ()).y *. 1.003) in
        Some { left = 50.; right = 60.; top; bottom = top +. 20. })
      ~line_top:(fun pos ->
        assert (pos = 7);
        Some 190.)
  in
  let request =
    Target.make ~x_margin:0. ~y_margin:0. (State.Selection_range.cursor 7)
  in
  assert (apply request = `Scrolled);
  near (editor.offset ()).y (110. /. 1.003);
  near (outer.offset ()).y 0.;
  assert (apply request = `Unchanged);
  ignore (outer.scroll_by { x = 0.; y = 35. });
  let snapshot =
    Target.snapshot ~anchor:7 ~line_top:190. ~scroll_top:60. ~scroll_left:(-25.)
  in
  let snapshot =
    Option.get (State.State_effect.get Target.effect_key snapshot)
  in
  assert (apply snapshot = `Scrolled);
  near (editor.offset ()).x (-25.);
  near (editor.offset ()).y 60.;
  near (outer.offset ()).y 35.;
  assert (apply snapshot = `Unchanged);
  print_endline "Native editor scroll adapter contract passed"
