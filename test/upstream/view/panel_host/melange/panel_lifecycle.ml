open Codemirror_ml_melange
module View = Codemirror_ml_view
module Editor = View.Editor_view
module State = Codemirror_ml_state
module Panels = Editor_panel

let run () =
  let document = Option.get (Dom.global_document ()) in
  let root = Dom.Document document in
  let element selector = Option.get (Dom.query_selector root selector) in
  let editor = element "#editor" and external_root = element "#external" in
  let manager = Panels.create ~editor in
  let node = Dom.create_element document "div" in
  let panel_node = Dom.node_of_element node in
  let contains parent = Dom.contains (Dom.node_of_element parent) panel_node in
  Dom.set_attribute node "style" (Js.String.make "height: 24px");
  let events = ref [] in
  let constructor =
    Panels.define (fun _ ->
        {
          dom = node;
          top = true;
          mount =
            (fun () ->
              assert (contains editor);
              events := [ `Mounted ]);
          update = (fun _ -> events := `Updated :: !events);
          destroy =
            (fun () ->
              assert (contains external_root);
              events := `Destroyed :: !events);
        })
  in
  let compartment = State.Compartment.create () in
  let bind =
    Editor_host.bind_retained ~root ~editor ~scroller:(element "#scroller")
      ~content:(element "#content")
      ~covered:(fun () -> Panels.covered manager)
      ()
  in
  let extensions =
    State.Extension.group
      [
        Panels.extension manager;
        State.Facet.of_ Panels.show_panel (Some constructor);
        State.Compartment.of_ compartment State.Extension.empty;
      ]
  in
  let view = Editor.create ~host:bind.host ~extensions () in
  bind.attach view;
  let panel = Option.get (Panels.get_panel view constructor) in
  assert (contains editor && Panels.covered manager <> []);
  let config =
    State.Facet.of_ Panels.panels
      { View.Panel.top_container = Some external_root; bottom_container = None }
  in
  Result.get_ok
    (Editor.dispatch_specs view
       [
         State.Transaction.spec
           ~effects:[ State.Compartment.reconfigure compartment config ]
           ();
       ]);
  assert (Option.get (Panels.get_panel view constructor) == panel);
  assert (contains external_root && not (contains editor));
  assert (Panels.covered manager = []);
  Result.get_ok (Editor.destroy view);
  assert (!events = [ `Destroyed; `Updated; `Mounted ]);
  assert (not (contains external_root))
