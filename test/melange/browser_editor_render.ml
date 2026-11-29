module Browser = Codemirror_ml_melange
module Render = Browser.Editor_render
module Dom = Codemirror_ml_melange.Dom
module Geometry = Codemirror_ml_melange.Geometry
module Utf16 = Codemirror_ml_melange.Utf16
module State = Codemirror_ml_state
module Decoration = Codemirror_ml_view.Decoration
module View = Codemirror_ml_view
module Block_wrapper = View.Tile.Block_wrapper

let check message result = if not result then failwith message
let get message = function Some value -> value | None -> failwith message

let with_root run =
  let document = get "document" (Dom.global_document ()) in
  let body = get "body" (Dom.body document) |> Dom.node_of_element in
  let root = Dom.create_element document "div" in
  let node = Dom.node_of_element root in
  Dom.set_attribute root "contenteditable" "true";
  Dom.set_attribute root "style" "font: 16px/24px monospace";
  Dom.append_child body node;
  match run document root node with
  | () -> Dom.remove_child body node
  | exception exn ->
      Dom.remove_child body node;
      raise exn

let text value = State.Text.of_string (State.Utf16.of_utf8 value)

let render t doc decorations =
  Render.update t ~doc ~ranges:[ (0, State.Text.length doc) ] ~decorations ()

let dom_at t pos side = get "missing point" (Render.dom_at_pos t ~pos ~side)
let child node index = get "missing child" (Dom.child_at node index)

let incremental_points () =
  with_root (fun document root root_node ->
      Dom.append_child root_node
        (Dom.node_of_element (Dom.create_element document "p"));
      let t = Render.create ~root () in
      let units = [| 0x61; 0xd83d; 0xdc4d; 0xd800; 0x62; 0x0a; 0x0a; 0x63 |] in
      let doc = State.Text.of_string (State.Utf16.of_code_units units) in
      check "initial render" (render t doc []);
      check "the root's previous contents were replaced"
        (Dom.child_count root_node = 3);
      for pos = 0 to State.Text.length doc do
        let point = dom_at t pos 1 in
        check "position round trip" (Render.pos_from_dom t point = Some pos)
      done;
      let first = (dom_at t 2 1).node in
      let first_text = get "first text node" (Dom.as_text first) in
      check "DOM text preserves both paired and lone surrogates"
        (Utf16.to_code_units (Dom.text first_text) = Array.sub units 0 5);
      let second = (dom_at t 7 1).node in
      let change =
        State.Change_set.of_spec ~length:8
          (Edit
             {
               from = 4;
               to_ = Some 5;
               insert = Some (String (State.Utf16.of_utf8 "q"));
             })
      in
      let doc = State.Change_set.apply change doc in
      check "edit reconciled"
        (Render.update t
           ~changes:(State.Change_set.desc change)
           ~doc
           ~ranges:[ (0, 8) ]
           ~decorations:[] ());
      check
        "an edited text node remains suitable for the live browser selection"
        (Dom.same_node first (dom_at t 2 1).node
        && Utf16.get (Dom.text first_text) 4 = Char.code 'q');
      check "a text node outside the edit keeps its identity"
        (Dom.same_node second (dom_at t 7 1).node);
      check "an unchanged update skips reconciliation" (not (render t doc []));
      let caret =
        get "text caret" (Render.coords_at_pos t ~rtl:false ~pos:2 ~side:1 ())
      in
      check "flattened caret has height and zero width"
        (Geometry.top caret < Geometry.bottom caret
        && Geometry.left caret = Geometry.right caret);
      let glyph = get "grapheme rectangle" (Render.coords_for_char t ~pos:1) in
      check "a rendered character has geometry"
        (Geometry.left glyph < Geometry.right glyph);
      check "line breaks have no character box"
        (Render.coords_for_char t ~pos:5 = None);
      Render.destroy t;
      check "after destroy, former points are stale"
        (Render.pos_from_dom t { node = first; offset = 2 } = None))

let virtual_gap_measurement () =
  with_root (fun _ root root_node ->
      let t = Render.create ~root () in
      let doc = text "skip\nx" in
      let wrapper =
        Block_wrapper.create ~tag_name:"section"
          ~attributes:[ ("style", "padding-top: 8px") ]
          ()
      in
      let wrappers =
        Block_wrapper.set [ Block_wrapper.range wrapper ~from:5 ~to_:6 () ]
      in
      check "render window"
        (Render.update t ~doc
           ~ranges:[ (5, 6) ]
           ~decorations:[] ~block_wrappers:[ wrappers ] ());
      Render.set_gap_heights t ~height:(fun ~from ~to_ ->
          check "gap maps to the skipped UTF-16 interval" (from = 0 && to_ = 5);
          36.);
      let gap = get "gap element" (Dom.as_element (child root_node 0)) in
      let box = Geometry.element_box gap in
      check "the native box uses the supplied gap height"
        (Geometry.bottom box -. Geometry.top box = 36.);
      check "hidden text has neither DOM points nor coordinates"
        (Render.dom_at_pos t ~pos:3 ~side:1 = None
        && Render.coords_at_pos t ~pos:3 ~side:1 () = None);
      check "a DOM child boundary maps across the virtual gap"
        (Render.pos_from_dom t { node = root_node; offset = 1 } = Some 5);
      match Render.measure_visible_line_heights t ~from:0 ~to_:6 with
      | [ { height; space_before } ] ->
          check "the measured height omits the gap and counts wrapper padding"
            (height = 32. && space_before = 8.);
          Render.destroy t
      | _ -> failwith "expected one visible block")

(* CodeMirror view test/webtest-coords.ts: returns null for non-rendered
   characters. Copyright (C) Marijn Haverbeke and others. MIT license. *)
let non_rendered_character_coords =
  ( "coordsForChar returns null for non-rendered characters",
    fun () ->
      with_root (fun document editor editor_node ->
          let scroller = Dom.create_element document "div" in
          let content = Dom.create_element document "div" in
          Dom.append_child editor_node (Dom.node_of_element scroller);
          Dom.append_child
            (Dom.node_of_element scroller)
            (Dom.node_of_element content);
          Dom.remove_attribute editor "contenteditable";
          let binding =
            Browser.Editor_host.bind_retained ~root:(Document document) ~editor
              ~scroller ~content ()
          in
          let replacement =
            Decoration.range (Decoration.replace ()) ~from:1 ~to_:2
          in
          let extensions =
            State.Facet.of_ View.Editor_view.decorations
              (Static (Decoration.set [ replacement ]))
          in
          let doc =
            State.Change_set.String (State.Utf16.of_utf8 "abc\ndef\n")
          in
          let view =
            View.Editor_view.create ~host:binding.host ~doc ~extensions ()
          in
          binding.attach view;
          Fun.protect
            ~finally:(fun () -> Result.get_ok (View.Editor_view.destroy view))
            (fun () ->
              check "rendered neighbor has a box"
                (Option.is_some (View.Editor_view.coords_for_char view 0));
              List.iter
                (fun pos ->
                  check "non-rendered character has no box"
                    (View.Editor_view.coords_for_char view pos = None))
                [ 1; 3; 8 ])) )

module Widget = Decoration.Widget.Make (String) ()

exception Cleanup_failure

let widget_lifecycle () =
  with_root (fun document root root_node ->
      let mounted = ref None and destroyed = ref None in
      let payload value = get "widget payload" (Widget.content value) in
      let host : Render.widget_host =
        {
          mount =
            (fun _ ->
              let element = Dom.create_element document "strong" in
              let nested =
                Dom.create_text document (Utf16.of_js_string "widget")
              in
              Dom.append_child
                (Dom.node_of_element element)
                (Dom.node_of_text nested);
              mounted := Some element;
              Some element);
          update =
            (fun _ ~previous current ->
              payload previous = "a" && payload current = "b");
          destroy =
            (fun _ widget ->
              destroyed := Some (payload widget);
              raise Cleanup_failure);
          editable = (fun _ -> false);
          coords = (fun _ _ ~offset:_ ~side:_ -> None);
        }
      in
      let t = Render.create ~widgets:host ~root () in
      let doc = text "abc" in
      let decorations name =
        let widget = Decoration.replace ~widget:(Widget.create name) () in
        [ Decoration.set [ Decoration.range widget ~from:1 ~to_:2 ] ]
      in
      check "mount replacement" (render t doc (decorations "a"));
      let widget = get "mounted replacement" !mounted |> Dom.node_of_element in
      let nested = child widget 0 in
      check "points inside a replacement report its start"
        (Render.pos_from_dom t { node = nested; offset = 3 } = Some 1);
      check "update replacement" (render t doc (decorations "b"));
      check "an accepted widget update retains its DOM"
        (Dom.same_node widget
           (get "retained replacement" !mounted |> Dom.node_of_element)
        && Dom.contains root_node widget);
      (match Render.destroy t with
      | () -> failwith "expected the widget cleanup failure"
      | exception Cleanup_failure -> ());
      check "destroy uses the latest widget description" (!destroyed = Some "b");
      check "teardown still clears the renderer when widget cleanup fails"
        (Dom.child_count root_node = 0
        && Render.pos_from_dom t { node = root_node; offset = 0 } = None);
      Render.destroy t)

external click : Dom.element -> unit = "click" [@@mel.send]

let fold_placeholder () =
  with_root (fun document editor root ->
      let module Editor = View.Editor_view in
      let module Language = Codemirror_ml_language in
      let scroller = Dom.create_element document "div" in
      let content = Dom.create_element document "div" in
      let dom_root = Dom.Document document in
      Dom.set_attribute editor "id" "fold-render-contract";
      Dom.append_child root (Dom.node_of_element scroller);
      Dom.append_child
        (Dom.node_of_element scroller)
        (Dom.node_of_element content);
      let host =
        Browser.Editor_host.bind_retained ~root:dom_root ~editor ~scroller
          ~content ()
      in
      let view =
        Editor.create ~host:host.host
          ~doc:(String (State.Utf16.of_utf8 "{\nx\n}"))
          ~extensions:
            (State.Extension.group
               [
                 State.Facet.of_ Language.Fold.fold_service (fun _ from _ ->
                     if from = 0 then Some { Language.Fold.from = 1; to_ = 4 }
                     else None);
                 State.Facet.of_ Editor.keymap Language.Editor_fold.fold_keymap;
                 Language.Editor_fold.fold_gutter ();
               ])
          ()
      in
      host.attach view;
      Fun.protect
        ~finally:(fun () -> ignore (Editor.destroy view))
        (fun () ->
          let result =
            Editor.handle_keydown view
              {
                View.Keymap.key = View.Keymap.key_of_name "[";
                base_key = None;
                shifted_key = None;
                is_modifier = false;
                modifiers =
                  { View.Keymap.no_modifiers with ctrl = true; alt = true };
              }
          in
          check "fold all keyboard shortcut" result.handled;
          let placeholder =
            get "rendered fold replacement"
              (Dom.query_selector dom_root
                 "#fold-render-contract .cm-foldPlaceholder")
          in
          let label =
            get "placeholder text"
              (Dom.as_text (child (Dom.node_of_element placeholder) 0))
          in
          check "the browser drew the fold glyph"
            (Utf16.to_code_units (Dom.text label) = [| 0x2026 |]);
          click placeholder;
          let unfolded () =
            State.Range_set.is_empty
              (Language.Fold.folded_ranges (Editor.state view))
          in
          check "a browser click unfolds the replacement" (unfolded ());
          Editor.measure view;
          let find_marker title =
            let selector =
              Printf.sprintf
                "#fold-render-contract .cm-foldGutter span[title='%s']" title
            in
            get selector (Dom.query_selector dom_root selector)
          in
          click (find_marker "Fold line");
          check "clicking the open fold marker collapses the line"
            (not (unfolded ()));
          Editor.measure view;
          let column =
            get "fold gutter column"
              (Dom.query_selector dom_root
                 "#fold-render-contract .cm-foldGutter")
          in
          let row_count = Dom.child_count (Dom.node_of_element column) in
          let collapsed_row =
            child (Dom.node_of_element column) (row_count - 1)
          in
          let collapsed_marker =
            get "closed fold marker" (Dom.as_element (child collapsed_row 0))
          in
          click collapsed_marker;
          check "clicking the closed fold marker unfolds the line" (unfolded ())))

let run () =
  incremental_points ();
  virtual_gap_measurement ();
  (snd non_rendered_character_coords) ();
  widget_lifecycle ();
  fold_placeholder ()
