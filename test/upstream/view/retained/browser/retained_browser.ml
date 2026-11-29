(* CodeMirror view 6.44.2 test/webtest-draw.ts and
   test/webtest-draw-decoration.ts. Copyright (C) Marijn Haverbeke and others,
   MIT license. *)

module Browser = Codemirror_ml_melange
module Dom = Browser.Dom
module Render = Browser.Editor_render
module State = Codemirror_ml_state
module Editor = Codemirror_ml_view.Editor_view
module Decoration = Codemirror_ml_view.Decoration
module Widget = Decoration.Widget.Make (String) ()

let check message ok = if not ok then failwith message
let child node index = Option.get (Dom.child_at node index)

let with_view ?widgets ?extensions text f =
  let document = Option.get (Dom.global_document ()) in
  let body = Dom.node_of_element (Option.get (Dom.body document)) in
  let editor = Dom.create_element document "div" in
  let scroller = Dom.create_element document "div" in
  let content = Dom.create_element document "div" in
  let root = Dom.node_of_element editor
  and node = Dom.node_of_element content in
  Dom.append_child body root;
  Dom.append_child root (Dom.node_of_element scroller);
  Dom.append_child (Dom.node_of_element scroller) node;
  Fun.protect
    ~finally:(fun () -> Dom.remove_child body root)
    (fun () ->
      let binding =
        Browser.Editor_host.bind_retained ~root:(Document document) ~editor
          ~scroller ~content
          ?widgets:(Option.map (fun wrap -> wrap document) widgets)
          ()
      in
      let doc = State.Change_set.String (State.Utf16.of_utf8 text) in
      let view = Editor.create ~host:binding.host ~doc ?extensions () in
      Fun.protect
        ~finally:(fun () -> Result.get_ok (Editor.destroy view))
        (fun () ->
          binding.attach view;
          f document view node))

let dispatch view spec = Result.get_ok (Editor.dispatch_specs view [ spec ])

let redraws_lazily () =
  with_view "one\ntwo\nthree" (fun _ view node ->
      let first = child node 0
      and edited = child node 1
      and last = child node 2 in
      let first_text = child first 0 and last_text = child last 0 in
      let changes : State.Change_set.spec =
        Edit
          {
            from = 5;
            to_ = None;
            insert = Some (String (State.Utf16.of_utf8 "x"));
          }
      in
      dispatch view (State.Transaction.spec ~changes ());
      check "first text has the same parent"
        (Option.fold ~none:false ~some:(Dom.same_node first)
           (Dom.parent first_text));
      check "last text has the same parent"
        (Option.fold ~none:false ~some:(Dom.same_node last)
           (Dom.parent last_text));
      check "all three original line nodes remain attached"
        (List.for_all (Dom.contains node) [ first; edited; last ]);
      let edited_text = Option.get (Dom.as_text (child edited 0)) in
      check "the edited line shows the change"
        (Browser.Utf16.to_js_string (Dom.text edited_text) = "txwo"))

let block_widgets current () =
  let widgets document : Render.widget_host =
    {
      mount =
        (fun widget ->
          let hr = Dom.create_element document "hr" in
          Dom.set_attribute hr "data-name" (Option.get (Widget.content widget));
          Some hr);
      update = (fun _ ~previous:_ _ -> false);
      destroy = (fun _ _ -> ());
      editable = (fun _ -> false);
      coords = (fun _ _ ~offset:_ ~side:_ -> None);
    }
  in
  let block side name pos =
    Decoration.range ~from:pos ~to_:pos
      (Decoration.widget ~block:true ~side (Widget.create name))
  in
  let leading = block (-1) "A" 0 in
  let decorations name =
    State.Facet.of_ Editor.decorations
      (Static (Decoration.set [ leading; block 1 name 7 ]))
  in
  let decor = State.Compartment.create () in
  let extensions = State.Compartment.of_ decor (decorations "B") in
  with_view ~widgets ~extensions "foo\nbar" (fun document view node ->
      let check_contents name =
        check "two lines surrounded by the expected widgets"
          (Dom.child_count node = 4);
        let marker name =
          Dom.query_selector (Document document) ("hr[data-name='" ^ name ^ "']")
          |> Option.get |> Dom.node_of_element
        in
        check "widget contents are in document order"
          (Dom.same_node (child node 0) (marker "A")
          && Dom.same_node (child node 3) (marker name))
      in
      check_contents "B";
      let first = child node 0 and last = child node 3 in
      let effects =
        [ State.Compartment.reconfigure decor (decorations current) ]
      in
      dispatch view (State.Transaction.spec ~effects ());
      check_contents current;
      check "the unchanged leading widget keeps its DOM node"
        (Dom.same_node first (child node 0));
      check "widget DOM identity follows its equality"
        (Dom.same_node last (child node 3) = String.equal current "B"))

let setup_highlighting () =
  let module Setup = Codemirror_ml_view.Setup_highlight in
  let extensions =
    State.Extension.group
      [ Setup.highlight_special_chars (); Setup.highlight_active_line () ]
  in
  with_view ~extensions "a\x00b\nc" (fun document view node ->
      let find selector =
        Dom.query_selector (Document document) selector
        |> Option.get |> Dom.node_of_element
      in
      let check_highlights ~line ~name ~code =
        check "the selection head determines the active line"
          (Dom.same_node (child node line) (find ".cm-activeLine"));
        let description = "Control character " ^ name in
        let widget =
          find
            ("span.cm-specialChar[contenteditable=false][title='" ^ description
           ^ "'][aria-label='" ^ description ^ "']")
        in
        let text = Option.get (Dom.as_text (child widget 0)) in
        check "the replacement renders its control picture"
          (Browser.Utf16.to_code_units (Dom.text text) = [| code |])
      in
      check_highlights ~line:0 ~name:"null" ~code:0x2400;
      let changes : State.Change_set.spec =
        Edit
          {
            from = 1;
            to_ = Some 2;
            insert = Some (String (State.Utf16.of_utf8 "\x07"));
          }
      in
      dispatch view
        (State.Transaction.spec ~changes
           ~selection:(State.Editor_selection.single 4)
           ());
      check_highlights ~line:1 ~name:"bell" ~code:0x2407)

let tests =
  [
    ("EditorView drawing redraws lazily", redraws_lazily);
    ( "EditorView decoration block widgets doesn't redraw unchanged widgets",
      block_widgets "B" );
    ( "EditorView decoration block widgets does redraw changed widgets",
      block_widgets "C" );
    ("EditorView setup highlighting renders and updates", setup_highlighting);
  ]

let run () =
  List.map
    (fun (name, run) ->
      run ();
      name)
    tests
  |> String.concat "\n"
