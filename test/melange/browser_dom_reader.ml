(* The browser mutations and assertions follow CodeMirror view 6.44.2
   test/webtest-domchange.ts. Copyright (C) 2018-2021 by Marijn Haverbeke and
   others. MIT license. *)

module Browser = Codemirror_ml_melange
module Dom = Browser.Dom
module Render = Browser.Editor_render
module Reader = Browser.Dom_reader
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Decoration = View.Decoration

external set_inner_html : Dom.element -> Js.String.t -> unit = "innerHTML"
[@@mel.set]

external set_text_content : Dom.node -> Js.String.t -> unit = "textContent"
[@@mel.set]

external text_content : Dom.node -> Js.String.t = "textContent" [@@mel.get]

external get_attribute : Dom.element -> Js.String.t -> Js.String.t option
  = "getAttribute"
[@@mel.send] [@@mel.return null_to_opt]

let check message result = if not result then failwith message
let get message = function Some value -> value | None -> failwith message
let utf16 = State.Utf16.of_utf8

type fixture = {
  document : Dom.document;
  root : Dom.element;
  render : Render.t;
  observer : Reader.t;
  selection : Browser.Selection.t;
  mutable state : State.Editor_state.t;
  mutable decorations : Decoration.set list;
}

let root fixture = Dom.node_of_element fixture.root
let child node index = get "missing child" (Dom.child_at node index)
let element node = get "expected element" (Dom.as_element node)
let line fixture index = child (root fixture) index

let point fixture pos =
  get "missing text position" (Render.dom_at_pos fixture.render ~pos ~side:1)

let node fixture pos = (point fixture pos).node
let set_text fixture pos value = set_text_content (node fixture pos) value

let new_element fixture tag =
  Dom.node_of_element (Dom.create_element fixture.document tag)

let append_text fixture node value =
  Dom.append_child node
    (Dom.node_of_text
       (Dom.create_text fixture.document (Browser.Utf16.of_js_string value)))

let read fixture =
  Reader.flush fixture.observer ~state:fixture.state
    ?selection:(Browser.Selection.read fixture.selection)
    ()

let commit fixture ?(preference = View.Domchange.Start) ?handle
    ?(map_decorations =
      fun changes -> List.map (fun set -> Decoration.map set changes)) =
  function
  | Reader.No_change -> ()
  | Redraw ->
      Reader.ignore fixture.observer (fun () ->
          Render.restore_dom fixture.render)
  | Changed window ->
      let apply transaction =
        let changes =
          State.Change_set.desc (State.Transaction.changes transaction)
        in
        fixture.state <- State.Transaction.state transaction;
        fixture.decorations <- map_decorations changes fixture.decorations;
        let doc = State.Editor_state.doc fixture.state in
        Reader.ignore fixture.observer (fun () ->
            ignore
              (Render.update fixture.render ~changes ~doc
                 ~ranges:[ (0, State.Text.length doc) ]
                 ~decorations:fixture.decorations ()))
      in
      let handle =
        Option.map
          (fun handle edit ~default -> handle apply edit ~default)
          handle
      in
      let edit =
        View.Domchange.detect_state_edit fixture.state ~from:window.from
          ~to_:window.to_ ~new_text:window.new_text ~type_over:window.type_over
          preference
      in
      let new_main =
        Option.map
          (fun (selection : Reader.positions) ->
            State.Selection_range.range ~anchor:selection.anchor selection.head)
          window.selection
      in
      Option.iter
        (fun edit ->
          let _, transaction =
            View.Domchange.apply_edit ?handle View.Input.initial
              ~state:fixture.state ~now_ms:0. ~new_main
              ~composition_span_after:window.composition_span_after
              ~atomic_boundary:None edit
          in
          Option.iter apply transaction)
        edit;
      Reader.ignore fixture.observer (fun () ->
          Render.restore_dom fixture.render)

let flush fixture ?preference ?handle ?map_decorations () =
  commit fixture ?preference ?handle ?map_decorations (read fixture)

let with_fixture ?selection ?extensions ?(decorations = []) ?ranges
    ?block_wrappers ?widgets doc f =
  let document = get "document" (Dom.global_document ()) in
  let body = Dom.node_of_element (get "body" (Dom.body document)) in
  let root = Dom.create_element document "div" in
  let root_node = Dom.node_of_element root in
  Dom.set_attribute root "contenteditable" "true";
  Dom.append_child body root_node;
  let state =
    State.Editor_state.create
      ~doc:(String (utf16 doc))
      ?selection ?extensions ()
  in
  let doc = State.Editor_state.doc state in
  let ranges = Option.value ranges ~default:[ (0, State.Text.length doc) ] in
  let render =
    Render.create
      ?widgets:(Option.map (fun make -> make document) widgets)
      ~root ()
  in
  let selection =
    get "selection" (Browser.Selection.get (Dom.Document document))
  in
  Browser.Selection.clear selection;
  ignore (Render.update render ?block_wrappers ~doc ~ranges ~decorations ());
  let observer =
    get "observer" (Reader.create ~root ~render ~on_pending:(fun () -> ()))
  in
  Reader.start observer;
  let remove () =
    Reader.stop observer;
    Render.destroy render;
    Dom.remove_child body root_node
  in
  match
    f { document; root; render; observer; selection; state; decorations }
  with
  | () -> remove ()
  | exception exn ->
      remove ();
      raise exn

let doc fixture expected =
  let actual =
    State.Editor_state.slice_doc fixture.state () |> State.Utf16.to_utf8
  in
  if actual <> expected then
    failwith (Printf.sprintf "expected document %S, got %S" expected actual)

let edit fixture change expected =
  change ();
  flush fixture ();
  doc fixture expected

let notices_text_changes () =
  with_fixture "foo\nbar" (fun f ->
      edit f (fun () -> set_text f 1 "froo") "froo\nbar")

let browser_enter () =
  with_fixture "foo\nbar" (fun f ->
      edit f
        (fun () ->
          Dom.append_child (line f 0) (new_element f "br");
          Dom.append_child (line f 0) (new_element f "br"))
        "foo\n\nbar")

let deleting_lines () =
  with_fixture "1\n2\n3\n4\n5\n6" (fun f ->
      edit f
        (fun () ->
          for _ = 1 to 4 do
            Dom.remove_child (root f) (line f 1)
          done)
        "1\n6")

let large_insertions () =
  with_fixture "okay" (fun f ->
      let text = "ayayayayayay" in
      edit f
        (fun () ->
          for _ = 1 to 100 do
            let div = new_element f "div" in
            append_text f div text;
            Dom.append_child (line f 0) div
          done)
        ("okay" ^ String.concat "" (List.init 100 (fun _ -> "\n" ^ text))))

let selection_head f =
  State.Selection_range.head
    (State.Editor_selection.main (State.Editor_state.selection f.state))

let ambiguous_backspace () =
  with_fixture "foo" ~selection:(State.Editor_selection.single 2) (fun f ->
      set_text f 1 "fo";
      flush f ~preference:View.Domchange.End ();
      check "selection head" (selection_head f = 1))

let end_of_long_document () =
  let prefix = String.concat "" (List.init 15 (fun _ -> "foo\nbar\n")) in
  with_fixture prefix (fun f ->
      edit f (fun () -> set_text_content (node f (8 * 15)) "a") (prefix ^ "a"))

let replace_selection anchor head replacement =
  let selection = State.Editor_selection.single anchor ~head in
  with_fixture "foo\nbar" ~selection (fun f ->
      edit f (fun () -> set_text_content (root f) replacement) replacement)

let appending () =
  with_fixture "foo\nbar" ~selection:(State.Editor_selection.single 7) (fun f ->
      edit f
        (fun () -> Dom.append_child (root f) (new_element f "div"))
        "foo\nbar\n")

let delete_with_html html expected =
  with_fixture "foo\nbar\n\nbaz" (fun f ->
      edit f (fun () -> set_inner_html f.root html) expected)

let collapsed_text () =
  let decorations =
    [
      Decoration.set [ Decoration.range (Decoration.replace ()) ~from:1 ~to_:3 ];
    ]
  in
  with_fixture "abcd" ~decorations (fun f ->
      set_text f 0 "x";
      flush f ~map_decorations:(fun _ _ -> []) ();
      doc f "xbcd")

let preserves_text_node replacement =
  with_fixture "abcd" (fun f ->
      let text = node f 1 in
      let monitor =
        get "write monitor" (Browser.Dom_observer.create f.root (fun _ -> ()))
      in
      Browser.Dom_observer.start monitor;
      set_text_content text replacement;
      ignore (Browser.Dom_observer.take_records monitor);
      flush f ();
      let records = Browser.Dom_observer.take_records monitor in
      Browser.Dom_observer.stop monitor;
      doc f replacement;
      check "browser's text node retained" (Dom.same_node text (node f 1));
      check "accepting native text does not rewrite it"
        (Browser.Dom_observer.length records = 0))

let widget_host tag document : Render.widget_host =
  {
    mount = (fun _ -> Some (Dom.create_element document tag));
    destroy = (fun _ _ -> ());
    update = (fun _ ~previous:_ _ -> true);
    editable = (fun _ -> false);
    coords = (fun _ _ ~offset:_ ~side:_ -> None);
  }

let widgets ?block tag positions =
  let widget = Decoration.widget ?block (Decoration.Widget.create ()) in
  let ranges =
    List.map (fun pos -> Decoration.range widget ~from:pos ~to_:pos) positions
  in
  (widget_host tag, [ Decoration.set ranges ])

let block_widget () =
  let widgets, decorations = widgets "div" [ 4 ] in
  with_fixture "abcd" ~widgets ~decorations (fun f ->
      edit f (fun () -> append_text f (line f 0) "x") "abcdx")

let changes_ending_on_widget () =
  let widgets, decorations = widgets "strong" [ 2; 7 ] in
  with_fixture "one two thr" ~widgets ~decorations (fun f ->
      let widget =
        let rec find seen index =
          let node = child (line f 0) index in
          if Dom.node_name node <> "STRONG" then find seen (index + 1)
          else if seen then node
          else find true (index + 1)
        in
        find false 0
      in
      edit f
        (fun () ->
          set_text f 6 "e";
          Dom.remove_child (line f 0) widget)
        "one thr")

let input_handler () =
  with_fixture "abc" (fun f ->
      let handle apply (edit : View.Domchange.edit) ~default:_ =
        let from = edit.replaced.from_ in
        let to_ = Some edit.replaced.to_ in
        let insert =
          let text =
            State.Text.to_string edit.inserted |> State.Utf16.to_utf8
          in
          Some (State.Change_set.String (utf16 (String.uppercase_ascii text)))
        in
        apply
          (State.Editor_state.update f.state
             [ State.Transaction.spec ~changes:(Edit { from; to_; insert }) () ]);
        true
      in
      append_text f (line f 0) "d";
      flush f ~handle ();
      doc f "abcD")

let read_only () =
  let extensions = State.Facet.of_ State.Editor_state.read_only_facet true in
  with_fixture "abc" ~extensions (fun f ->
      edit f (fun () -> set_text f 0 "abx") "abc";
      check "read-only DOM restored" (text_content (root f) = "abc"))

let crlf ?extensions expected () =
  with_fixture "abc" ?extensions (fun f ->
      let text = node f 1 in
      set_text_content text "ab\r\nc";
      Browser.Selection.collapse f.selection { node = text; offset = 4 };
      flush f ();
      doc f expected;
      check "CRLF native offset translated" (selection_head f = 3))

let line_after_block_widget () =
  let widgets, decorations = widgets ~block:true "div" [ 0 ] in
  with_fixture "\n\n" ~widgets ~decorations (fun f ->
      edit f
        (fun () ->
          let div = new_element f "div" in
          Dom.append_child div (new_element f "br");
          Dom.insert_before (root f) div ~before:(Some (line f 1)))
        "\n\n\n")

let line_attributes () =
  let decorations =
    [
      Decoration.set
        [ Decoration.range (Decoration.line ~class_name:"x" ()) ~from:0 ~to_:0 ];
    ]
  in
  with_fixture "ab\ncd" ~decorations (fun f ->
      Dom.remove_attribute (element (line f 0)) "class";
      Dom.set_attribute (element (line f 1)) "foo" "foo";
      flush f ();
      check "line class restored"
        (get_attribute (element (line f 0)) "class" = Some "cm-line x");
      check "alien attribute removed"
        (get_attribute (element (line f 1)) "foo" = None))

let mark_attributes () =
  let decorations =
    [
      Decoration.set
        [ Decoration.range (Decoration.mark ~class_name:"x" ()) ~from:1 ~to_:3 ];
    ]
  in
  with_fixture "abcd" ~decorations (fun f ->
      let mark = element (child (line f 0) 1) in
      Dom.set_attribute mark "class" "huh";
      flush f ();
      check "mark class restored" (get_attribute mark "class" = Some "x"))

let retained_window_contract () =
  let wrapper = View.Tile.Block_wrapper.create ~tag_name:"section" () in
  let wrappers =
    View.Tile.Block_wrapper.set
      [ View.Tile.Block_wrapper.range wrapper ~from:5 ~to_:8 () ]
  in
  with_fixture "skip\nabc\nrest"
    ~ranges:[ (5, 9) ]
    ~block_wrappers:[ wrappers ]
    (fun f ->
      let text = node f 6 in
      let value =
        get "native UTF-16"
          (Result.to_option
             (Browser.Utf16.of_code_units [| 0x61; 0xd83d; 0xde00; 0x63 |]))
      in
      Dom.set_text (get "focused text" (Dom.as_text text)) value;
      check "peek leaves pending mutations" (Reader.has_pending f.observer);
      Reader.ignore f.observer (fun () ->
          Dom.set_attribute f.root "title" "owned");
      check "write exclusion preserved earlier native mutation"
        (Reader.has_pending f.observer);
      Browser.Selection.set f.selection ~direction:Browser.Selection.Backward
        ~anchor:{ node = text; offset = 3 }
        ~focus:{ node = text; offset = 1 };
      (match read f with
      | Reader.Changed window ->
          check "window starts after the leading virtual gap" (window.from = 5);
          check "window excludes the trailing virtual gap" (window.to_ <= 9);
          check "backward UTF-16 selection"
            (window.selection = Some { anchor = 8; head = 6 });
          check "composition span uses post-edit coordinates"
            (window.composition_span_after = Some { from_ = 5; to_ = 9 })
      | _ -> failwith "virtual edge edit should be readable");
      check "records drained" (not (Reader.has_pending f.observer));
      Reader.ignore f.observer (fun () -> Render.restore_dom f.render);
      check "renderer repair does not create input"
        (not (Reader.has_pending f.observer));
      let gap = line f 0 in
      Dom.remove_child (root f) gap;
      check "removed virtual gap must redraw" (read f = Reader.Redraw);
      Reader.ignore f.observer (fun () -> Render.restore_dom f.render);
      check "redraw reattaches original gap" (Dom.same_node gap (line f 0)))

let nested_native_edit_stays_local () =
  with_fixture "0\n1\n2\n3\n4" (fun f ->
      let block = new_element f "div" in
      Dom.insert_before (root f) block ~before:(Some (line f 3));
      append_text f block "ne";
      let text = child block 0 in
      set_text_content text "new";
      Browser.Selection.collapse f.selection { node = text; offset = 3 };
      let observed = read f in
      (match observed with
      | Reader.Changed window ->
          check "window starts after the unaffected prefix" (window.from = 6);
          check "window ends before the unaffected suffix" (window.to_ = 8);
          check "focus span maps the newly inserted native text"
            (window.composition_span_after = Some { from_ = 6; to_ = 9 })
      | _ -> failwith "nested edit should be readable");
      commit f observed;
      doc f "0\n1\n2\nnew\n3\n4")

let run () =
  let cases =
    [
      ("notices text changes", notices_text_changes);
      ("handles browser enter behavior", browser_enter);
      ("supports deleting lines", deleting_lines);
      ("can deal with large insertions", large_insertions);
      ("properly handles selection for ambiguous backspace", ambiguous_backspace);
      ( "notices text changes at the end of a long document",
        end_of_long_document );
      ( "handles replacing a selection with a prefix of itself",
        fun () -> replace_selection 0 7 "f" );
      ( "handles replacing a selection with a suffix of itself",
        fun () -> replace_selection 0 7 "r" );
      ( "handles replacing a selection with a prefix of itself and something \
         else",
        fun () -> replace_selection 0 7 "fa" );
      ( "handles replacing a selection with a suffix of itself and something \
         else",
        fun () -> replace_selection 0 7 "br" );
      ( "handles replacing a selection with new content that shares a prefix \
         and a suffix",
        fun () -> replace_selection 1 6 "fo--ar" );
      ("handles appending", appending);
      ( "handles deleting the first line and the newline after it",
        fun () ->
          delete_with_html "bar<div><br></div><div>baz</div>" "bar\n\nbaz" );
      ( "handles deleting a line with an empty line after it",
        fun () ->
          delete_with_html "<div>foo</div><br><div>baz</div>" "foo\n\nbaz" );
      ("doesn't drop collapsed text", collapsed_text);
      ( "preserves text nodes when edited in the middle",
        fun () -> preserves_text_node "axxd" );
      ( "preserves text nodes when edited at the start",
        fun () -> preserves_text_node "xxcd" );
      ( "preserves text nodes when edited at the end",
        fun () -> preserves_text_node "abxx" );
      ("doesn't insert newlines for block widgets", block_widget);
      ("correctly handles changes ending on a widget", changes_ending_on_widget);
      ("calls input handlers", input_handler);
      ("ignores dom-changes in read-only mode", read_only);
      ("can handle crlf insertion", crlf "ab\nc");
      ( "works when line breaks are multiple characters",
        crlf
          ~extensions:
            (State.Facet.of_ State.Editor_state.line_separator (utf16 "\r\n"))
          "ab\r\nc" );
      ("doesn't insert a newline after a block widget", line_after_block_widget);
      ("can repair attributes on lines", line_attributes);
      ("can repair attributes on marks", mark_attributes);
      ("retained mutation window contract", retained_window_contract);
      ("nested native edit stays local", nested_native_edit_stays_local);
    ]
  in
  let failures =
    List.filter_map
      (fun (name, test) ->
        try
          test ();
          None
        with exn -> Some (name ^ ": " ^ Printexc.to_string exn))
      cases
  in
  if failures <> [] then failwith (String.concat "\n" failures)
