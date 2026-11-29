module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Editor = View.Editor_view
module Browser = Codemirror_ml_melange
module Dom = Browser.Dom
module Input = Browser.Input
module Transfer = Browser.Editor_transfer
module Render = Browser.Editor_render

type data

external data_transfer : unit -> data = "DataTransfer" [@@mel.new]
external set_data : data -> string -> string -> unit = "setData" [@@mel.send]
external get_data : data -> string -> string = "getData" [@@mel.send]
external set_value : Dom.element -> string -> unit = "value" [@@mel.set]
external get_value : Dom.element -> string = "value" [@@mel.get]

let add_file : data -> string -> unit =
  [%mel.raw
    {|(transfer, text) => {
    transfer.items.add(new File([text], "fixture.txt", {type: "text/plain"}))
  }|}]

let send_clipboard : Dom.element -> string -> data Js.null -> bool =
  [%mel.raw
    {|(target, type, clipboardData) => target.dispatchEvent(
    new ClipboardEvent(type, {clipboardData, bubbles: true, cancelable: true})
  )|}]

let send_drag : Dom.element -> string -> data -> int -> bool -> bool =
  [%mel.raw
    {|(target, type, dataTransfer, clientX, copy) => target.dispatchEvent(
    new DragEvent(type, {dataTransfer, clientX, altKey: copy, ctrlKey: copy,
                         bubbles: true, cancelable: true})
  )|}]

let send_without_payload : Dom.element -> string -> bool =
  [%mel.raw
    {|(target, type) => target.dispatchEvent(
    new Event(type, {bubbles: true, cancelable: true})
  )|}]

let wait_until : (unit -> bool) -> string -> unit Js.Promise.t =
  [%mel.raw
    {|(ready, label) => new Promise((resolve, reject) => {
    const deadline = performance.now() + 3000
    function check() {
      if (ready()) resolve()
      else if (performance.now() > deadline) reject(new Error(label))
      else setTimeout(check, 10)
    }
    check()
  })|}]

let delay : int -> unit Js.Promise.t =
  [%mel.raw {|ms => new Promise(resolve => setTimeout(resolve, ms))|}]

let check label condition = if not condition then failwith label
let require label = function Some value -> value | None -> failwith label
let utf16 = State.Utf16.of_utf8
let node = Dom.node_of_element

type editor = {
  root : Dom.root;
  outer : Dom.element;
  content : Dom.element;
  view : Editor.t;
  transfer : Transfer.t;
  renderer : Render.t;
  txs : State.Transaction.t list ref;
  flush : (unit -> unit) ref;
}

let add document parent tag =
  let child = Dom.create_element document tag in
  Dom.append_child (node parent) (node child);
  child

let setup document parent doc selection =
  let root = Dom.Document document in
  let outer = add document parent "div" in
  let content = add document outer "div" in
  Dom.set_attribute content "contenteditable" "true";
  let renderer = Render.create ~root:content () in
  let selection_port =
    require "document selection" (Browser.Selection.get root)
  in
  let browser_point pos =
    require "document point" (Render.dom_at_pos renderer ~pos ~side:1)
  in
  let host =
    {
      View.View_host.inert with
      focus = (fun () -> Dom.focus ~prevent_scroll:true content);
      has_focus =
        (fun () ->
          Option.fold ~none:false
            ~some:(fun active -> Dom.same_node (node active) (node content))
            (Dom.active_element root));
      set_selection =
        (fun range ->
          let anchor = State.Selection_range.anchor range in
          let head = State.Selection_range.head range in
          let direction =
            if anchor <= head then Browser.Selection.Forward else Backward
          in
          Browser.Selection.set selection_port ~direction
            ~anchor:(browser_point anchor) ~focus:(browser_point head));
      render =
        (fun request ->
          let doc = State.Editor_state.doc request.state in
          Render.update renderer
            ?changes:(Option.map State.Change_set.desc request.changes)
            ~doc
            ~ranges:[ (0, State.Text.length doc) ]
            ~decorations:[] ());
      hit_test =
        (fun ~precise point ->
          check "transfer requests the nearest document position" (not precise);
          Some { pos = int_of_float point.x; assoc = 1 });
      destroy = (fun () -> Render.destroy renderer);
    }
  in
  let transfer = ref None and txs = ref [] and flush = ref (fun () -> ()) in
  let update view_update =
    txs := List.rev_append (View.View_update.transactions view_update) !txs;
    if View.View_update.doc_changed view_update then
      let changes =
        View.View_update.changes view_update |> State.Change_set.desc
      in
      Option.iter (fun transfer -> Transfer.update transfer changes) !transfer
  in
  let view =
    Editor.create ~host
      ~doc:(State.Change_set.String (utf16 doc))
      ~selection
      ~extensions:(State.Facet.of_ Editor.update_listener update)
      ()
  in
  let transport =
    Transfer.create ~root ~editor:outer ~content ~view
      ~flush:(fun () -> !flush ())
      ()
  in
  transfer := Some transport;
  let target = Dom.target_of_node (node content) in
  let connect name handler =
    ignore
      (Input.listen target name (fun native ->
           if handler transport native then Input.prevent_default native))
  in
  connect Input.copy Transfer.copy;
  connect Input.cut Transfer.cut;
  connect Input.paste Transfer.paste;
  connect Input.dragstart Transfer.dragstart;
  connect Input.dragend Transfer.dragend;
  connect Input.dragover Transfer.dragover;
  connect Input.dragleave Transfer.dragleave;
  connect Input.drop Transfer.drop;
  { root; outer; content; view; transfer = transport; renderer; txs; flush }

let doc editor =
  State.Editor_state.slice_doc (Editor.state editor.view) ()
  |> State.Utf16.to_utf8

let send editor spec =
  Result.get_ok (Editor.dispatch_specs editor.view [ spec ])

let select editor ?head anchor =
  send editor
    (State.Transaction.spec
       ~selection:(State.Editor_selection.single ?head anchor)
       ())

let insert editor from value =
  let changes =
    State.Change_set.Edit
      { from; to_ = None; insert = Some (String (utf16 value)) }
  in
  send editor (State.Transaction.spec ~changes ())

let selection editor =
  let state = Editor.state editor.view in
  let range =
    State.Editor_selection.main (State.Editor_state.selection state)
  in
  (State.Selection_range.anchor range, State.Selection_range.head range)

let has_event editor event =
  State.Transaction.is_user_event (List.hd !(editor.txs)) event

let use_browser_selection editor pos =
  Dom.focus editor.content;
  let dom_selection = require "selection" (Browser.Selection.get editor.root) in
  let point =
    require "document point" (Render.dom_at_pos editor.renderer ~pos ~side:1)
  in
  Browser.Selection.collapse dom_selection point

let destroy editor =
  Transfer.destroy editor.transfer;
  Result.get_ok (Editor.destroy editor.view)

let test_clipboard document parent =
  let source =
    setup document parent "one\ntwo" (State.Editor_selection.single 1)
  in
  let destination =
    setup document parent "abc\ndef" (State.Editor_selection.single 5)
  in
  let clipboard = data_transfer () in
  set_data clipboard "text/html" "<strong>foreign</strong>";
  let browser_clipboard = Js.Null.return clipboard in
  use_browser_selection destination 5;
  check "copy bubbles through another editor without claiming its selection"
    (send_clipboard source.content "copy" browser_clipboard
    && get_data clipboard "text/html" <> "");
  use_browser_selection source 1;
  check "linewise copy replaces existing clipboard types"
    ((not (send_clipboard source.content "copy" browser_clipboard))
    && get_data clipboard "text/plain" = "one"
    && get_data clipboard "text/html" = "");
  use_browser_selection destination 5;
  check "paste in another editor uses the linewise marker"
    ((not (send_clipboard destination.content "paste" browser_clipboard))
    && doc destination = "abc\none\ndef"
    && selection destination = (9, 9)
    && has_event destination "input.paste");
  select destination ~head:3 0;
  check "cut writes the selected text and deletes it transactionally"
    ((not (send_clipboard destination.content "cut" browser_clipboard))
    && get_data clipboard "text/plain" = "abc"
    && doc destination = "\none\ndef"
    && has_event destination "delete.cut");
  let uri = data_transfer () in
  set_data uri "text/uri-list" "example:link";
  (destination.flush := fun () -> select destination 4);
  check "URI paste uses the selection committed during the flush"
    ((not (send_clipboard destination.content "paste" (Js.Null.return uri)))
    && doc destination = "\noneexample:link\ndef");
  destroy source;
  destroy destination

let test_drag document parent =
  let editor =
    setup document parent "ABCDE" (State.Editor_selection.single ~head:3 1)
  in
  let payload = data_transfer () in
  check "drop without a transfer allows the browser default"
    (send_without_payload editor.content "drop" && doc editor = "ABCDE");
  use_browser_selection editor 1;
  check "dragstart populates native text while allowing the drag"
    (send_drag editor.content "dragstart" payload 1 false
    && get_data payload "Text" = "BC"
    && Transfer.is_dragging editor.transfer);
  check "dragover and dragleave allow the browser default"
    (send_drag editor.content "dragover" payload 5 false
    && send_drag editor.content "dragleave" payload 5 false);
  insert editor 0 "!";
  check "move drop deletes the mapped range and selects its new location"
    ((not (send_drag editor.content "drop" payload 6 false))
    && doc editor = "!ADEBC"
    && selection editor = (4, 6)
    && has_event editor "move.drop"
    && not (Transfer.is_dragging editor.transfer));
  ignore (send_drag editor.content "dragstart" payload 4 false);
  check "drop-time copy modifier preserves the source"
    ((not (send_drag editor.content "drop" payload 0 true))
    && doc editor = "BC!ADEBC"
    && selection editor = (0, 2)
    && has_event editor "input.drop");
  ignore (send_drag editor.content "dragstart" payload 1 false);
  check "dragend clears the source without canceling the browser"
    (send_drag editor.content "dragend" payload 1 false
    && not (Transfer.is_dragging editor.transfer));
  destroy editor

let test_capture document parent =
  let editor = setup document parent "ABC" (State.Editor_selection.single 1) in
  let textarea () =
    require "clipboard fallback textarea"
      (Dom.query_selector editor.root "textarea")
  in
  use_browser_selection editor 1;
  check "copy fallback permits the native action"
    (send_clipboard editor.content "copy" Js.Null.empty
    && get_value (textarea ()) = "ABC");
  wait_until
    (fun () -> Dom.query_selector editor.root "textarea" = None)
    "copy capture was not removed"
  |> Js.Promise.then_ (fun () ->
      check "paste fallback permits the native action"
        (send_without_payload editor.content "paste");
      select editor 2;
      set_value (textarea ()) "X";
      wait_until
        (fun () -> doc editor = "ABXC")
        "paste fallback used stale state")
  |> Js.Promise.then_ (fun () ->
      check "completed paste refocuses the editor and cleans up the capture"
        (Editor.has_focus editor.view
        && Dom.query_selector editor.root "textarea" = None
        && has_event editor "input.paste");
      ignore (send_clipboard editor.content "paste" Js.Null.empty);
      set_value (textarea ()) "discard";
      destroy editor;
      check "teardown removes pending captures"
        (Dom.query_selector editor.root "textarea" = None);
      Js.Promise.resolve ())

let test_files document parent =
  let editor = setup document parent "AB" (State.Editor_selection.single 0) in
  let payload = data_transfer () in
  set_data payload "Text" "ignored";
  List.iter (add_file payload) [ "one"; "\000\001binary"; "three" ];
  check "file transfer suppresses native insertion immediately"
    ((not (send_drag editor.content "drop" payload 1 false))
    && doc editor = "AB");
  insert editor 0 "Z";
  wait_until
    (fun () -> doc editor = "Zone\nthreeAB")
    "files did not insert in transfer order against the latest document"
  |> Js.Promise.then_ (fun () ->
      check "file drop selects the inserted text and refocuses"
        (selection editor = (1, 10)
        && has_event editor "input.drop"
        && Editor.has_focus editor.view);
      ignore (send_drag editor.content "drop" payload 0 false);
      destroy editor;
      delay 80)
  |> Js.Promise.then_ (fun () ->
      check "a destroyed editor discards pending file reads"
        (doc editor = "Zone\nthreeAB");
      Js.Promise.resolve ())

let run () =
  let document = require "document" (Dom.global_document ()) in
  let parent = require "body" (Dom.body document) in
  test_clipboard document parent;
  test_drag document parent;
  test_capture document parent
  |> Js.Promise.then_ (fun () -> test_files document parent)
