module S = Codemirror_ml_state
module Setup = Codemirror_ml_codemirror
module Native = Codemirror_ml_native
module Host = Native.Retained_host

let check message condition = if not condition then failwith message

let () =
  let compartment = S.Compartment.create () in
  let setup = S.Compartment.of_ compartment Setup.basic_setup in
  let doc = S.Text.of_string (S.Utf16.of_utf8 "one\ntwo\nthree") in
  let bounds : Native.Geometry.rect = { left = 0.; top = 0.; right = 280.; bottom = 100. } in
  let hosted = Host.create ~bounds ~doc ~extensions:setup () in
  let view = Host.editor hosted in
  let host = Host.host hosted in
  let root = host.surface.root (Native.Surface.Gutter `Before) in
  let content = host.surface.root Native.Surface.Content in
  Host.run_frame hosted;
  check "basic native setup places side-by-side gutter columns"
    (match Host.children hosted root with
     | [ number; fold ] -> (
         match host.surface.rect number, host.surface.rect fold, host.surface.rect content with
         | Some n, Some f, Some c ->
             n.left = 0. && n.right > n.left && n.right = f.left
             && f.right > f.left && f.right = c.left
         | _ -> false)
     | _ -> false);
  check "replace native preset"
    (Result.is_ok (Setup.Editor_view.dispatch_specs view
       [ S.Transaction.spec
           ~effects:[ S.Compartment.reconfigure compartment Setup.minimal_setup ] () ]));
  Host.run_frame hosted;
  check "minimal native setup removes gutters" (Host.children hosted root = []);
  check "minimal native setup releases reserved horizontal space"
    (match host.surface.rect content with Some c -> c.left = 0. | None -> false);
  check "destroy native view" (Result.is_ok (Setup.Editor_view.destroy view))
