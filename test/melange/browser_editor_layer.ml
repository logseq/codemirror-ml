module Browser = Codemirror_ml_melange
module Dom = Browser.Dom
module Geometry = Browser.Geometry
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Editor = View.Editor_view
module Layer = Browser.Editor_layer
module Draw = View.Draw_selection

type style

external computed_style : Dom.window -> Dom.element -> style
  = "getComputedStyle"
[@@mel.send]

external property : style -> string -> string = "getPropertyValue" [@@mel.send]

let check message result = if not result then failwith message
let get message = function Some value -> value | None -> failwith message
let near a b = abs_float (a -. b) < 1.1

let run () =
  let document = get "document" (Dom.global_document ()) in
  let root = Dom.Document document in
  let body = get "body" (Dom.body document) |> Dom.node_of_element in
  let window = get "window" (Dom.window document) in
  let css element name = property (computed_style window element) name in
  let element name = Dom.create_element document name in
  let editor = element "section"
  and scroller = element "div"
  and content = element "div" in
  let append parent child =
    Dom.append_child (Dom.node_of_element parent) (Dom.node_of_element child)
  in
  Dom.set_attribute editor "id" "layer-contract";
  Dom.set_attribute editor "style"
    "width: 300px; height: 120px; transform: scale(1.25); transform-origin: 0 0";
  Dom.set_attribute content "style" "font: 16px/24px monospace";
  append scroller content;
  append editor scroller;
  let node = Dom.node_of_element editor in
  Dom.append_child body node;
  let find selector = Dom.query_selector root ("#layer-contract " ^ selector) in
  let require selector = get selector (find selector) in
  let draw_compartment = State.Compartment.create () in
  let mounts = ref 0 and destroys = ref 0 and measurements = ref 0 in
  let generic measure_count =
    Layer.extension ~placement:Above ~class_name:"contract-layer"
      ~update_on_document_render:false
      ~mount:(fun _ _ -> incr mounts)
      ~destroy:(fun element _ ->
        check "destroy callback sees an attached layer"
          (Dom.contains
             (Dom.node_of_element scroller)
             (Dom.node_of_element element));
        incr destroys)
      ~update:(fun update _ -> View.View_update.selection_set update)
      ~marker_ops:Layer.rectangle
      ~markers:(fun view ->
        incr measure_count;
        let selection = State.Editor_state.selection (Editor.state view) in
        let head =
          State.Selection_range.head (State.Editor_selection.main selection)
        in
        [
          {
            View.Layer.class_name = "contract-marker";
            left = float_of_int head;
            top = 2.;
            width = Some 3.;
            height = 4.;
          };
        ])
      ()
  in
  let live_generic = generic measurements in
  let with_selection draw =
    State.Extension.group
      [
        live_generic;
        State.Compartment.of_ draw_compartment draw;
        State.Facet.of_ State.Editor_state.allow_multiple_selections true;
      ]
  in
  let options = Draw.extension ~cursor_blink_rate:0 () in
  let selection from to_ =
    State.Editor_selection.create
      [
        State.Selection_range.range ~anchor:from to_;
        State.Selection_range.cursor 11;
      ]
  in
  let doc = State.Change_set.String (State.Utf16.of_utf8 "abcdef\nghijkl") in
  let binding =
    Browser.Editor_host.bind_retained ~root ~editor ~scroller ~content ()
  in
  let view =
    Editor.create ~host:binding.host ~extensions:(with_selection options) ~doc
      ~selection:(selection 1 4) ()
  in
  let dispatch spec =
    Result.get_ok (Editor.dispatch_specs view [ spec ]);
    Editor.measure view
  in
  let cleanup () =
    ignore (Editor.destroy view);
    Dom.remove_child body node
  in
  match
    binding.attach view;
    Editor.measure view;
    let cursor_layer = require ".cm-cursorLayer" in
    let selection_layer = require ".cm-selectionLayer" in
    let generic_layer = require ".contract-layer" in
    let generic_marker = require ".contract-marker" in
    check "shared extension order crosses both z-index bands"
      (css generic_layer "z-index" = "150"
      && css cursor_layer "z-index" = "149"
      && css selection_layer "z-index" = "-3");
    check "custom cursors follow focus"
      (css (require ".cm-cursor-primary") "display" = "none");
    Editor.focus view;
    Result.get_ok (Editor.update view []);
    Editor.measure view;
    let cursor = require ".cm-cursor-primary" in
    let background = require ".cm-selectionBackground" in
    check "the primary and secondary cursors are visible on focus"
      (css cursor "display" = "block"
      && css (require ".cm-cursor-secondary") "display" = "block");
    check "disabled blinking has a zero duration"
      (css cursor_layer "animation-duration" = "0s");
    check "the custom selection hides the native caret"
      (css content "caret-color" = "rgba(0, 0, 0, 0)");
    let caret = get "caret edge" (Editor.coords_for_char view 4) in
    let start = get "selection edge" (Editor.coords_for_char view 1) in
    let cursor_box = Geometry.element_box cursor in
    let background_box = Geometry.element_box background in
    check "inverse scale keeps the cursor and background on the measured glyphs"
      (near (Geometry.left cursor_box) caret.left
      && near (Geometry.left background_box) start.left
      && near (Geometry.right background_box) caret.left);
    let native = get "native selection object" (Browser.Selection.get root) in
    let snapshot =
      get "native editing selection" (Browser.Selection.read native)
    in
    check "custom rendering keeps both native range endpoints"
      (binding.pos_from_dom snapshot.anchor = Some 1
      && binding.pos_from_dom snapshot.focus = Some 4);
    dispatch (State.Transaction.spec ~selection:(selection 2 5) ());
    let first_animation = css cursor_layer "animation-name" in
    check "moving the selection retains compatible marker DOM"
      (Dom.same_node
         (Dom.node_of_element background)
         (Dom.node_of_element (require ".cm-selectionBackground"))
      && Dom.same_node
           (Dom.node_of_element generic_marker)
           (Dom.node_of_element (require ".contract-marker"))
      && css generic_marker "left" = "5px");
    dispatch (State.Transaction.spec ~selection:(selection 2 5) ());
    check "an explicit selection restarts the blink animation"
      (first_animation = "cm-blink"
      && css cursor_layer "animation-name" = "cm-blink2");
    dispatch
      (State.Transaction.spec
         ~effects:
           [
             State.Compartment.reconfigure draw_compartment
               (Draw.extension ~draw_range_cursor:false ());
           ]
         ());
    check "reconfiguring range cursors keeps empty secondary cursors only"
      (find ".cm-cursor-primary" = None
      && Option.is_some (find ".cm-cursor-secondary")
      && css cursor_layer "animation-duration" = "1.2s");
    dispatch
      (State.Transaction.spec
         ~effects:
           [
             State.Compartment.reconfigure draw_compartment
               (State.Extension.group []);
           ]
         ());
    check
      "removing custom selection restores the browser caret and detaches both \
       layers"
      (find ".cm-cursorLayer" = None
      && find ".cm-selectionLayer" = None
      && css content "caret-color" <> "rgba(0, 0, 0, 0)");
    Result.get_ok
      (Editor.dispatch_specs view
         [ State.Transaction.spec ~selection:(selection 2 6) () ]);
    let before_reset = !measurements in
    let replacement_measurements = ref 0 in
    let state =
      State.Editor_state.create ~doc
        ~extensions:(generic replacement_measurements)
        ()
    in
    Result.get_ok (Editor.set_state view state);
    Editor.measure view;
    check
      "state replacement detaches the old layer and cancels its pending read"
      (!mounts = 2 && !destroys = 1
      && !measurements = before_reset
      && !replacement_measurements > 0
      && Dom.parent (Dom.node_of_element generic_layer) = None);
    Result.get_ok (Editor.destroy view);
    check "destroy detaches all layer nodes and calls cleanup once per mount"
      (!destroys = 2 && find ".cm-layer" = None)
  with
  | () -> cleanup ()
  | exception exn ->
      cleanup ();
      raise exn
