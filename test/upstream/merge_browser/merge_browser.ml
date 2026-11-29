module Browser = Codemirror_merge_melange
module Dom = Browser.Dom
module State = Browser.State
module Split = Browser.Merge.Mergeview
module Unified = Browser.Merge.Unified
module Editor = Browser.View.Editor_view
module Geometry = Codemirror_ml_melange.Geometry

type mouse_event

external mouse_event : string -> < bubbles : bool; cancelable : bool > Js.t -> mouse_event
  = "MouseEvent"
[@@mel.new]

external deliver : Dom.element -> mouse_event -> bool = "dispatchEvent" [@@mel.send]
external text_content : Dom.element -> string = "textContent" [@@mel.get]

let expect condition message = if not condition then failwith message
let root () = Dom.Document (Option.get (Dom.global_document ()))
let query selector = Dom.query_selector (root ()) selector
let find selector =
  match query selector with Some elt -> elt | None -> failwith ("missing " ^ selector)

let send elt name =
  deliver elt (mouse_event name [%mel.obj { bubbles = true; cancelable = true }])

let utf16 = State.Utf16.of_utf8
let contents view = State.Editor_state.slice_doc (Editor.state view) () |> State.Utf16.to_utf8

let editor doc : Split.editor_config =
  { doc = Some (String (utf16 doc)); selection = None; extensions = State.Extension.empty }

let sync controller =
  Editor.measure (Split.a controller);
  Editor.measure (Split.b controller);
  Split.measure controller;
  Editor.measure (Split.a controller);
  Editor.measure (Split.b controller)

let split_controls () =
  let a = "before\nchanged 🦊\nextra\navailable"
  and b = "before\nreplaced 🐯\navailable" in
  let browser =
    Browser.create_split ~root:(root ()) ~parent:(Dom.node_of_element (find "#split"))
      ~revert:B_to_a ~a:(editor a) ~b:(editor b) ()
  in
  let controller = Browser.controller browser in
  sync controller;
  ignore (find "#split .cm-merge-a .cm-deletedLine");
  ignore (find "#split .cm-merge-b .cm-insertedLine");
  ignore (find "#split .cm-changeGutter .cm-changedLineGutter");
  ignore (find "#split .cm-mergeSpacer");
  let y selector = Geometry.top (Geometry.element_box (find selector)) in
  let last_a = "#split .cm-merge-a .cm-line:last-child"
  and last_b = "#split .cm-merge-b .cm-line:last-child" in
  expect (abs_float (y last_a -. y last_b) <= 1.) "unequal chunks align following lines";
  let button = find "#split button[data-chunk='0']" in
  expect (text_content button = "⇜") "left-pointing default revert";
  expect (Result.is_ok (Split.reconfigure controller ~orientation:B_a ())) "switch visual orientation";
  ignore (find "#split .cm-mergeViewEditor:first-child .cm-merge-b");
  let button = find "#split button[data-chunk='0']" in
  expect (text_content button = "⇝") "reconfigured orientation updates revert direction";
  expect (not (send button "mousedown")) "revert prevents the mousedown default";
  expect (contents (Split.a controller) = b) "revert copies B into A";
  sync controller;
  expect (Option.is_none (query "#split button[data-chunk]")) "no controls without chunks";
  Browser.destroy browser;
  expect (Option.is_none (query "#split .cm-mergeView")) "destroy removes root"

let split_scroll () =
  let after = String.concat "\n" (List.init 600 (fun i -> Printf.sprintf "line %03d" i)) in
  let browser =
    Browser.create_split ~root:(root ()) ~parent:(Dom.node_of_element (find "#split"))
      ~revert:A_to_b ~a:(editor ("old\n" ^ after)) ~b:(editor ("new\n" ^ after)) ()
  in
  let controller = Browser.controller browser in
  sync controller;
  ignore (find "#split button[data-chunk='0']");
  let outer = Browser.element browser in
  Dom.set_scroll_top outer 7000.;
  expect (Dom.scroll_top outer > 1000.) "the split outer element owns vertical scrolling";
  sync controller;
  let a = Editor.viewport (Split.a controller) and b = Editor.viewport (Split.b controller) in
  expect (a.from > 0 && b.from > 0) "one outer scroll moves both viewports";
  expect (Option.is_none (query "#split button[data-chunk='0']")) "offscreen controls are removed";
  Browser.destroy browser

let unified_actions () =
  let binding =
    Browser.bind_unified ~root:(root ()) ~editor:(find "#unified")
      ~scroller:(find "#unified-scroll") ~content:(find "#unified-content") ()
  in
  let view =
    Editor.create ~host:binding.host ~doc:(String (utf16 "one\nnew 🐯\nend"))
      ~extensions:(Unified.unified_merge_view ~original:(String (utf16 "one\nold 🦊\nend")) ())
      ()
  in
  binding.attach view;
  Editor.measure view;
  let deleted = find "#unified .cm-deletedChunk .cm-deletedLine" in
  expect (text_content deleted = "old 🦊") "original UTF-16 renders in the deleted widget";
  ignore (find "#unified .cm-changeGutter .cm-deletedLineGutter");
  expect (not (send (find "#unified button[name=reject]") "mousedown")) "reject is handled";
  expect (contents view = "one\nold 🦊\nend") "reject restores the source";
  let edit = State.Change_set.Edit { from = 4; to_ = Some 10; insert = Some (String (utf16 "new 🐯")) } in
  expect (Result.is_ok (Editor.dispatch_specs view [ State.Transaction.spec ~changes:edit () ])) "new chunk from local edit";
  Editor.measure view;
  expect (not (send (find "#unified button[name=accept]") "mousedown")) "accept is handled";
  expect (contents view = "one\nnew 🐯\nend") "accept keeps the edit";
  expect (Option.is_none (query "#unified .cm-deletedChunk")) "accept clears the deleted widget";
  expect (Result.is_ok (Editor.destroy view)) "destroy unified editor"

let cases =
  [
    ("Split aligned decorations and revert control", split_controls);
    ("Split outer scroll clips both viewports", split_scroll);
    ("Unified deleted widget and action routing", unified_actions);
  ]

let run () =
  List.iter
    (fun (name, case) ->
      try case () with Failure message -> failwith (name ^ ": " ^ message))
    cases
