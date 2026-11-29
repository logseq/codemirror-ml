module Native = Codemirror_ml_native
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Host = Native.Retained_host

let () =
  let plain = State.Utf16.of_utf8 "abc" in
  let control = State.Utf16.of_utf8 "a\x07c" in
  let doc =
    State.Text.of_lines
      (List.init 2000 (fun i -> if i mod 500 = 0 then control else plain))
  in
  let bounds : Native.Geometry.rect =
    { left = 0.; top = 0.; right = 40.; bottom = 20. }
  in
  let host =
    Host.create ~doc ~bounds
      ~shaper:(Native.Layout_shaper.monospace ~advance:5. ~line_height:10.)
      ~extensions:(View.Setup_highlight.highlight_special_chars ())
      ()
  in
  let expect_widget () =
    let draws =
      List.filter_map
        (fun (draw : Host.draw) ->
          match draw.paint with Surface _ -> Some draw.rect | _ -> None)
        (Host.snapshot host)
    in
    match draws with
    | [ rect ] when rect.left = 5. && rect.right = 10. -> ()
    | _ -> failwith "the control picture occupies one shaped native cell"
  in
  Host.run_frame host;
  expect_widget ();
  let movement = Host.scroll_by host { x = 0.; y = 5000. } in
  if movement.y <> 5000. then failwith "scroll to the later control character";
  Host.run_frame host;
  let viewport = View.Editor_view.viewport (Host.editor host) in
  if viewport.from = 0 then failwith "the native viewport moved";
  expect_widget ()
