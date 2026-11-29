(* CodeMirror View 6.44.2 test/webtest-coords.ts and test/webtest-direction.ts
   (139478818ccfd18b2625d3b6a7e5449087065225). Copyright (C) Marijn Haverbeke
   and contributors. MIT license. *)

module Browser = Codemirror_ml_melange
module Dom = Browser.Dom
module Geometry = Browser.Geometry
module View = Codemirror_ml_view
module E = View.Editor_view
module Decoration = View.Decoration
module State = Codemirror_ml_state
module Widget = Decoration.Widget.Make (String) ()

type fixture = {
  view : E.t;
  editor : Dom.element;
  scroller : Dom.element;
  content : Dom.element;
  root : Dom.root;
  widgets : Dom.element list ref;
}

let check label ok = if not ok then failwith label
let get label = function Some value -> value | None -> failwith label
let near expected actual = abs_float (expected -. actual) < 0.01
let near_widget expected actual = abs_float (expected -. actual) < 5.

let protect ~finally run =
  match run () with
  | value ->
      finally ();
      value
  | exception exn ->
      finally ();
      raise exn

let with_view ?(extensions = []) ?css doc test =
  let document = get "Document" (Dom.global_document ()) in
  let root = Dom.Document document in
  let body = get "Body" (Dom.body document) |> Dom.node_of_element in
  let editor = Dom.create_element document "div"
  and scroller = Dom.create_element document "div"
  and content = Dom.create_element document "div" in
  let append parent child =
    Dom.append_child (Dom.node_of_element parent) (Dom.node_of_element child)
  in
  let editor_node = Dom.node_of_element editor in
  append scroller content;
  append editor scroller;
  Dom.append_child body editor_node;
  protect
    ~finally:(fun () -> Dom.remove_child body editor_node)
    (fun () ->
      let sheet =
        Option.map
          (fun css ->
            let sheet = Dom.create_element document "style" in
            Dom.append_child
              (Dom.node_of_element sheet)
              (Dom.node_of_text
                 (Dom.create_text document (Browser.Utf16.of_js_string css)));
            Dom.append_child body (Dom.node_of_element sheet);
            sheet)
          css
      in
      let widgets = ref [] in
      let widget_host : Browser.Editor_render.widget_host =
        {
          mount =
            (fun widget ->
              let tag = get "Widget tag" (Widget.content widget) in
              let node = Dom.create_element document tag in
              Dom.set_attribute node "class" "widget";
              Dom.append_child (Dom.node_of_element node)
                (Dom.node_of_text
                   (Dom.create_text document (Browser.Utf16.of_js_string "X")));
              widgets := node :: !widgets;
              Some node);
          update = (fun _ ~previous:_ _ -> false);
          destroy = (fun _ _ -> ());
          editable = (fun _ -> false);
          coords = (fun _ _ ~offset:_ ~side:_ -> None);
        }
      in
      protect
        ~finally:(fun () ->
          Option.iter
            (fun sheet -> Dom.remove_child body (Dom.node_of_element sheet))
            sheet)
        (fun () ->
          let binding =
            Browser.Editor_host.bind_retained ~root ~editor ~scroller ~content
              ~widgets:widget_host ()
          in
          let view =
            E.create ~host:binding.host
              ~doc:(State.Change_set.String (State.Utf16.of_utf8 doc))
              ~extensions:(State.Extension.group extensions)
              ()
          in
          binding.attach view;
          protect
            ~finally:(fun () -> Result.get_ok (E.destroy view))
            (fun () ->
              E.measure view;
              test { view; editor; scroller; content; root; widgets })))

let styles facet style =
  State.Facet.of_ facet (E.Static_attributes [ ("style", style) ])

let narrow = styles E.editor_attributes "width: 10em"
let rtl = styles E.content_attributes "direction: rtl"
let wrap = [ E.line_wrapping; narrow ]
let mark = Decoration.mark ~class_name:"c" ()
let range value (from, to_) = Decoration.range value ~from ~to_
let at value pos = range value (pos, pos)

let deco ranges =
  State.Facet.of_ E.decorations (E.Static (Decoration.set ranges))

let styled_mark style = Decoration.mark ~attributes:[ ("style", style) ] ()

let point_widget ?(block = false) side =
  Decoration.widget ~block ~side
    (Widget.create (if block then "div" else "span"))

let length view = State.Text.length (State.Editor_state.doc (E.state view))

let caret view ?assoc pos =
  get
    (Printf.sprintf "No caret rectangle at %d" pos)
    (E.coords_at_pos ?assoc view pos)

let glyph view pos =
  get
    (Printf.sprintf "No glyph rectangle at %d" pos)
    (E.coords_for_char view pos)

let hit view x y = E.pos_at_coords view { x; y }

let expected_hit view expected x y =
  let actual = hit view x y in
  check
    (Printf.sprintf "Expected position %d at (%g,%g), got %s" expected x y
       (Option.fold ~none:"none" ~some:string_of_int actual))
    (actual = Some expected)

let expected_side view expected x y =
  let actual =
    E.pos_and_side_at_coords view { x; y }
    |> Option.fold ~none:"x" ~some:(fun ({ pos; assoc } : View.View_host.hit) ->
        string_of_int pos ^ if assoc < 0 then "<" else ">")
  in
  check
    (Printf.sprintf "Expected affinity %s, got %s" expected actual)
    (actual = expected)

let round_trips view =
  for pos = 0 to length view - 1 do
    let rect = caret view pos in
    expected_hit view pos rect.left (rect.top +. 1.)
  done

let repeat n value = String.concat "" (List.init n (fun _ -> value))

let bidi_hits view ~ltr =
  let doc = State.Editor_state.doc (E.state view) in
  for pos = 0 to State.Text.length doc - 1 do
    match E.coords_for_char view pos with
    | None -> ()
    | Some rect ->
        let left = rect.left +. 1. and right = rect.right -. 1. in
        let char =
          State.Utf16.get
            (State.Text.slice_string doc ~from:pos ~to_:(pos + 1) ())
            0
        in
        let before, after = if ltr char then (left, right) else (right, left) in
        expected_hit view pos before (rect.top +. 1.);
        expected_hit view (pos + 1) after (rect.top +. 1.)
  done

let ltr char =
  char = 32 || (48 <= char && char <= 57) || (97 <= char && char <= 122)

let widget_boxes fixture =
  List.rev_map Geometry.element_box !(fixture.widgets) |> Array.of_list

let check_widget_side ~side edge fixture =
  let boxes = widget_boxes fixture in
  List.iteri
    (fun index pos ->
      List.iter
        (fun assoc ->
          check "Caret edge does not coincide with the widget edge"
            (near_widget
               (edge boxes.(index))
               (caret fixture.view ~assoc pos).left))
        [ -1; 1 ])
    side

let check_block_edges fixture ~widget_edge ~caret_edge positions =
  let boxes = widget_boxes fixture in
  List.iter
    (fun (pos, assoc, index) ->
      let expected = widget_edge boxes.(index) in
      let actual = caret_edge (caret fixture.view ~assoc pos) in
      check
        (Printf.sprintf "Block edge at %d (%d): expected %g, got %g" pos assoc
           expected actual)
        (near_widget expected actual))
    positions

let coordinates =
  [
    ( "EditorView coords can find coordinates for simple text",
      fun () ->
        with_view "one two\n\nthree" (fun { view; _ } ->
            let prev = ref None in
            for pos = 0 to length view - 1 do
              let rect = caret view pos in
              Option.iter
                (fun (prev : View.View_host.rect) ->
                  check "Caret boxes progress through the document"
                    (prev.top < rect.top -. 5. || prev.left < rect.left))
                !prev;
              prev := Some rect;
              expected_hit view pos rect.left (rect.top +. 1.)
            done) );
    ( "EditorView coords can find coordinates in text scrolled into view \
       horizontally",
      fun () ->
        with_view
          ("l1\n" ^ repeat 400 "l2 ")
          (fun { view; editor; scroller; _ } ->
            let rect = Geometry.element_box editor in
            let right = Geometry.right rect in
            let y = (caret view 3).top +. 2. in
            Dom.set_scroll_left scroller 0.;
            let before = get "Initial hit" (hit view (right -. 2.) y) in
            Dom.set_scroll_left scroller (right -. Geometry.left rect -. 10.);
            let after = get "Scrolled hit" (hit view (right -. 2.) y) in
            check "Horizontal scroll reveals later text" (after > before)) );
    ( "EditorView coords can find coordinates in decorated text",
      fun () ->
        with_view "ab cd efg\nkl nop"
          ~extensions:
            [
              deco
                (List.map (range mark)
                   [ (0, 2); (3, 5); (6, 9); (10, 12); (13, 16) ]);
            ]
          (fun { view; _ } -> round_trips view) );
    ( "EditorView coords can find coordinates in line-wrapped text",
      fun () ->
        with_view
          (repeat 30 "abcd " ^ "e")
          ~extensions:wrap
          (fun { view; _ } -> round_trips view) );
    ( "EditorView coords returns the proper position for coordinates past the \
       end of a wrapped line",
      fun () ->
        with_view "abcdef ghijklm nopqr" ~extensions:wrap (fun { view; _ } ->
            let p20 = caret view ~assoc:(-1) 20 in
            expected_hit view 20 (p20.left +. 30.) (p20.top +. 1.)) );
    ( "EditorView coords can find coordinates in decorated line-wrapped text",
      fun () ->
        let ranges = List.init 30 (fun i -> range mark (i * 5, (i * 5) + 4)) in
        with_view
          (repeat 30 "abcd " ^ "e")
          ~extensions:(deco ranges :: wrap)
          (fun { view; _ } -> round_trips view) );
    ( "EditorView coords can find coordinates in RTL text",
      fun () ->
        with_view
          (repeat 3 "واحد اثنان ثلاثة 444 خمسة\n")
          ~extensions:[ rtl; deco (List.map (range mark) [ (0, 4); (17, 20) ]) ]
          (fun { view; _ } -> bidi_hits view ~ltr:(( = ) 52)) );
    ( "EditorView coords can find coordinates in bidi text",
      fun () ->
        with_view (repeat 3 "one اثنان three 444 خمسة\n") (fun { view; _ } ->
            bidi_hits view ~ltr) );
    ( "EditorView coords can find coordinates in wrapped bidi text",
      fun () ->
        with_view
          (repeat 3 "one اثنان three 444 خمسة ")
          ~extensions:(deco (List.map (range mark) [ (0, 3); (20, 25) ]) :: wrap)
          (fun { view; _ } -> bidi_hits view ~ltr) );
    ( "EditorView coords takes coordinates before side=1 widgets",
      fun () ->
        let positions = [ 0; 3; 6 ] in
        with_view "abdefg"
          ~extensions:[ deco (List.map (at (point_widget 1)) positions) ]
          (check_widget_side ~side:positions Geometry.left) );
    ( "EditorView coords takes coordinates after side=-1 widgets",
      fun () ->
        let positions = [ 0; 3; 6 ] in
        with_view "abdefg"
          ~extensions:[ deco (List.map (at (point_widget (-1))) positions) ]
          (check_widget_side ~side:positions Geometry.right) );
    ( "EditorView coords respects sides for widgets wrapped in marks",
      fun () ->
        with_view "a\n\nb\n\nd"
          ~extensions:
            [
              deco [ at (point_widget 1) 2; at (point_widget (-1)) 5 ];
              deco [ range (Decoration.mark ~class_name:"test" ()) (0, 7) ];
            ]
          (fun fixture ->
            let boxes = widget_boxes fixture in
            List.iter
              (fun assoc ->
                check "Before widget inside mark"
                  (near_widget
                     (Geometry.left boxes.(0))
                     (caret fixture.view ~assoc 2).left);
                check "After widget inside mark"
                  (near_widget
                     (Geometry.right boxes.(1))
                     (caret fixture.view ~assoc 5).left))
              [ -1; 1 ]) );
    ( "EditorView coords takes coordinates between widgets",
      fun () ->
        let positions = [ 0; 3; 6 ] in
        let before = point_widget (-1) and after = point_widget 1 in
        with_view "abdefg"
          ~extensions:
            [
              deco
                (List.concat_map
                   (fun pos -> [ at before pos; at after pos ])
                   positions);
            ]
          (fun fixture ->
            let boxes = widget_boxes fixture in
            List.iteri
              (fun i pos ->
                List.iter
                  (fun assoc ->
                    check "Between point widgets"
                      (near_widget
                         (Geometry.right boxes.(i * 2))
                         (caret fixture.view ~assoc pos).left))
                  [ -1; 1 ])
              positions) );
    ( "EditorView coords takes coordinates before side=1 block widgets",
      fun () ->
        with_view "ab"
          ~extensions:
            [ deco (List.map (at (point_widget ~block:true 1)) [ 0; 1; 2 ]) ]
          (fun fixture ->
            check_block_edges fixture ~widget_edge:Geometry.top
              ~caret_edge:(fun rect -> rect.bottom)
              [
                (0, -1, 0);
                (0, 1, 0);
                (0, 2, 1);
                (1, -1, 1);
                (1, 1, 1);
                (1, 2, 2);
                (2, -1, 2);
                (2, 1, 2);
              ]) );
    ( "EditorView coords takes coordinates after side=-1 block widgets",
      fun () ->
        with_view "ab"
          ~extensions:
            [ deco (List.map (at (point_widget ~block:true (-1))) [ 0; 1; 2 ]) ]
          (fun fixture ->
            check_block_edges fixture ~widget_edge:Geometry.bottom
              ~caret_edge:(fun rect -> rect.top)
              [
                (0, -1, 0);
                (0, 1, 0);
                (1, -1, 1);
                (1, -2, 0);
                (1, 1, 1);
                (2, -1, 2);
                (2, -2, 1);
                (2, 1, 2);
              ]) );
    ( "EditorView coords takes coordinates around non-inclusive block widgets",
      fun () ->
        let widget =
          Decoration.replace ~widget:(Widget.create "div") ~inclusive:false
            ~block:true ()
        in
        with_view "ab"
          ~extensions:[ deco [ range widget (0, 2) ] ]
          (fun fixture ->
            check_block_edges fixture ~widget_edge:Geometry.top
              ~caret_edge:(fun rect -> rect.bottom)
              [ (0, 1, 0) ];
            check_block_edges fixture ~widget_edge:Geometry.bottom
              ~caret_edge:(fun rect -> rect.top)
              [ (2, -1, 0) ]) );
    ( "EditorView coords takes proper coordinates for elements on decoration \
       boundaries",
      fun () ->
        with_view "a b c"
          ~extensions:[ deco [ range (styled_mark "padding: 0 10px") (2, 3) ] ]
          (fun { view; _ } ->
            check "Left padding splits boundary affinity"
              (near_widget
                 ((caret view ~assoc:(-1) 2).left +. 10.)
                 (caret view 2).left);
            check "Right padding splits boundary affinity"
              (near_widget
                 ((caret view 3).left -. 10.)
                 (caret view ~assoc:(-1) 3).left)) );
    ( "EditorView coords can find coordinates around a side=1 block widget",
      fun () ->
        with_view "a\nb"
          ~extensions:[ deco [ at (point_widget ~block:true 1) 2 ] ]
          (fun { view; _ } ->
            let c2 = caret view 2 and c3 = caret view 3 in
            check "Caret before the block precedes the final caret"
              (c2.top < c3.top);
            expected_hit view 2 c2.left (c2.top +. 1.);
            expected_hit view 3 c3.left (c3.top +. 1.)) );
    ( "EditorView coords can find coordinates around a side=-1 block widget",
      fun () ->
        with_view "a\nb"
          ~extensions:[ deco [ at (point_widget ~block:true (-1)) 1 ] ]
          (fun { view; _ } ->
            let c0 = caret view 0 and c1 = caret view 1 in
            check "Caret after the block follows the initial caret"
              (c0.top < c1.top);
            expected_hit view 0 c0.left (c0.top +. 1.);
            expected_hit view 1 c1.left (c1.top +. 1.)) );
    ( "EditorView coords can handle positions between non-uniform lines",
      fun () ->
        with_view "abcd\nefgh"
          ~css:".cm-content .cm-line { padding: 4px !important; }"
          ~extensions:[ deco [ range (styled_mark "font-size: 150%") (6, 7) ] ]
          (fun { view; _ } ->
            let c4 = caret view 4 in
            expected_hit view 9 (c4.left +. 5.) (c4.bottom +. 7.)) );
    ( "EditorView coords can handle coordinates above small text in a \
       non-uniform line",
      fun () ->
        with_view "abcdefgh"
          ~extensions:[ deco [ range (styled_mark "font-size: 200%") (6, 7) ] ]
          (fun { view; _ } ->
            let c4 = caret view 4 in
            expected_hit view 4 c4.left (c4.top -. 4.)) );
    ( "coordsForChar returns reasonable coords",
      fun () ->
        with_view "abc\ndef" (fun { view; _ } ->
            let a = glyph view 0
            and c = glyph view 2
            and d = glyph view 4
            and f = glyph view 6 in
            check "Positive glyph dimensions"
              (a.right > a.left && a.bottom > a.top);
            check "First line shares glyph metrics"
              (near a.top c.top && near a.bottom c.bottom);
            check "c follows a horizontally" (c.left > a.right);
            check "d follows a vertically" (a.bottom < d.bottom);
            check "Second line shares glyph metrics" (near d.top f.top);
            check "c and f at the same column" (near f.left c.left)) );
    ( "coordsForChar returns proper rectangles in right-to-left text",
      fun () ->
        with_view "شاهد" (fun { view; _ } ->
            let first = glyph view 0 and last = glyph view (length view - 1) in
            check "RTL glyphs have positive width"
              (first.left < first.right && last.left < last.right);
            check "First RTL glyph is right of the last"
              (first.left > last.right)) );
    ( "coordsForChar doesn't include space taken up by widgets",
      fun () ->
        with_view "abc"
          ~extensions:
            [ deco [ at (point_widget 1) 1; at (point_widget (-1)) 2 ] ]
          (fun ({ view; _ } as fixture) ->
            let a = glyph view 0 and b = glyph view 1 and c = glyph view 2 in
            let widgets = widget_boxes fixture and epsilon = 0.01 in
            check "a ends before widget 1"
              (a.right -. epsilon <= Geometry.left widgets.(0));
            check "b starts after widget 1"
              (b.left +. epsilon >= Geometry.right widgets.(0));
            check "b ends before widget 2"
              (b.right -. epsilon <= Geometry.left widgets.(1));
            check "c starts after widget 2"
              (c.left +. epsilon >= Geometry.right widgets.(1))) );
    ( "coordsForChar returns positions for wrap points",
      fun () ->
        with_view "aaaaaaaaa bbbbbbbbbbbbb"
          ~extensions:
            [ styles E.editor_attributes "max-width: 7em"; E.line_wrapping ]
          (fun { view; _ } ->
            let a = glyph view 0
            and b = glyph view 10
            and wrap = glyph view 9 in
            check "Wrapping places a above b" (a.top < b.top);
            check "Wrapping space stays with a"
              (near wrap.top a.top && wrap.top < b.top);
            check "Space comes after a" (wrap.left > a.right)) );
    ( "coordsForChar works in right-to-left text",
      fun () ->
        with_view "فرخة" (fun { view; _ } ->
            let ch0 = glyph view 0 and ch3 = glyph view 3 in
            let y0 = ch0.top +. 2. and y3 = ch3.top +. 2. in
            expected_side view "0>" (ch0.right -. 1.) y0;
            expected_side view "0>" (ch0.right +. 1.) y0;
            expected_side view "1<" (ch0.left +. 1.5) y0;
            expected_side view "1>" (ch0.left -. 1.) y0;
            expected_side view "3<" (ch3.right +. 1.) y3;
            expected_side view "3>" (ch3.right -. 1.5) y3;
            expected_side view "4<" (ch3.left +. 1.) y3;
            expected_side view "4<" (ch3.left -. 1.) y3) );
    ( "coordsForChar returns the outside of the line points out of a \
       non-dominant span at line end/start (LTR)",
      fun () ->
        with_view "فرخة\nfooفرخة\nفرخةfoo" (fun { view; _ } ->
            let check_edge a side_a b side_b =
              check "LTR outer edge differs"
                (abs_float
                   ((caret view ~assoc:side_a a).left
                  -. (caret view ~assoc:side_b b).left)
                < 0.1)
            in
            check_edge 0 (-1) 4 (-1);
            check_edge 4 1 0 1;
            check_edge 12 1 8 1;
            check_edge 13 (-1) 17 (-1)) );
    ( "coordsForChar returns the outside of the line points out of a \
       non-dominant span at line end/start (RTL)",
      fun () ->
        with_view "abcd\nfooفرخة\nفرخةfoo" ~extensions:[ rtl ]
          (fun { view; _ } ->
            let check_edge a side_a b side_b =
              check "RTL outer edge differs"
                (abs_float
                   ((caret view ~assoc:side_a a).left
                  -. (caret view ~assoc:side_b b).left)
                < 0.1)
            in
            check_edge 0 (-1) 4 (-1);
            check_edge 4 1 0 1;
            check_edge 5 (-1) 8 (-1);
            check_edge 20 1 17 1) );
    ( "coordsForChar can handle nested elements with direction breaks",
      fun () ->
        with_view "one فرخة"
          ~extensions:
            [ deco [ range (Decoration.mark ~class_name:"foo" ()) (0, 8) ] ]
          (fun { view; _ } ->
            let ch4 = glyph view 4 in
            expected_side view "4>" (ch4.left +. 100.) (ch4.top +. 1.)) );
    ( "coordsForChar doesn't crash on non-rendered content",
      fun () ->
        with_view "abc" ~css:".cm-line { height: 30px; }"
          ~extensions:[ deco [ range (styled_mark "display: none") (0, 3) ] ]
          (fun { view; content; _ } ->
            let line =
              get "Line node" (Dom.first_child (Dom.node_of_element content))
              |> Dom.as_element |> get "Line element" |> Geometry.element_box
            in
            expected_hit view 0
              (Geometry.left line +. 1.)
              (Geometry.top line +. 5.)) );
  ]

let directions =
  [
    ( "EditorView text direction notices the text direction",
      fun () ->
        with_view "hi" ~extensions:[ rtl ] (fun { view; _ } ->
            check "The content resolves RTL"
              (E.text_direction view = View.Bidi.Rtl)) );
    ( "EditorView text direction can compute direction per-line",
      fun () ->
        let line =
          Decoration.line ~attributes:[ ("style", "direction: rtl") ] ()
        in
        with_view "one\ntwo"
          ~extensions:
            [
              deco [ at line 4 ]; State.Facet.of_ E.per_line_text_direction true;
            ]
          (fun { view; _ } ->
            check "First line inherits LTR"
              (E.text_direction_at view 1 = View.Bidi.Ltr);
            check "Second line resolves RTL"
              (E.text_direction_at view 5 = View.Bidi.Rtl);
            let append =
              State.State_effect.of_ State.State_effect.append_config rtl
            in
            Result.get_ok
              (E.dispatch_specs view
                 [ State.Transaction.spec ~effects:[ append ] () ]);
            E.measure view;
            check "First line inherits the reconfigured direction"
              (E.text_direction_at view 1 = View.Bidi.Rtl)) );
  ]

let run () =
  let cases = coordinates @ directions in
  let failures =
    List.filter_map
      (fun (title, test) ->
        match test () with
        | () -> None
        | exception exn -> Some (title ^ ": " ^ Printexc.to_string exn))
      cases
  in
  match failures with
  | [] ->
      Printf.sprintf "%d Chromium coordinate and direction cases passed"
        (List.length cases)
  | _ -> failwith (String.concat "\n" failures)
