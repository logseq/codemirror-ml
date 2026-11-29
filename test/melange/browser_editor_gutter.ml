module Browser = Codemirror_ml_melange
module Dom = Browser.Dom
module Geometry = Browser.Geometry
module Gutter = Browser.Editor_gutter
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Editor = View.Editor_view

type init

external mouse_init : bubbles:bool -> cancelable:bool -> clientY:float -> init
  = ""
[@@mel.obj]

type mouse_event

external mouse_event : string -> init -> mouse_event = "MouseEvent" [@@mel.new]

external dispatch : Dom.node -> mouse_event -> bool = "dispatchEvent"
[@@mel.send]

external request_frame : (float -> unit) -> int = "requestAnimationFrame"

let frame () =
  Js.Promise.make (fun ~resolve ~reject:_ ->
      ignore (request_frame (fun time -> (resolve time [@u]))))

let check label value = if not value then failwith label
let get label = function Some value -> value | None -> failwith label
let node = Dom.node_of_element

let click target ~y =
  dispatch target
    (mouse_event "click" (mouse_init ~bubbles:true ~cancelable:true ~clientY:y))

let run () =
  let document = get "document" (Dom.global_document ()) in
  let root = Dom.Document document in
  let body = node (get "body" (Dom.body document)) in
  let editor = Dom.create_element document "div" in
  let scroller = Dom.create_element document "div" in
  let content = Dom.create_element document "div" in
  Dom.set_attribute editor "id" "gutter-contract";
  Dom.set_attribute editor "style"
    "width: 190px; height: 110px; transform: scaleY(1.25); transform-origin: \
     top left";
  Dom.set_attribute content "style"
    "font: 16px/22px monospace; padding-top: 9px";
  Dom.append_child body (node editor);
  Dom.append_child (node editor) (node scroller);
  Dom.append_child (node scroller) (node content);
  let selection = State.Compartment.create () in
  let mounts = ref 0 and destroys = ref 0 and event_line = ref None in
  let kind =
    State.Range_value.create_kind ~equal:(fun left right ->
        Option.map (fun (c : Gutter.content) -> c.key) left.View.Gutter.content
        = Option.map
            (fun (c : Gutter.content) -> c.key)
            right.View.Gutter.content)
  in
  let config =
    {
      Gutter.default_config with
      class_name = "test-gutter";
      side = After;
      render_empty_elements = true;
      markers =
        (fun _ ->
          let marker =
            View.Gutter.marker ~kind
              ~content:
                {
                  key = Some "pin";
                  mount =
                    (fun _ document ->
                      incr mounts;
                      let pin = Dom.create_element document "button" in
                      Dom.set_attribute pin "class" "test-gutter-pin";
                      node pin);
                  destroy = (fun _ -> incr destroys);
                }
              ()
          in
          [ State.Range_set.singleton (View.Gutter.at 0 marker) ]);
      event_handlers =
        [
          Gutter.on Browser.Input.click
            ~client_y:(fun event -> (Browser.Input.mouse event).y)
            (fun _ block _ ->
              event_line := Some block.from;
              true);
        ];
    }
  in
  let host =
    Browser.Editor_host.bind_retained ~root ~editor ~scroller ~content ()
  in
  let doc =
    List.init 600 (fun _ -> String.make 100 'x')
    |> String.concat "\n" |> State.Utf16.of_utf8
  in
  let gutter_extension = Gutter.gutter config in
  let view =
    Editor.create ~doc:(String doc) ~host:host.host
      ~extensions:
        (State.Extension.group
           [
             Gutter.line_numbers;
             Gutter.highlight_active_line;
             State.Compartment.of_ selection gutter_extension;
           ])
      ()
  in
  host.attach view;
  let cleanup () =
    ignore (Editor.destroy view);
    Dom.remove_child body (node editor)
  in
  let find selector =
    get selector (Dom.query_selector root ("#gutter-contract " ^ selector))
  in
  let close left right = abs_float (left -. right) < 1. in
  let reconfigure extension =
    Result.get_ok
      (Editor.dispatch_specs view
         [
           State.Transaction.spec
             ~effects:[ State.Compartment.reconfigure selection extension ]
             ();
         ])
  in
  let content_rect pos =
    let point = get "content point" (host.dom_at_pos ~pos ~side:1) in
    let element =
      match Dom.as_element point.node with
      | Some line -> line
      | None ->
          get "line parent" (Option.bind (Dom.parent point.node) Dom.as_element)
    in
    Geometry.element_box element
  in
  let verify_start () =
    Editor.measure view;
    let column = find ".test-gutter" in
    let marker = node (find ".test-gutter-pin") in
    let row = find ".test-gutter > .cm-activeLineGutter" in
    check "the mount drew viewport rows instead of all 600 document lines"
      (Dom.child_count (node column) < 100);
    let gutter_rect = Geometry.element_box row in
    let text_rect = content_rect 0 in
    check "scaled row bounds include editor padding"
      (close (Geometry.top gutter_rect) (Geometry.top text_rect)
      && close (Geometry.bottom gutter_rect) (Geometry.bottom text_rect));
    check "a nested marker click uses row geometry and cancels the default"
      ((not (click marker ~y:0.)) && !event_line = Some 0);
    let cursor = State.Editor_selection.single 101 in
    Result.get_ok
      (Editor.dispatch_specs view
         [ State.Transaction.spec ~selection:cursor () ]);
    check "the active gutter class follows the selection"
      (Option.is_none
         (Dom.query_selector root
            "#gutter-contract .cm-activeLineGutter > .test-gutter-pin"));
    check "an equal marker stays mounted when its row class changes"
      (Dom.same_node marker (node (find ".test-gutter-pin"))
      && !mounts = 1 && !destroys = 0);
    reconfigure State.Extension.empty;
    check "removing a gutter destroys its marker once"
      (!destroys = 1 && Option.is_none (Dom.parent (node column)));
    event_line := None;
    check "detached columns release their event listeners"
      (click (node column) ~y:20. && !event_line = None);
    reconfigure gutter_extension;
    Editor.measure view;
    let before = find ".cm-gutters-before"
    and after = find ".cm-gutters-after" in
    let before_left = Geometry.left (Geometry.element_box before) in
    let after_right = Geometry.right (Geometry.element_box after) in
    Dom.set_scroll_left scroller 300.;
    Dom.set_scroll_top scroller 7_000.;
    (before_left, after_right)
  in
  try
    let before_left, after_right = verify_start () in
    frame ()
    |> Js.Promise.then_ (fun _ -> frame ())
    |> Js.Promise.then_ (fun _ ->
        Fun.protect ~finally:cleanup (fun () ->
            let viewport = Editor.viewport view in
            check "native scroll advanced the gutter viewport"
              (viewport.from > 0 && Dom.scroll_left scroller > 0.);
            let before = find ".cm-gutters-before"
            and after = find ".cm-gutters-after" in
            check "both gutter sides stay fixed during horizontal scrolling"
              (close before_left (Geometry.left (Geometry.element_box before))
              && close after_right (Geometry.right (Geometry.element_box after))
              );
            let column = find ".test-gutter" in
            let first =
              get "first viewport gutter row"
                (Option.bind (Dom.first_child (node column)) Dom.as_element)
            in
            let gutter_rect = Geometry.element_box first in
            let text_rect = content_rect viewport.from in
            check "the first retained row follows the scrolled viewport line"
              (close (Geometry.top gutter_rect) (Geometry.top text_rect)
              && (not (click (node first) ~y:0.))
              && !event_line = Some viewport.from
              && !mounts = 2 && !destroys = 2);
            Js.Promise.resolve ()))
  with exn ->
    cleanup ();
    raise exn
