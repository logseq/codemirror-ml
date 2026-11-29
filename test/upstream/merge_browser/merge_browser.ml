module Browser = Codemirror_merge_melange
module Dom = Browser.Dom
module State = Browser.State
module Split = Browser.Merge.Mergeview
module Unified = Browser.Merge.Unified
module Editor = Browser.View.Editor_view
module Geometry = Codemirror_ml_melange.Geometry
module Utf16 = Codemirror_ml_melange.Utf16

type mouse_event

external mouse_event :
  string -> < bubbles : bool ; cancelable : bool > Js.t -> mouse_event
  = "MouseEvent"
[@@mel.new]

external deliver : Dom.element -> mouse_event -> bool = "dispatchEvent"
[@@mel.send]

external text_content : Dom.element -> string = "textContent" [@@mel.get]
external request_frame : (float -> unit) -> int = "requestAnimationFrame"

let frame () =
  Js.Promise.make (fun ~resolve ~reject:_ ->
      ignore (request_frame (fun time -> (resolve time [@u]))))

let rec after_layout ~frames check =
  if check () then Js.Promise.resolve ()
  else if frames = 0 then
    Js.Promise.reject
      (Failure "scroll did not settle both panes and their controls")
  else
    frame ()
    |> Js.Promise.then_ (fun _ -> after_layout ~frames:(frames - 1) check)

let expect condition message = if not condition then failwith message
let root () = Dom.Document (Option.get (Dom.global_document ()))
let query selector = Dom.query_selector (root ()) selector

let find selector =
  match query selector with
  | Some elt -> elt
  | None -> failwith ("missing " ^ selector)

let send elt name =
  deliver elt
    (mouse_event name [%mel.obj { bubbles = true; cancelable = true }])

let utf16 = State.Utf16.of_utf8

let contents view =
  State.Editor_state.slice_doc (Editor.state view) () |> State.Utf16.to_utf8

let editor ?(extensions = State.Extension.empty) doc : Split.editor_config =
  {
    doc = Some (String (utf16 doc));
    selection = None;
    extensions;
  }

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
    Browser.create_split ~root:(root ())
      ~parent:(Dom.node_of_element (find "#split"))
      ~revert:B_to_a ~a:(editor a) ~b:(editor b) ()
  in
  let controller = Browser.controller browser in
  sync controller;
  ignore (find "#split .cm-merge-a .cm-deletedLine");
  ignore (find "#split .cm-merge-b .cm-insertedLine");
  ignore (find "#split .cm-changeGutter .cm-changedLineGutter");
  ignore (find "#split .cm-mergeSpacer");
  let y selector = Geometry.top (Geometry.element_box (find selector)) in
  let last_a = "#split .cm-merge-a .cm-line:nth-last-child(1 of .cm-line)"
  and last_b = "#split .cm-merge-b .cm-line:nth-last-child(1 of .cm-line)" in
  expect
    (abs_float (y last_a -. y last_b) <= 1.)
    "unequal chunks align following lines";
  let button = find "#split button[data-chunk='0']" in
  expect
    (text_content button = Utf16.decode_utf8 "⇜")
    "left-pointing default revert";
  expect
    (Result.is_ok (Split.reconfigure controller ~orientation:B_a ()))
    "switch visual orientation";
  sync controller;
  ignore (find "#split .cm-mergeViewEditor:first-child .cm-merge-b");
  let button = find "#split button[data-chunk='0']" in
  expect
    (text_content button = Utf16.decode_utf8 "⇝")
    "reconfigured orientation updates revert direction";
  expect (not (send button "mousedown")) "revert prevents the mousedown default";
  expect (contents (Split.a controller) = b) "revert copies B into A";
  sync controller;
  expect
    (Option.is_none (query "#split button[data-chunk]"))
    "no controls without chunks";
  Browser.destroy browser;
  expect (Option.is_none (query "#split .cm-mergeView")) "destroy removes root"

let split_scroll () =
  let after =
    String.concat "\n" (List.init 600 (fun i -> Printf.sprintf "line %03d" i))
  in
  let browser =
    Browser.create_split ~root:(root ())
      ~parent:(Dom.node_of_element (find "#split"))
      ~revert:A_to_b
      ~a:(editor ("old\n" ^ after))
      ~b:(editor ("new\n" ^ after))
      ()
  in
  let controller = Browser.controller browser in
  sync controller;
  ignore (find "#split button[data-chunk='0']");
  let outer = Browser.element browser in
  Dom.set_scroll_top outer 7000.;
  expect
    (Dom.scroll_top outer > 1000.)
    "the split outer element owns vertical scrolling";
  after_layout ~frames:12 (fun () ->
      let a = Editor.viewport (Split.a controller)
      and b = Editor.viewport (Split.b controller) in
      a.from > 0 && b.from > 0
      && Option.is_none (query "#split button[data-chunk='0']"))
  |> Js.Promise.then_ (fun () ->
      Browser.destroy browser;
      Js.Promise.resolve ())

let split_folds_and_gutters () =
  let common =
    List.init 35 (fun i -> Printf.sprintf "common %d" i) |> String.concat "\n"
  in
  let extensions = Codemirror_ml_codemirror.basic_setup in
  let browser =
    Browser.create_split ~root:(root ())
      ~parent:(Dom.node_of_element (find "#split"))
      ~collapse:{ margin = 1; min_size = 4 }
      ~a:(editor ~extensions ("old\n" ^ common))
      ~b:(editor ~extensions ("new\n" ^ common))
      ()
  in
  let controller = Browser.controller browser in
  sync controller;
  let preset_columns =
    List.map (fun selector -> (selector, Dom.node_of_element (find selector)))
      [ "#split .cm-merge-a .cm-lineNumbers";
        "#split .cm-merge-a .cm-foldGutter";
        "#split .cm-merge-b .cm-lineNumbers";
        "#split .cm-merge-b .cm-foldGutter" ]
  in
  let check_preset_columns () =
    List.iter (fun (selector, node) ->
        expect (Dom.same_node node (Dom.node_of_element (find selector)))
          "preset gutter stays mounted when MergeView changes its gutter")
      preset_columns
  in
  ignore (find "#split .cm-changeGutter .cm-changedLineGutter");
  let folded = find "#split .cm-merge-a .cm-collapsedLines" in
  ignore (find "#split .cm-merge-b .cm-collapsedLines");
  ignore (send folded "click");
  expect
    (Option.is_none (query "#split .cm-collapsedLines"))
    "click expands both panes";
  expect
    (Result.is_ok (Split.reconfigure controller ~gutter:false ()))
    "disable gutter";
  expect
    (Option.is_none (query "#split .cm-changeGutter"))
    "disabled gutter is detached";
  check_preset_columns ();
  expect
    (Result.is_ok (Split.reconfigure controller ~gutter:true ()))
    "enable gutter";
  ignore (find "#split .cm-changeGutter .cm-changedLineGutter");
  check_preset_columns ();
  Browser.destroy browser

let unified_actions () =
  let binding =
    Browser.bind_unified ~root:(root ()) ~editor:(find "#unified")
      ~scroller:(find "#unified-scroll") ~content:(find "#unified-content") ()
  in
  let view =
    Editor.create ~host:binding.host
      ~doc:(String (utf16 "one\nnew 🐯\nend"))
      ~extensions:
        (Unified.unified_merge_view
           ~original:(String (utf16 "one\nold 🦊\nend"))
           ())
      ()
  in
  binding.attach view;
  Editor.measure view;
  let deleted = find "#unified .cm-deletedChunk .cm-deletedLine" in
  expect
    (text_content deleted = Utf16.decode_utf8 "old 🦊")
    "original UTF-16 renders in the deleted widget";
  ignore (find "#unified .cm-changeGutter .cm-deletedLineGutter");
  expect
    (not (send (find "#unified button[name=reject]") "mousedown"))
    "reject is handled";
  expect (contents view = "one\nold 🦊\nend") "reject restores the source";
  let edit =
    State.Change_set.Edit
      { from = 4; to_ = Some 10; insert = Some (String (utf16 "new 🐯")) }
  in
  expect
    (Result.is_ok
       (Editor.dispatch_specs view [ State.Transaction.spec ~changes:edit () ]))
    "new chunk from local edit";
  Editor.measure view;
  expect
    (not (send (find "#unified button[name=accept]") "mousedown"))
    "accept is handled";
  expect (contents view = "one\nnew 🐯\nend") "accept keeps the edit";
  expect
    (Option.is_none (query "#unified .cm-deletedChunk"))
    "accept clears the deleted widget";
  expect (Result.is_ok (Editor.destroy view)) "destroy unified editor"

let cases =
  [
    ( "Split aligned decorations and revert control",
      fun () ->
        split_controls ();
        Js.Promise.resolve () );
    ("Split outer scroll clips both viewports", split_scroll);
    ( "Split fold expansion and gutter reconfiguration",
      fun () ->
        split_folds_and_gutters ();
        Js.Promise.resolve () );
    ( "Unified deleted widget and action routing",
      fun () ->
        unified_actions ();
        Js.Promise.resolve () );
  ]

let run () =
  List.fold_left
    (fun pending (name, case) ->
      pending
      |> Js.Promise.then_ (fun () ->
          try case () with Failure message -> failwith (name ^ ": " ^ message)))
    (Js.Promise.resolve ()) cases
