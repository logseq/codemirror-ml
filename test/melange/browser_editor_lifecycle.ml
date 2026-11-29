(* Adapted from CodeMirror view 6.44.2 test/webtest-draw.ts,
   test/webtest-draw-decoration.ts, and test/webtest-motion.ts.
   Copyright (C) Marijn Haverbeke and others. MIT. *)

module Browser = Codemirror_ml_melange
module Dom = Browser.Dom
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module E = View.Editor_view
module Decoration = View.Decoration

let get = function Some value -> value | None -> failwith "missing DOM value"
let check message passed = if not passed then failwith message
let element node = get (Dom.as_element node)
let child node index = get (Dom.child_at node index)
let point node offset : Dom.point = { node; offset }

external attach_shadow :
  Dom.element -> (_[@mel.as {json|{"mode": "open"}|json}]) -> Dom.shadow_root
  = "attachShadow"
[@@mel.send]

external set_timeout : (unit -> unit) -> int -> int = "setTimeout"

external finally : 'a Js.Promise.t -> (unit -> unit) -> 'a Js.Promise.t
  = "finally"
[@@mel.send]

let delay ms =
  Js.Promise.make (fun ~resolve ~reject:_ ->
      let done_ = Some () in
      ignore (set_timeout (fun () -> (resolve done_ [@u])) ms))

let rec eventually ?(attempts = 30) label f =
  if f () then Js.Promise.resolve ()
  else if attempts = 0 then Js.Promise.reject (Failure label)
  else
    delay 20
    |> Js.Promise.then_ (fun _ -> eventually ~attempts:(attempts - 1) label f)

let with_editor ?(attached = true) ?outer_style ?shadow ?widgets ?extensions
    ~doc fn =
  let document = get (Dom.global_document ()) in
  let body = Dom.node_of_element (get (Dom.body document)) in
  let outer = Dom.create_element document "div" in
  Option.iter (Dom.set_attribute outer "style") outer_style;
  let outer_node = Dom.node_of_element outer in
  Dom.append_child body outer_node;
  let root, parent =
    match shadow with
    | None -> (Dom.Document document, outer_node)
    | Some () ->
        let shadow = attach_shadow outer in
        (Dom.Shadow_root shadow, Dom.node_of_shadow_root shadow)
  in
  let editor = Dom.create_element document "div" in
  let scroller = Dom.create_element document "div" in
  let content = Dom.create_element document "div" in
  let editor_node = Dom.node_of_element editor in
  let content_node = Dom.node_of_element content in
  Dom.set_attribute content "style" "font: 16px/24px monospace";
  Dom.append_child (Dom.node_of_element scroller) content_node;
  Dom.append_child editor_node (Dom.node_of_element scroller);
  if attached then Dom.append_child parent editor_node;
  let binding =
    Browser.Editor_host.bind_retained ~root ~editor ~scroller ~content ?widgets
      ()
  in
  let view =
    E.create ~host:binding.host
      ~doc:(State.Change_set.String (State.Utf16.of_utf8 doc))
      ?extensions ()
  in
  binding.attach view;
  let cleanup () =
    ignore (E.destroy view);
    Dom.remove_child body outer_node
  in
  let work =
    try fn ~document ~root ~editor ~content:content_node ~parent ~view ~binding
    with exn -> Js.Promise.reject exn
  in
  finally work cleanup

let detached =
  ( "EditorView drawing notices it is added to the DOM even if initially \
     detached",
    fun () ->
      with_editor ~attached:false ~doc:"a\nb\nc\nd"
        (fun ~document:_ ~root:_ ~editor ~content:_ ~parent ~view ~binding:_ ->
          let original = E.content_height view in
          delay 50
          |> Js.Promise.then_ (fun _ ->
              Dom.append_child parent (Dom.node_of_element editor);
              eventually "mounting the editor should trigger a layout read"
                (fun () -> E.in_view view && E.content_height view <> original)))
  )

type style

external computed_style : Dom.window -> Dom.element -> style
  = "getComputedStyle"
[@@mel.send]

external display : style -> string = "display" [@@mel.get]

let shadow_root =
  ( "EditorView drawing properly attaches styles in shadow roots",
    fun () ->
      with_editor ~shadow:() ~doc:""
        (fun ~document ~root:_ ~editor ~content:_ ~parent:_ ~view ~binding:_ ->
          E.measure view;
          check "base style reaches the editor inside a shadow root"
            (display (computed_style (get (Dom.window document)) editor)
            = "flex");
          Js.Promise.resolve ()) )

module Widget = Decoration.Widget.Make (Unit) ()

let resized_widget =
  ( "EditorView drawing updates height info when a widget changes size",
    fun () ->
      let widgets : Browser.Editor_render.widget_host =
        {
          mount =
            (fun _ ->
              let widget =
                Dom.create_element (get (Dom.global_document ())) "div"
              in
              Dom.set_attribute widget "style" "height: 10px";
              ignore
                (set_timeout
                   (fun () -> Dom.set_attribute widget "style" "height: 30px")
                   5);
              Some widget);
          update = (fun _ ~previous:_ _ -> false);
          destroy = (fun _ _ -> ());
          editable = (fun _ -> false);
          coords = (fun _ _ ~offset:_ ~side:_ -> None);
        }
      in
      let widget = Decoration.widget ~block:true ~side:1 (Widget.create ()) in
      let extensions =
        State.Facet.of_ E.decorations
          (Static (Decoration.set [ Decoration.range widget ~from:1 ~to_:1 ]))
      in
      with_editor ~widgets ~extensions ~doc:"a\nb\nc\nd"
        (fun
          ~document:_ ~root:_ ~editor:_ ~content ~parent:_ ~view ~binding:_ ->
          E.measure view;
          delay 30
          |> Js.Promise.then_ (fun _ ->
              eventually "line-height index follows a resized widget" (fun () ->
                  let boxes = Browser.Geometry.element_box in
                  let line1 = boxes (element (child content 0)) in
                  let line2 = boxes (element (child content 2)) in
                  let block = List.nth (E.viewport_line_blocks view) 1 in
                  let actual =
                    Browser.Geometry.top line2 -. Browser.Geometry.top line1
                  in
                  Float.abs (block.top -. actual) < 1.))) )

let selection_head view =
  State.Editor_selection.main (State.Editor_state.selection (E.state view))
  |> State.Selection_range.head

let read_dom_selection =
  ( "EditorView selection can read the DOM selection",
    fun () ->
      with_editor ~doc:"one\n\nthree"
        (fun ~document:_ ~root ~editor:_ ~content ~parent:_ ~view ~binding:_ ->
          E.focus view;
          check "DOM selection fixture owns focus" (E.has_focus view);
          let one_line = child content 0 in
          let empty_line = child content 1 in
          let three_line = child content 2 in
          let one = child one_line 0 and three = child three_line 0 in
          let selection = get (Browser.Selection.get root) in
          let run previous (node, offset, pos) =
            previous
            |> Js.Promise.then_ (fun () ->
                Browser.Selection.collapse selection (point node offset);
                eventually
                  ("DOM selection position " ^ string_of_int pos)
                  (fun () -> selection_head view = pos))
          in
          List.fold_left run (Js.Promise.resolve ())
            [
              (one, 0, 0);
              (one, 1, 1);
              (one, 3, 3);
              (one_line, 0, 0);
              (one_line, 1, 3);
              (empty_line, 0, 4);
              (three, 0, 5);
              (three, 2, 7);
              (three_line, 0, 5);
              (three_line, 1, 10);
            ]) )

let rec equivalent_point (a : Dom.point) (b : Dom.point) =
  (Dom.same_node a.node b.node && a.offset = b.offset)
  || Dom.node_name a.node <> "DIV"
     && Option.fold ~none:false
          ~some:(fun line ->
            let rec find i =
              match Dom.child_at line i with
              | Some node when Dom.same_node node a.node ->
                  (a.offset = 0 && equivalent_point (point line i) b)
                  || a.offset = Dom.max_offset a.node
                     && equivalent_point (point line (i + 1)) b
              | Some _ -> find (i + 1)
              | None -> false
            in
            find 0)
          (Dom.parent a.node)

let write_dom_selection =
  ( "EditorView selection syncs the DOM selection with the editor selection",
    fun () ->
      with_editor ~doc:"abc\n\ndef"
        (fun ~document:_ ~root ~editor:_ ~content ~parent:_ ~view ~binding:_ ->
          E.focus view;
          let selection = get (Browser.Selection.get root) in
          let line1 = child content 0 and line3 = child content 2 in
          let abc = child line1 0 and def = child line3 0 in
          List.iter
            (fun (pos, node, offset) ->
              Result.get_ok
                (E.dispatch_specs view
                   [
                     State.Transaction.spec
                       ~selection:(State.Editor_selection.single pos)
                       ();
                   ]);
              let focus = (get (Browser.Selection.read selection)).focus in
              let expected = point node offset in
              check
                ("written DOM selection position " ^ string_of_int pos)
                (equivalent_point focus expected
                || equivalent_point expected focus))
            [
              (0, line1, 0);
              (1, abc, 1);
              (2, abc, 2);
              (3, line1, 1);
              (4, child content 1, 0);
              (5, line3, 0);
              (6, def, 1);
              (8, line3, 1);
            ];
          Js.Promise.resolve ()) )

type range
type selection

external get_selection : Dom.document -> selection = "getSelection" [@@mel.send]
external selection_range : selection -> int -> range = "getRangeAt" [@@mel.send]

external compare_point : range -> Dom.node -> int -> int = "comparePoint"
[@@mel.send]

module Word = Decoration.Widget.Make (String) ()

let widget_side =
  ( "EditorView decoration widget places the cursor based on side",
    fun () ->
      let decorations =
        List.map
          (fun (side, word) ->
            let widget = Decoration.widget ~side (Word.create word) in
            Decoration.range widget ~from:2 ~to_:2)
          [ (-1, "A"); (1, "B") ]
      in
      let extensions =
        State.Facet.of_ E.decorations (Static (Decoration.set decorations))
      in
      let mounted = ref [] in
      let widgets : Browser.Editor_render.widget_host =
        {
          mount =
            (fun widget ->
              let word = get (Word.content widget) in
              let document = get (Dom.global_document ()) in
              let strong = Dom.create_element document "strong" in
              let node = Dom.node_of_element strong in
              Dom.append_child node
                (Dom.node_of_text
                   (Dom.create_text document (Browser.Utf16.of_js_string word)));
              mounted := (word, node) :: !mounted;
              Some strong);
          update = (fun _ ~previous:_ _ -> false);
          destroy = (fun _ _ -> ());
          editable = (fun _ -> false);
          coords = (fun _ _ ~offset:_ ~side:_ -> None);
        }
      in
      with_editor ~widgets ~extensions ~doc:"abc"
        (fun
          ~document ~root:_ ~editor:_ ~content:_ ~parent:_ ~view ~binding:_ ->
          E.focus view;
          Result.get_ok
            (E.dispatch_specs view
               [
                 State.Transaction.spec
                   ~selection:(State.Editor_selection.single 2)
                   ();
               ]);
          let range = selection_range (get_selection document) 0 in
          let a = List.assoc "A" !mounted and b = List.assoc "B" !mounted in
          check
            "caret is after the negative widget and before the positive widget"
            (compare_point range a 0 = -1 && compare_point range b 0 = 1);
          Js.Promise.resolve ()) )

let replaced_selection =
  ( "EditorView decoration replaced preserves selection endpoints inside \
     replaced ranges",
    fun () ->
      let extensions =
        State.Facet.of_ E.decorations
          (Static
             (Decoration.set
                [ Decoration.range (Decoration.replace ()) ~from:0 ~to_:4 ]))
      in
      with_editor ~extensions ~doc:"abcdefgh"
        (fun
          ~document:_ ~root ~editor:_ ~content:_ ~parent:_ ~view ~binding:_ ->
          E.focus view;
          Result.get_ok
            (E.dispatch_specs view
               [
                 State.Transaction.spec
                   ~selection:(State.Editor_selection.single ~head:6 2)
                   ();
               ]);
          let selection = get (Browser.Selection.get root) in
          let points = get (Browser.Selection.read selection) in
          Browser.Selection.set selection ~direction:Forward
            ~anchor:points.anchor
            ~focus:{ points.focus with offset = points.focus.offset + 1 };
          eventually
            "selection keeps the unchanged anchor inside the replacement"
            (fun () ->
              let selected =
                State.Editor_selection.main
                  (State.Editor_state.selection (E.state view))
              in
              State.Selection_range.anchor selected = 2
              && State.Selection_range.head selected = 7)) )

let wrapper ~padding ~from ~to_ =
  let open View.Tile.Block_wrapper in
  let wrapper =
    create ~tag_name:"div"
      ~attributes:[ ("style", "padding: " ^ string_of_int padding ^ "px") ]
      ()
  in
  range wrapper ~from ~to_ ()

let with_wrappers wrappers run =
  let extensions =
    State.Facet.of_ E.block_wrappers
      (Static_wrappers (View.Tile.Block_wrapper.set wrappers))
  in
  with_editor ~extensions ~doc:"a\nb\nc\nd"
    (fun ~document:_ ~root:_ ~editor:_ ~content ~parent:_ ~view ~binding:_ ->
      E.measure view;
      run view content;
      Js.Promise.resolve ())

let near a b = Float.abs (a -. b) < 1.

let composite (block : View.View_state.block_info) =
  match block.content with Composite _ -> true | _ -> false

let wrapper_padding =
  ( "EditorView decoration block wrappers represents wrapper padding and \
     borders as ghost widgets",
    fun () ->
      with_wrappers
        [ wrapper ~padding:3 ~from:2 ~to_:5 ]
        (fun view content ->
          let wrapper =
            Browser.Geometry.element_box (element (child content 1))
          in
          let document_top = E.document_top view in
          let at y = E.element_at_height view (y -. document_top) in
          let top = at (Browser.Geometry.top wrapper +. 1.) in
          let line = at ((get (E.coords_at_pos view 2)).top +. 1.) in
          let bottom = at (Browser.Geometry.bottom wrapper -. 1.) in
          check "wrapper top padding is a zero-length measured widget"
            (top.from = 2 && near top.height 3.
            && match top.content with Widget_range None -> true | _ -> false);
          check "text geometry starts immediately after the top padding"
            (line.from = 2
            && near line.top (top.top +. top.height)
            && match line.content with Text _ -> true | _ -> false);
          check "wrapper bottom padding is a zero-length widget"
            (match bottom.content with Widget_range None -> true | _ -> false);
          let blocks = E.viewport_line_blocks view in
          check "padding is included in the corresponding line blocks"
            (List.length blocks = 4
            && composite (List.nth blocks 1)
            && composite (List.nth blocks 3))) )

let nested_wrapper_padding =
  ( "EditorView decoration block wrappers properly measures nested wrapper \
     padding",
    fun () ->
      with_wrappers
        [
          wrapper ~padding:2 ~from:2 ~to_:5;
          wrapper ~padding:3 ~from:2 ~to_:2;
          wrapper ~padding:1 ~from:4 ~to_:4;
        ]
        (fun view _ ->
          let gap (block : View.View_state.block_info) =
            match block.content with
            | Composite (first :: _) -> first.height
            | _ -> 0.
          in
          let blocks = E.viewport_line_blocks view in
          check "first nested block adds both upper paddings"
            (near (gap (List.nth blocks 1)) 5.);
          check
            "second nested block adds previous lower and current upper padding"
            (near (gap (List.nth blocks 2)) 4.)) )

let ancestor_scroll () =
  with_editor
    ~outer_style:
      "position: absolute; top: 0; width: 500px; height: 45px; overflow: auto"
    ~doc:(String.concat "" (List.init 500 (fun _ -> "a\n")))
    (fun ~document:_ ~root:_ ~editor ~content:_ ~parent ~view ~binding ->
      Dom.set_attribute editor "style" "height: 350px";
      E.measure view;
      let layout = get (binding.Browser.Editor_host.host.read_layout ()) in
      let outer = element parent in
      let height = layout.viewport.bottom -. layout.viewport.top in
      check
        ("viewport is clipped by the outer scroller: " ^ string_of_float height)
        (height > 0. && height <= 45.);
      delay 50
      |> Js.Promise.then_ (fun _ ->
          let initial = E.document_top view in
          Dom.set_scroll_top outer 250.;
          eventually "outer scroller updates the retained viewport" (fun () ->
              let bounds = get (binding.host.read_layout ()) in
              bounds.document_origin.y < initial -. 200.
              && near (E.document_top view) bounds.document_origin.y)))

let with_scroller ?extensions ?widgets ~height ~doc fn =
  with_editor ?extensions ?widgets ~doc
    (fun ~document:_ ~root:_ ~editor ~content ~parent:_ ~view ~binding ->
      Dom.set_attribute editor "style" (Printf.sprintf "height: %dpx" height);
      Dom.set_attribute (element content) "style"
        "font: 16px/24px monospace; overflow: auto";
      let scroller = element (child (Dom.node_of_element editor) 0) in
      Dom.set_scroll_top scroller 0.;
      E.measure view;
      fn view scroller content binding;
      Js.Promise.resolve ())

let dispatch view spec = ignore (Result.get_ok (E.dispatch_specs view [ spec ]))

external color : style -> string = "color" [@@mel.get]

let scoped_theme =
  ( "editor theme cascade follows reconfiguration in a shadow root",
    fun () ->
      let rule selector rgb =
        (selector, Some [ ("color", Style_mod.Value ("rgb(" ^ rgb ^ ")")) ])
      in
      let base =
        Result.get_ok
          (E.base_theme
             [
               rule "&light .cm-content" "1, 2, 3";
               rule "&dark .cm-content" "4, 5, 6";
             ])
      and theme =
        Result.get_ok (E.theme ~dark:true [ rule ".cm-content" "7, 8, 9" ])
      in
      let compartment = State.Compartment.create () in
      let extensions =
        State.Extension.group
          [ base; State.Compartment.of_ compartment State.Extension.empty ]
      in
      with_editor ~shadow:() ~extensions ~doc:""
        (fun ~document ~root:_ ~editor:_ ~content ~parent:_ ~view ~binding:_ ->
          let read_color () =
            color (computed_style (get (Dom.window document)) (element content))
          in
          let set extension =
            dispatch view
              (State.Transaction.spec
                 ~effects:
                   [ State.Compartment.reconfigure compartment extension ]
                 ())
          in
          check "light base theme applies on mount"
            (read_color () = "rgb(1, 2, 3)");
          set theme;
          check "scoped editor theme takes precedence over a dark base theme"
            (read_color () = "rgb(7, 8, 9)");
          set (State.Facet.of_ E.dark_theme true);
          check "dark base theme applies after the scoped theme is removed"
            (read_color () = "rgb(4, 5, 6)");
          Js.Promise.resolve ()) )

let require_visible ?(top = true) ?(bottom = true) view scroller pos =
  let bounds = Browser.Geometry.element_box scroller in
  let rect = get (E.coords_at_pos view pos) in
  check
    (Printf.sprintf "scroll target %d above scroller" pos)
    ((not top) || Browser.Geometry.top bounds <= rect.top);
  check
    (Printf.sprintf "scroll target %d below scroller" pos)
    ((not bottom) || Browser.Geometry.bottom bounds >= rect.bottom)

let selection_scroll =
  ( "EditorView drawing scrolls the selection into view when asked",
    fun () ->
      with_scroller ~height:150 ~doc:(String.make 500 '\n')
        (fun view scroller _ _ ->
          dispatch view
            (State.Transaction.spec
               ~selection:(State.Editor_selection.single 250)
               ~scroll_into_view:true ());
          E.measure view;
          require_visible view scroller 250) )

let range_scroll =
  ( "EditorView drawing can scroll ranges into view",
    fun () ->
      with_scroller ~height:150 ~doc:(String.make 500 '\n')
        (fun view scroller _ _ ->
          let scroll range =
            dispatch view
              (State.Transaction.spec ~effects:[ E.scroll_into_view range ] ());
            E.measure view
          in
          scroll (State.Selection_range.cursor 250);
          require_visible view scroller 250;
          scroll (State.Selection_range.range ~anchor:403 400);
          require_visible ~bottom:false view scroller 400;
          require_visible ~top:false view scroller 403;
          scroll (State.Selection_range.range ~anchor:300 400);
          require_visible view scroller 400;
          scroll (State.Selection_range.range ~anchor:150 100);
          require_visible view scroller 100) )

external text_content : Dom.node -> string = "textContent" [@@mel.get]

let selection_windows =
  ( "EditorView drawing keeps a drawn area around selection ends",
    fun () ->
      let doc =
        "\nsecond\n"
        ^ String.concat "" (List.init 500 (fun _ -> "x\n"))
        ^ "last"
      in
      with_scroller ~height:300 ~doc (fun view _ content _ ->
          dispatch view
            (State.Transaction.spec
               ~selection:
                 (State.Editor_selection.single ~head:(String.length doc) 1)
               ());
          E.focus view;
          E.measure view;
          let text = text_content content in
          check "editor only draws visible content and the selection ends"
            (String.length text < 500);
          check "selection anchor stays drawn"
            (Js.String.includes ~search:"second" text);
          check "selection head stays drawn"
            (Js.String.includes ~search:"last" text)) )

let enlarged_lines =
  let large = Decoration.line ~attributes:[ ("style", "font-size: 300%") ] () in
  let decorations =
    Decoration.set
      (List.init 10 (fun i ->
           Decoration.range large ~from:(100 + i) ~to_:(100 + i)))
  in
  State.Facet.of_ E.decorations (Static decorations)

let anchor_middle =
  ( "EditorView drawing stabilizes the scroll position in the middle",
    fun () ->
      with_scroller ~extensions:enlarged_lines ~height:100
        ~doc:(String.make 400 '\n') (fun view scroller _ _ ->
          Dom.set_scroll_top scroller (E.line_block_at view 300).top;
          E.measure view;
          check "line 300 stays within two pixels of the scroller top"
            (abs_float
               ((E.line_block_at view 300).top -. Dom.scroll_top scroller)
            < 2.)) )

external scroll_height : Dom.element -> float = "scrollHeight" [@@mel.get]
external client_height : Dom.element -> float = "clientHeight" [@@mel.get]

let anchor_bottom =
  ( "EditorView drawing stabilizes the scroll position at the end",
    fun () ->
      with_scroller ~extensions:enlarged_lines ~height:100
        ~doc:(String.make 400 '\n') (fun view scroller _ _ ->
          Dom.set_scroll_top scroller 1e9;
          E.measure view;
          check "measurement keeps the scroller within two pixels of the bottom"
            (abs_float
               (scroll_height scroller -. client_height scroller
              -. Dom.scroll_top scroller)
            < 2.)) )

let anchor_estimated_widget =
  ( "EditorView drawing doesn't overcompensate scroll position for poorly \
     estimated height",
    fun () ->
      let widgets : Browser.Editor_render.widget_host =
        {
          mount =
            (fun _ ->
              let div =
                Dom.create_element (get (Dom.global_document ())) "div"
              in
              Dom.set_attribute div "style" "height: 100px";
              Some div);
          update = (fun _ ~previous:_ _ -> false);
          destroy = (fun _ _ -> ());
          editable = (fun _ -> false);
          coords = (fun _ _ ~offset:_ ~side:_ -> None);
        }
      in
      let decorations _ =
        let widget = Widget.create ~estimated_height:1. () in
        let decoration = Decoration.widget ~block:true widget in
        E.Static
          (Decoration.set [ Decoration.range decoration ~from:200 ~to_:200 ])
      in
      let field =
        State.State_field.define ~create:decorations
          ~update:(fun _ -> decorations)
          ~provide:(State.Facet.from E.decorations)
          ()
      in
      let extensions = State.State_field.extension field in
      with_scroller ~widgets ~extensions ~height:100 ~doc:(String.make 400 '\n')
        (fun view scroller _ _ ->
          dispatch view
            (State.Transaction.spec
               ~effects:
                 [
                   E.scroll_into_view ~y:Start
                     (State.Selection_range.cursor 205);
                 ]
               ());
          E.measure view;
          let before = Dom.scroll_top scroller in
          dispatch view
            (State.Transaction.spec
               ~selection:(State.Editor_selection.single 205)
               ());
          E.measure view;
          check
            "selection update leaves the measured anchor scroll offset \
             unchanged"
            (Dom.scroll_top scroller = before)) )

let only_visible =
  ( "EditorView drawing only draws visible content",
    fun () ->
      let repeat count text =
        String.concat "" (List.init count (fun _ -> text))
      in
      with_scroller ~height:300
        ~doc:(repeat 500 "a\n" ^ repeat 500 "b\n")
        (fun view scroller content _ ->
          Dom.set_scroll_top scroller 3_000.;
          E.measure view;
          check "renders fewer than 500 blocks" (Dom.child_count content < 500);
          check "retains the overall scroll height"
            (scroll_height (element content) > 10_000.);
          check "the later half is outside the viewport"
            (not (String.contains (text_content content) 'b'));
          let last_child () = child content (Dom.child_count content - 1) in
          let gap = last_child () in
          let changes =
            State.Change_set.Edit
              {
                from = 2_000;
                to_ = None;
                insert = Some (String (State.Utf16.of_utf8 "\n\n"));
              }
          in
          dispatch view (State.Transaction.spec ~changes ());
          check "resizing the viewport gap retains its node"
            (Dom.same_node gap (last_child ()));
          Dom.set_scroll_top scroller (scroll_height scroller /. 2.);
          E.measure view;
          check "scrolling draws text from the later half"
            (String.contains (text_content content) 'b')) )

external scroll_width : Dom.element -> float = "scrollWidth" [@@mel.get]

let horizontal_line_gap =
  ( "EditorView drawing hides parts of long lines that are horizontally out of \
     view",
    fun () ->
      let doc =
        "one\ntwo\n?"
        ^ String.concat "" (List.init 3333 (fun _ -> "three "))
        ^ "!\nfour"
      in
      with_scroller ~height:300 ~doc (fun view scroller _ binding ->
          let default_width =
            let a = get (E.coords_at_pos view 0)
            and b = get (E.coords_at_pos view 1) in
            b.left -. a.left
          in
          let at pos =
            let point =
              get (binding.Browser.Editor_host.dom_at_pos ~pos ~side:1)
            in
            check "the document position maps to a text node"
              (Option.is_some (Dom.as_text point.node));
            let text = text_content point.node in
            check "only part of the long line is mounted"
              (String.length text < 20_000);
            check "the gap contributes to the overall width"
              (scroll_width scroller > default_width *. 16_000.);
            text
          in
          check "end marker is outside the initial viewport"
            (not (String.contains (at 9) '!'));
          Dom.set_scroll_left scroller (scroll_width scroller);
          E.measure view;
          check "end marker is inside the scrolled viewport"
            (String.contains (at 20_007) '!')) )

let vertical_line_gap =
  ( "EditorView drawing hides parts of long lines that are vertically out of \
     view",
    fun () ->
      let doc =
        "<" ^ String.concat "" (List.init 10_000 (fun _ -> "long line ")) ^ ">"
      in
      with_scroller ~extensions:E.line_wrapping ~height:100 ~doc
        (fun view scroller content _ ->
          let len = String.length doc in
          let partial () =
            let text = text_content content in
            check "only part of the wrapped line is mounted"
              (String.length text < len);
            text
          in
          check "start marker is inside the initial viewport"
            (String.contains (partial ()) '<');
          let viewport = E.viewport view in
          let visible =
            List.fold_left
              (fun total (r : View.View_host.range) -> total + r.to_ - r.from)
              0 (E.visible_ranges view)
          in
          check "visible ranges exclude hidden parts of the wrapped line"
            (visible < viewport.to_ - viewport.from);
          Dom.set_scroll_top scroller ((scroll_height scroller /. 2.) +. 100.);
          dispatch view
            (State.Transaction.spec
               ~selection:(State.Editor_selection.single (len / 2))
               ());
          E.measure view;
          let middle = partial () in
          check "neither end marker is mounted in the middle"
            (not (String.contains middle '<' || String.contains middle '>'));
          Dom.set_scroll_top scroller (scroll_height scroller);
          E.measure view;
          check "end marker is inside the final viewport"
            (String.contains (partial ()) '>')) )

let run () =
  List.fold_left
    (fun work (_, run) -> work |> Js.Promise.then_ (fun () -> run ()))
    (Js.Promise.resolve ())
    [
      shadow_root;
      scoped_theme;
      write_dom_selection;
      detached;
      resized_widget;
      read_dom_selection;
      widget_side;
      replaced_selection;
      wrapper_padding;
      nested_wrapper_padding;
      ( "external scroller clips the viewport and drives measurement",
        ancestor_scroll );
      selection_scroll;
      range_scroll;
      selection_windows;
      anchor_middle;
      anchor_bottom;
      anchor_estimated_widget;
      only_visible;
      horizontal_line_gap;
      vertical_line_gap;
    ]
