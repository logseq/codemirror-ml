open Codemirror_ml_native
module View = Codemirror_ml_view
module State = Codemirror_ml_state

module Panels = Editor_panel.Make (struct
  type t = unit Fake_host.node
end)

let () =
  let fake = Fake_host.create () in
  let native = Fake_host.host fake in
  let surface = native.surface in
  let root = surface.root (Surface.Panel `Bottom) in
  Fake_host.set_rect fake root
    (Some { left = 0.; right = 100.; top = 80.; bottom = 100. });
  let manager = Panels.create surface in
  let node = surface.create Surface.Element in
  let in_slot () = Option.exists (surface.same root) (surface.parent node) in
  let events = ref [] in
  let panel =
    Panels.define (fun _ ->
        {
          dom = node;
          top = false;
          mount =
            (fun () ->
              assert (in_slot ());
              events := [ `Mounted ]);
          update = ignore;
          destroy =
            (fun () ->
              assert (in_slot ());
              events := `Destroyed :: !events);
        })
  in
  let host, attach =
    Editor_host.bind_retained ~covered:(fun () -> Panels.covered manager) native
  in
  let extensions =
    State.Extension.group
      [
        Panels.extension manager; State.Facet.of_ Panels.show_panel (Some panel);
      ]
  in
  let view = View.Editor_view.create ~host ~extensions () in
  attach view;
  assert (in_slot ());
  let margin = List.hd (Panels.covered manager) in
  assert (surface.same margin.owner root && margin.bottom = Some 80.);
  Result.get_ok (View.Editor_view.destroy view);
  assert (!events = [ `Destroyed; `Mounted ]);
  assert (Option.is_none (surface.parent node));
  assert (Panels.covered manager = []);
  surface.release node
