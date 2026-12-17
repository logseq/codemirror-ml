(* Browser fixtures adapted from view 6.44.2, test/webtest-domchange.ts,
   test/webtest-composition.ts, and test/webtest-events.ts, MIT. *)

module Browser = Codemirror_ml_melange
module Dom = Browser.Dom
module Selection = Browser.Selection
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module E = View.Editor_view
module H = Browser.Editor_host
module Range = State.Selection_range
module Decoration = View.Decoration

let expect label result = if not result then failwith label

let get = function
  | Some value -> value
  | None -> failwith "missing browser value"

let ok = function Ok () -> () | Error _ -> failwith "editor update failed"
let string = State.Utf16.of_utf8
let dom_string = Browser.Utf16.of_js_string

type fixture = {
  root : Dom.root;
  document : Dom.document;
  content : Dom.node;
  view : E.t;
  retained : H.retained;
}

let with_editor ?(extensions = State.Extension.empty) ?widgets ?(focus = true)
    doc run =
  let document = get (Dom.global_document ()) in
  let root = Dom.Document document in
  let body = Dom.node_of_element (get (Dom.body document)) in
  let editor = Dom.create_element document "div" in
  let scroller = Dom.create_element document "div" in
  let content = Dom.create_element document "div" in
  let node = Dom.node_of_element content in
  Dom.append_child (Dom.node_of_element scroller) node;
  Dom.append_child (Dom.node_of_element editor) (Dom.node_of_element scroller);
  Dom.append_child body (Dom.node_of_element editor);
  let retained =
    H.bind_retained ~root ~editor ~scroller ~content ?widgets
      ~edit_context:Disabled ()
  in
  let view =
    E.create ~host:retained.host
      ~doc:(State.Change_set.String (string doc))
      ~extensions ()
  in
  retained.attach view;
  if focus then E.focus view;
  let cleanup () =
    ok (E.destroy view);
    Dom.remove_child body (Dom.node_of_element editor)
  in
  match run { root; document; content = node; view; retained } with
  | () -> cleanup ()
  | exception exn ->
      cleanup ();
      raise exn

let send_input : Dom.node -> string -> string -> bool -> unit =
  [%mel.raw
    {| (target, type, data, composing) => {
    target.dispatchEvent(new InputEvent(type, {
      inputType: composing ? "insertCompositionText" : "insertText", data,
      isComposing: composing, bubbles: true, cancelable: true
    }))
  } |}]

let send_composition : Dom.node -> string -> unit =
  [%mel.raw
    {| (target, type) => { target.dispatchEvent(new CompositionEvent(type)) } |}]

let send_key : Dom.node -> string -> int -> bool =
  [%mel.raw
    {| (target, key, keyCode) => target.dispatchEvent(
    new KeyboardEvent("keydown", { key, keyCode, bubbles: true, cancelable: true })
  ) |}]

let set_text_content : Dom.node -> string -> unit =
  [%mel.raw {| (node, text) => { node.textContent = text } |}]

let text_content : Dom.node -> string =
  [%mel.raw {| node => node.textContent |}]

let set_html : Dom.node -> string -> unit =
  [%mel.raw {| (node, html) => { node.innerHTML = html } |}]

let set_attribute : Dom.node -> string -> string -> unit =
  [%mel.raw {| (node, name, value) => { node.setAttribute(name, value) } |}]

let get_attribute : Dom.node -> string -> string option =
  [%mel.raw {| (node, name) => node.getAttribute(name) ?? undefined |}]

let paste : Dom.node -> string -> bool =
  [%mel.raw
    {| (target, text) => {
    const transfer = new DataTransfer()
    transfer.setData("text/plain", text)
    return target.dispatchEvent(new ClipboardEvent("paste", {
      clipboardData: transfer, bubbles: true, cancelable: true
    }))
  } |}]

let copy_or_cut : Dom.node -> string -> string option =
  [%mel.raw
    {| (target, type) => {
    const transfer = new DataTransfer()
    const handled = !target.dispatchEvent(new ClipboardEvent(type, {
      clipboardData: transfer, bubbles: true, cancelable: true
    }))
    return handled ? transfer.getData("text/plain") : undefined
  } |}]

let selection_change : unit -> unit =
  [%mel.raw
    {| () => { document.dispatchEvent(new Event("selectionchange")) } |}]

let flush env = send_input env.content "input" "" (E.input_started env.view)
let child node index = get (Dom.child_at node index)
let dom_at env pos = get (env.retained.dom_at_pos ~pos ~side:1)
let text_at env pos = get (Dom.as_text (dom_at env pos).node)
let set_dom_text env pos text = Dom.set_text (text_at env pos) (dom_string text)
let state env = E.state env.view

let doc env =
  State.Utf16.to_utf8
    (State.Text.to_string (State.Editor_state.doc (state env)))

let main env =
  State.Editor_selection.main (State.Editor_state.selection (state env))

let doc_is env expected =
  let actual = doc env in
  expect
    ("document mismatch: " ^ actual ^ " expected: " ^ expected)
    (actual = expected)

let select env anchor head =
  let selection = State.Editor_selection.create [ Range.range ~anchor head ] in
  ok (E.dispatch_specs env.view [ State.Transaction.spec ~selection () ])

let replace env from to_ text =
  let changes =
    State.Change_set.Edit
      { from; to_ = Some to_; insert = Some (String (string text)) }
  in
  ok (E.dispatch_specs env.view [ State.Transaction.spec ~changes () ])

let collapse env node offset =
  Selection.collapse (get (Selection.get env.root)) { node; offset }

let append_text env parent value =
  let node =
    Dom.create_text env.document (dom_string value) |> Dom.node_of_text
  in
  Dom.append_child parent node;
  node

let append_element env parent tag =
  let node = Dom.create_element env.document tag |> Dom.node_of_element in
  Dom.append_child parent node;
  node

let composition_update env node ~at ~delete text =
  let value = get (Dom.as_text node) in
  let old = Browser.Utf16.to_js_string (Dom.text value) in
  let text =
    State.Utf16.to_code_units (string text)
    |> Browser.Utf16.of_code_units |> Result.get_ok
  in
  let text_length = Browser.Utf16.length text in
  let text = Browser.Utf16.to_js_string text in
  let replace : string -> int -> int -> string -> string =
    [%mel.raw
      {| (old, at, length, text) => old.slice(0, at) + text + old.slice(at + length) |}]
  in
  send_input env.content "beforeinput" text true;
  Dom.set_text value (dom_string (replace old at delete text));
  collapse env node (at + text_length);
  let before = get (Selection.read (get (Selection.get env.root))) in
  let parent = get (Dom.parent node) in
  flush env;
  let after = get (Selection.read (get (Selection.get env.root))) in
  expect "composition retains the native selection"
    (Dom.same_node after.focus.node before.focus.node
    && after.focus.offset = before.focus.offset);
  expect "composition keeps the active native text attached to its parent"
    (Dom.contains env.content node
    && Dom.same_node parent (get (Dom.parent node)));
  expect "composition is active after the input" (E.composing env.view)

let compose ?(after_end = fun () -> ()) env run =
  send_composition env.content "compositionstart";
  run ();
  send_composition env.content "compositionend";
  after_end ();
  flush env;
  ok (E.update env.view []);
  expect "composition ends"
    (not (E.input_started env.view || E.composing env.view))

let selection_replacement doc (anchor, head) replacement expected () =
  with_editor doc (fun env ->
      select env anchor head;
      set_text_content env.content replacement;
      flush env;
      doc_is env expected)

let crlf ?(extensions = State.Extension.empty) expected () =
  with_editor ~extensions "abc" (fun env ->
      let node = (dom_at env 1).node in
      set_dom_text env 1 "ab\r\nc";
      collapse env node 4;
      flush env;
      expect "CRLF state slice"
        (State.Utf16.to_utf8 (State.Editor_state.slice_doc (state env) ())
        = expected);
      expect "CRLF selection counts one line break" (Range.head (main env) = 3))

let decoration make ~from ~to_ =
  State.Facet.of_ E.decorations
    (E.Static (Decoration.set [ Decoration.range make ~from ~to_ ]))

let cancel_composition at from to_ insert expected () =
  with_editor "one\ntwo\nthree" (fun env ->
      let node = (dom_at env 5).node in
      compose env (fun () ->
          composition_update env node ~at ~delete:0 "x";
          replace env from to_ insert;
          expect "external overlap cancels composition"
            (not (E.composing env.view)));
      doc_is env expected)

let update_composition_text env ?(text = "") ?from ?to_ node =
  let native = get (Dom.as_text node) in
  let old = Browser.Utf16.to_js_string (Dom.text native) in
  let from = Option.value ~default:(Dom.max_offset node) from in
  let to_ = Option.value ~default:from to_ in
  let replace : string -> int -> int -> string -> string =
    [%mel.raw
      {| (old, from, to, text) => old.slice(0, from) + text + old.slice(to) |}]
  in
  let text = Browser.Utf16.decode_utf8 text in
  Dom.set_text native (dom_string (replace old from to_ text));
  collapse env node (from + Browser.Utf16.length (dom_string text))

let text_update env ?from ?to_ text node =
  update_composition_text env ~text ?from ?to_ node

(* Keep the upstream observer-flush checkpoints, using the host's synchronous
   input event to drain the real mutation observer. *)
let compose_with_ancestors ?(after_end = fun _ -> ()) env start updates =
  let selection = get (Selection.get env.root) in
  let focus () = (get (Selection.read selection)).focus in
  let rec ancestors node =
    match Dom.parent node with
    | Some parent when not (Dom.same_node parent env.content) ->
        parent :: ancestors parent
    | _ -> []
  in
  let checkpoint node =
    let before = focus () and stack = ancestors node in
    flush env;
    let rec check_ancestors before after =
      match (before, after) with
      | expected :: before, actual :: after ->
          expect "composition retains ancestor identity"
            (Dom.same_node expected actual);
          check_ancestors before after
      | _ -> ()
    in
    check_ancestors stack (ancestors node);
    expect "composition keeps the native text attached to the editor"
      (Option.fold ~none:false ~some:(Dom.contains env.content)
         (Dom.parent node));
    let after = focus () in
    expect "composition retains the native focus node"
      (Dom.same_node before.node after.node);
    expect "composition retains the native focus offset"
      (before.offset = after.offset);
    expect "composition input remains active" (E.input_started env.view)
  in
  send_composition env.content "compositionstart";
  let node = start () in
  checkpoint node;
  List.iter
    (fun update ->
      update node;
      checkpoint node)
    updates;
  send_composition env.content "compositionend";
  after_end node;
  flush env;
  ok (E.update env.view []);
  expect "composition ends"
    (not (E.input_started env.view || E.composing env.view))

let highlighted_words =
  let spans : string -> (int * int) array =
    [%mel.raw
      {| text => Array.from(text.matchAll(new RegExp("[A-Za-z0-9_]+", "g")),
            match => [match.index, match.index + match[0].length]) |}]
  in
  let word = Decoration.mark ~class_name:"word" () in
  State.Facet.compute E.decorations [ State.Facet.doc ] (fun state ->
      let text =
        State.Editor_state.slice_doc state ()
        |> State.Utf16.to_code_units |> Browser.Utf16.of_code_units
        |> Result.get_ok |> Browser.Utf16.to_js_string
      in
      let ranges =
        spans text |> Array.to_list
        |> List.map (fun (from, to_) -> Decoration.range word ~from ~to_)
      in
      E.Static (Decoration.set ranges))

let mapped_plugin_decorations ranges =
  let update value update =
    let changes = State.Change_set.desc (View.View_update.changes update) in
    value := Decoration.map !value changes
  in
  let plugin =
    E.Plugin.define
      ~spec:{ View.View_plugin.default_spec with update }
      ~decorations:(fun value -> !value)
      (fun _ () -> ref (Decoration.set ranges))
  in
  E.Plugin.extension plugin

let mark_range class_name ~from ~to_ =
  Decoration.range (Decoration.mark ~class_name ()) ~from ~to_

let composition_widget tag text : Browser.Editor_render.widget_host =
  {
    mount =
      (fun _ ->
        let element = Dom.create_element (get (Dom.global_document ())) tag in
        set_text_content (Dom.node_of_element element) text;
        Some element);
    update = (fun _ ~previous:_ _ -> false);
    destroy = (fun _ _ -> ());
    editable = (fun _ -> false);
    coords = (fun _ _ ~offset:_ ~side:_ -> None);
  }

let create_text env text =
  Dom.create_text env.document (dom_string text) |> Dom.node_of_text

let create_element env tag =
  Dom.create_element env.document tag |> Dom.node_of_element

let remove node = Dom.remove_child (get (Dom.parent node)) node
let remove_previous node = remove (get (Dom.previous_sibling node))

let last_child : Dom.node -> Dom.node option =
  [%mel.raw {| node => node.lastChild ?? undefined |}]

let clone_node : Dom.node -> bool -> Dom.node =
  [%mel.raw {| (node, deep) => node.cloneNode(deep) |}]

let inner_html : Dom.node -> string = [%mel.raw {| node => node.innerHTML |}]

let set_inner_text : Dom.node -> string -> unit =
  [%mel.raw {| (node, text) => { node.innerText = text } |}]

let query : Dom.node -> string -> Dom.node option =
  [%mel.raw {| (node, selector) => node.querySelector(selector) ?? undefined |}]

let count : Dom.node -> string -> int =
  [%mel.raw {| (node, selector) => node.querySelectorAll(selector).length |}]

let begin_text env pos text =
  let node = (dom_at env pos).node in
  update_composition_text env ~text node;
  node

let composition_in_mark ?(rewrap = false) () =
  let extensions =
    State.Extension.group
      [
        highlighted_words;
        mapped_plugin_decorations [ mark_range "a" ~from:0 ~to_:9 ];
      ]
  in
  with_editor ~extensions "one three" (fun env ->
      compose_with_ancestors env
        (fun () ->
          let space = (get (env.retained.dom_at_pos ~pos:4 ~side:(-1))).node in
          if rewrap then (
            let mark = get (Dom.parent space) in
            let parent = get (Dom.parent mark) in
            let first = clone_node mark false
            and last = clone_node mark false in
            Dom.append_child last (get (last_child mark));
            Dom.insert_before parent last ~before:(Dom.next_sibling mark);
            Dom.append_child first space;
            Dom.insert_before parent first ~before:(Dom.next_sibling mark));
          update_composition_text env ~text:"-" space;
          space)
        [
          (fun node ->
            let mark = get (Dom.parent node) in
            expect "composition stays inside mark a"
              (get_attribute mark "class" = Some "a");
            expect "mark contains the original highlighted words"
              (inner_html mark
             = "<span class=\"word\">one</span> -<span \
                class=\"word\">three</span>");
            update_composition_text env ~text:"." node);
        ];
      doc_is env "one -.three")

let decorated_composition_cases =
  [
    ( "Composition doesn't get interrupted by changes in decorations",
      fun () ->
        with_editor ~extensions:highlighted_words "foo ..." (fun env ->
            compose_with_ancestors env
              (fun () -> begin_text env 5 "")
              [ text_update env ~from:1 ~to_:4 "hi" ];
            doc_is env "foo hi") );
    ( "Composition works inside highlighted text",
      fun () ->
        with_editor ~extensions:highlighted_words "one two" (fun env ->
            compose_with_ancestors env
              (fun () -> begin_text env 1 "x")
              [ text_update env "y"; text_update env "." ];
            doc_is env "onexy. two") );
    ( "Composition can handle compositions spanning multiple tokens",
      fun () ->
        with_editor ~extensions:highlighted_words "one two" (fun env ->
            compose_with_ancestors env
              ~after_end:(fun node ->
                let mark = get (Dom.parent node) in
                remove_previous mark;
                remove_previous mark;
                update_composition_text env ~from:0 ~text:"xyzone " node)
              (fun () -> begin_text env 5 "a")
              [ text_update env "b"; text_update env "c" ];
            doc_is env "xyzone twoabc") );
    ( "Composition doesn't overwrite widgets next to the composition",
      fun () ->
        let widget = Decoration.Widget.create () in
        let ranges =
          List.map
            (fun side ->
              Decoration.range (Decoration.widget ~side widget) ~from:0 ~to_:0)
            [ -1; 1 ]
        in
        with_editor ~extensions:(mapped_plugin_decorations ranges)
          ~widgets:(composition_widget "var" "×") "" (fun env ->
            compose_with_ancestors env
              ~after_end:(fun _ ->
                expect "both adjacent widgets remain"
                  (count env.content "var" = 2))
              (fun () ->
                let line = (dom_at env 0).node in
                let node = create_text env "a" in
                Dom.insert_before line node ~before:(last_child line);
                update_composition_text env node;
                node)
              [ text_update env ~from:0 ~to_:1 "b" ];
            doc_is env "b") );
    ( "Composition works for composition in the middle of a mark",
      composition_in_mark ~rewrap:false );
    ( "Composition works when composition rewraps the middle of a mark",
      composition_in_mark ~rewrap:true );
    ( "Composition works before a block widget",
      fun () ->
        let widget = Decoration.widget ~side:1 (Decoration.Widget.create ()) in
        let extensions =
          mapped_plugin_decorations [ Decoration.range widget ~from:2 ~to_:2 ]
        in
        with_editor ~extensions ~widgets:(composition_widget "div" "---") "abcd"
          (fun env ->
            compose_with_ancestors env
              (fun () -> begin_text env 1 "p")
              [ text_update env "q"; text_update env "r" ];
            doc_is env "abpqrcd") );
    ( "Composition can handle browsers inserting new wrapper nodes around the \
       composition",
      fun () ->
        with_editor ~extensions:highlighted_words "one two" (fun env ->
            compose_with_ancestors env
              (fun () ->
                let mark = get (Dom.parent (dom_at env 1).node) in
                let wrapper = append_element env mark "font" in
                let node = append_text env wrapper "" in
                update_composition_text env ~text:"1" node;
                node)
              [ text_update env "2" ];
            doc_is env "one12 two") );
    ( "Composition can handle siblings being moved into a new wrapper",
      fun () ->
        with_editor ~extensions:highlighted_words "one two" (fun env ->
            compose_with_ancestors env
              (fun () ->
                let mark = get (Dom.parent (dom_at env 1).node) in
                let wrapper = create_element env "font" in
                Dom.insert_before
                  (get (Dom.parent mark))
                  wrapper ~before:(Some mark);
                Dom.append_child wrapper (clone_node mark true);
                remove mark;
                let node = append_text env wrapper "" in
                update_composition_text env ~text:"1" node;
                node)
              [ text_update env "2" ];
            doc_is env "one12 two") );
    ( "Composition can handle IME merging spans",
      fun () ->
        let ranges =
          [ mark_range "a" ~from:0 ~to_:1; mark_range "b" ~from:1 ~to_:6 ]
        in
        let field =
          State.State_field.define
            ~create:(fun _ -> Decoration.set ranges)
            ~update:(fun value transaction ->
              Decoration.map value
                (State.Change_set.desc (State.Transaction.changes transaction)))
            ~provide:(fun field ->
              State.Facet.from_map E.decorations field (fun set -> E.Static set))
            ()
        in
        with_editor ~extensions:(State.State_field.extension field) "(hello)"
          (fun env ->
            select env 1 6;
            compose_with_ancestors env
              (fun () -> begin_text env 2 "a")
              [
                (fun node ->
                  let a = get (query env.content ".a") in
                  let b = get (query env.content ".b") in
                  remove b;
                  set_inner_text a "";
                  ignore (append_text env a "(");
                  Dom.append_child a node;
                  Dom.set_text (get (Dom.as_text node)) (dom_string "a b");
                  Selection.set
                    (get (Selection.get env.root))
                    ~direction:Forward ~anchor:{ node; offset = 1 }
                    ~focus:{ node; offset = 3 });
                text_update env ~from:0 ~to_:3 "阿波";
              ];
            doc_is env "(阿波)") );
    ( "Composition can handle IME extending text nodes",
      fun () ->
        with_editor ~extensions:highlighted_words "x .a." (fun env ->
            compose_with_ancestors env
              (fun () ->
                let line = child env.content 0 in
                let dot = get (last_child line) in
                set_text_content dot " .a..";
                remove_previous dot;
                remove_previous dot;
                collapse env dot 5;
                dot)
              [];
            expect "DOM contains the extended text"
              (text_content env.content = "x .a..")) );
  ]

let dom_cases =
  [
    ( "DOM changes notices text changes",
      fun () ->
        with_editor "foo\nbar" (fun env ->
            set_dom_text env 1 "froo";
            flush env;
            doc_is env "froo\nbar") );
    ( "DOM changes handles browser enter behavior",
      fun () ->
        with_editor "foo\nbar" (fun env ->
            ignore (append_element env (child env.content 0) "br");
            ignore (append_element env (child env.content 0) "br");
            flush env;
            doc_is env "foo\n\nbar") );
    ( "DOM changes supports deleting lines",
      fun () ->
        with_editor "1\n2\n3\n4\n5\n6" (fun env ->
            for _ = 1 to 4 do
              Dom.remove_child env.content (child env.content 1)
            done;
            flush env;
            doc_is env "1\n6") );
    ( "DOM changes can deal with large insertions",
      fun () ->
        with_editor "okay" (fun env ->
            let line = child env.content 0 in
            for _ = 1 to 100 do
              let block = append_element env line "div" in
              ignore (append_text env block "ayayayayayay")
            done;
            flush env;
            doc_is env
              ("okay"
              ^ String.concat "" (List.init 100 (fun _ -> "\nayayayayayay"))))
    );
    ( "DOM changes properly handles selection for ambiguous backspace",
      fun () ->
        with_editor ~focus:false "foo" (fun env ->
            select env 2 2;
            ignore (send_key env.content "Backspace" 8);
            set_dom_text env 1 "fo";
            flush env;
            expect "ambiguous backspace anchors before last o"
              (Range.anchor (main env) = 1)) );
    ( "DOM changes notices text changes at the end of a long document",
      fun () ->
        let prefix = String.concat "" (List.init 15 (fun _ -> "foo\nbar\n")) in
        with_editor prefix (fun env ->
            set_text_content (dom_at env 120).node "a";
            flush env;
            doc_is env (prefix ^ "a")) );
    ( "DOM changes handles replacing a selection with a prefix of itself",
      selection_replacement "foo\nbar" (0, 7) "f" "f" );
    ( "DOM changes handles replacing a selection with a suffix of itself",
      selection_replacement "foo\nbar" (0, 7) "r" "r" );
    ( "DOM changes handles replacing a selection with a prefix of itself and \
       something else",
      selection_replacement "foo\nbar" (0, 7) "fa" "fa" );
    ( "DOM changes handles replacing a selection with a suffix of itself and \
       something else",
      selection_replacement "foo\nbar" (0, 7) "br" "br" );
    ( "DOM changes handles replacing a selection with new content that shares \
       a prefix and a suffix",
      selection_replacement "foo\nbar" (1, 6) "fo--ar" "fo--ar" );
    ( "DOM changes handles appending",
      fun () ->
        with_editor "foo\nbar" (fun env ->
            select env 7 7;
            ignore (append_element env env.content "div");
            flush env;
            doc_is env "foo\nbar\n") );
    ( "DOM changes handles deleting the first line and the newline after it",
      fun () ->
        with_editor "foo\nbar\n\nbaz" (fun env ->
            set_html env.content "bar<div><br></div><div>baz</div>";
            flush env;
            doc_is env "bar\n\nbaz") );
    ( "DOM changes handles deleting a line with an empty line after it",
      fun () ->
        with_editor "foo\nbar\n\nbaz" (fun env ->
            set_html env.content "<div>foo</div><br><div>baz</div>";
            flush env;
            doc_is env "foo\n\nbaz") );
    ( "DOM changes calls input handlers",
      fun () ->
        let handle view
            ({ View.Domchange.replaced; inserted } : View.Domchange.edit)
            ~default:_ =
          let insert =
            State.Text.to_string inserted
            |> State.Utf16.to_utf8 |> String.uppercase_ascii
          in
          let changes =
            State.Change_set.Edit
              {
                from = replaced.from_;
                to_ = Some replaced.to_;
                insert = Some (String (string insert));
              }
          in
          ok (E.dispatch_specs view [ State.Transaction.spec ~changes () ]);
          true
        in
        let extensions = State.Facet.of_ E.input_handler handle in
        with_editor ~extensions "abc" (fun env ->
            ignore (append_text env (child env.content 0) "d");
            flush env;
            doc_is env "abcD") );
    ( "DOM changes ignores dom-changes in read-only mode",
      fun () ->
        with_editor
          ~extensions:(State.Facet.of_ State.Editor_state.read_only_facet true)
          "abc" (fun env ->
            set_dom_text env 0 "abx";
            flush env;
            doc_is env "abc";
            expect "read-only DOM is restored" (text_content env.content = "abc"))
    );
    ("DOM changes can handle crlf insertion", crlf "ab\nc");
    ( "DOM changes works when line breaks are multiple characters",
      crlf
        ~extensions:
          (State.Facet.of_ State.Editor_state.line_separator (string "\r\n"))
        "ab\r\nc" );
    ( "DOM changes can repair attributes on lines",
      fun () ->
        with_editor
          ~extensions:
            (decoration (Decoration.line ~class_name:"x" ()) ~from:0 ~to_:0)
          "ab\ncd"
          (fun env ->
            set_attribute (child env.content 0) "class" "cm-line";
            set_attribute (child env.content 1) "foo" "foo";
            flush env;
            E.measure env.view;
            expect "line class is restored"
              (get_attribute (child env.content 0) "class" = Some "cm-line x");
            expect "unknown line attribute is removed"
              (get_attribute (child env.content 1) "foo" = None)) );
    ( "DOM changes can repair attributes on marks",
      fun () ->
        with_editor
          ~extensions:
            (decoration (Decoration.mark ~class_name:"x" ()) ~from:1 ~to_:3)
          "abcd"
          (fun env ->
            let mark = child (child env.content 0) 1 in
            set_attribute mark "class" "huh";
            flush env;
            E.measure env.view;
            expect "mark class is restored"
              (get_attribute mark "class" = Some "x")) );
  ]

let composition_cases =
  [
    ( "Composition supports composition on an empty line",
      fun () ->
        with_editor "foo\n\nbar" (fun env ->
            compose env (fun () ->
                let node = append_text env (child env.content 1) "a" in
                composition_update env node ~at:1 ~delete:0 "";
                composition_update env node ~at:1 ~delete:0 "b";
                composition_update env node ~at:2 ~delete:0 "c");
            doc_is env "foo\nabc\nbar") );
    ( "Composition supports composition at end of line in existing node",
      fun () ->
        with_editor "foo" (fun env ->
            let node = (dom_at env 2).node in
            compose env (fun () ->
                composition_update env node ~at:3 ~delete:0 "!";
                composition_update env node ~at:4 ~delete:0 "?");
            doc_is env "foo!?") );
    ( "Composition supports composition at end of line in a new node",
      fun () ->
        with_editor "foo" (fun env ->
            compose env (fun () ->
                let node = append_text env (child env.content 0) "!" in
                composition_update env node ~at:1 ~delete:0 "";
                composition_update env node ~at:1 ~delete:0 "?");
            doc_is env "foo!?") );
    ( "Composition supports composition at start of line in a new node",
      fun () ->
        with_editor "foo" (fun env ->
            compose env (fun () ->
                let line = child env.content 0 in
                let node =
                  Dom.create_text env.document (dom_string "!")
                  |> Dom.node_of_text
                in
                Dom.insert_before line node ~before:(Dom.first_child line);
                composition_update env node ~at:1 ~delete:0 "";
                composition_update env node ~at:1 ~delete:0 "?");
            doc_is env "!?foo") );
    ( "Composition supports composition inside existing text",
      fun () ->
        with_editor "foo" (fun env ->
            let node = (dom_at env 2).node in
            compose env (fun () ->
                composition_update env node ~at:1 ~delete:0 "x";
                composition_update env node ~at:2 ~delete:0 "y";
                composition_update env node ~at:3 ~delete:0 "z");
            doc_is env "fxyzoo") );
    ( "Composition can deal with Android-style newline-after-composition",
      fun () ->
        with_editor "abcdef" (fun env ->
            let node = (dom_at env 2).node in
            compose env
              ~after_end:(fun () ->
                let block = append_element env (get (Dom.parent node)) "div" in
                ignore (append_text env block "def");
                Dom.set_text (get (Dom.as_text node)) (dom_string "abcxy");
                collapse env block 0)
              (fun () ->
                composition_update env node ~at:3 ~delete:0 "x";
                composition_update env node ~at:4 ~delete:0 "y");
            doc_is env "abcxy\ndef") );
    ( "Composition handles replacement of existing words",
      fun () ->
        with_editor "one two three" (fun env ->
            let node = (dom_at env 2).node in
            compose env (fun () ->
                composition_update env node ~at:4 ~delete:3 "five";
                composition_update env node ~at:4 ~delete:4 "seven";
                composition_update env node ~at:4 ~delete:5 "zero");
            doc_is env "one zero three") );
    ( "Composition cancels composition when a change fully overlaps with it",
      cancel_composition 3 2 10 "---" "on---hree" );
    ( "Composition cancels composition when a change partially overlaps with it",
      cancel_composition 0 5 12 "---" "one\nx---ee" );
    ( "Composition cancels composition when a change happens inside of it",
      cancel_composition 0 5 6 "!" "one\nx!wo\nthree" );
    ( "Composition doesn't cancel composition when a change happens elsewhere",
      fun () ->
        with_editor "one\ntwo\nthree" (fun env ->
            let node = (dom_at env 5).node in
            compose env (fun () ->
                composition_update env node ~at:0 ~delete:0 "x";
                composition_update env node ~at:1 ~delete:0 "y";
                replace env 1 2 "!";
                expect "an edit on an earlier line leaves composition active"
                  (E.composing env.view);
                composition_update env node ~at:2 ~delete:0 "z");
            doc_is env "o!e\nxyztwo\nthree") );
    ( "Composition handles compositions rapidly following each other",
      fun () ->
        with_editor "one\ntwo" (fun env ->
            send_composition env.content "compositionstart";
            let one = (dom_at env 1).node in
            composition_update env one ~at:3 ~delete:0 "!";
            send_composition env.content "compositionend";
            Dom.set_text (get (Dom.as_text one)) (dom_string "one!!");
            let second_line = child env.content 1 in
            send_composition env.content "compositionstart";
            expect "second line is retained"
              (Dom.same_node second_line (child env.content 1));
            let two = child second_line 0 in
            composition_update env two ~at:3 ~delete:0 ".";
            send_composition env.content "compositionend";
            flush env;
            doc_is env "one!!\ntwo.") );
    ( "Composition applies compositions at secondary cursors",
      fun () ->
        with_editor
          ~extensions:
            (State.Facet.of_ State.Editor_state.allow_multiple_selections true)
          "one\ntwo" (fun env ->
            let selection =
              State.Editor_selection.create [ Range.cursor 3; Range.cursor 7 ]
            in
            ok
              (E.dispatch_specs env.view
                 [ State.Transaction.spec ~selection () ]);
            let node = (dom_at env 2).node in
            compose env (fun () ->
                composition_update env node ~at:3 ~delete:0 "·";
                composition_update env node ~at:3 ~delete:1 "-";
                composition_update env node ~at:3 ~delete:1 "→");
            doc_is env "one→\ntwo→") );
    ( "Composition applies compositions at secondary cursors even when the \
       change is before the cursor",
      fun () ->
        with_editor
          ~extensions:
            (State.Facet.of_ State.Editor_state.allow_multiple_selections true)
          "one\ntwo" (fun env ->
            let selection =
              State.Editor_selection.create [ Range.cursor 3; Range.cursor 7 ]
            in
            ok
              (E.dispatch_specs env.view
                 [ State.Transaction.spec ~selection () ]);
            let node = (dom_at env 2).node in
            compose env (fun () ->
                composition_update env node ~at:3 ~delete:0 "X";
                composition_update env node ~at:4 ~delete:0 "Y";
                composition_update env node ~at:3 ~delete:1 "Z");
            doc_is env "oneZY\ntwoZY") );
    ( "Composition doesn't try to apply multi-cursor composition in a single \
       node",
      fun () ->
        with_editor
          ~extensions:
            (State.Facet.of_ State.Editor_state.allow_multiple_selections true)
          "onetwo" (fun env ->
            let selection =
              State.Editor_selection.create [ Range.cursor 3; Range.cursor 6 ]
            in
            ok
              (E.dispatch_specs env.view
                 [ State.Transaction.spec ~selection () ]);
            let node = (dom_at env 2).node in
            compose env (fun () ->
                composition_update env node ~at:3 ~delete:0 "X";
                composition_update env node ~at:4 ~delete:0 "Y");
            doc_is env "oneXYtwo") );
  ]

let signal : Dom.node -> string -> bool =
  [%mel.raw
    {| (target, type) => target.dispatchEvent(new Event(type, {cancelable: true})) |}]

let with_log run () =
  let log = ref [] in
  let push event tag =
    let name = View.View_event.name event in
    log := (if tag = "" then name else name ^ "-" ^ tag) :: !log
  in
  let handler ?(handled = false) name tag =
    E.event_handlers
      [
        ( name,
          fun _ event ->
            push event tag;
            handled );
      ]
  in
  let observer name tag =
    E.event_observers [ (name, fun _ event -> push event tag) ]
  in
  let with_handlers extensions =
    with_editor ~focus:false ~extensions:(State.Extension.group extensions) ""
  in
  let trace expected =
    expect
      ("event log should be " ^ expected)
      (String.concat " " (List.rev !log) = expected)
  in
  run
    (fun name tag -> handler name tag)
    (fun name tag -> handler ~handled:true name tag)
    observer with_handlers trace

let event_cases =
  [
    ( "EditorView events runs built-in handlers",
      fun () ->
        with_editor ~focus:false "" (fun env ->
            ignore (signal env.content "focus");
            expect "native focus reaches the built-in handler"
              (Option.value ~default:0. (E.last_focus_time env.view) > 0.)) );
    ( "EditorView events runs custom handlers",
      with_log (fun handler _ _ with_handlers trace ->
          with_handlers
            [ handler "focus" "" ]
            (fun env ->
              ignore (signal env.content "focus");
              trace "focus")) );
    ( "EditorView events runs handlers in the right order",
      with_log (fun handler _ _ with_handlers trace ->
          with_handlers
            [
              State.Extension.group [ handler "x" "a"; handler "y" "?" ];
              handler "x" "b";
              State.Precedence.high (handler "x" "c");
            ]
            (fun env ->
              ignore (signal env.content "x");
              trace "x-c x-a x-b")) );
    ( "EditorView events stops running handlers on handled events",
      with_log (fun handler handled _ with_handlers trace ->
          with_handlers
            [ handled "x" "a"; handler "x" "b" ]
            (fun env ->
              expect "handled event prevents browser default"
                (not (signal env.content "x"));
              trace "x-a")) );
    ( "EditorView events runs observers before handlers",
      with_log (fun handler _ observer with_handlers trace ->
          with_handlers
            [ handler "x" "a"; observer "x" "b" ]
            (fun env ->
              ignore (signal env.content "x");
              trace "x-b x-a")) );
    ( "EditorView events can dynamically change event handlers",
      with_log (fun handler _ _ with_handlers trace ->
          let compartment = State.Compartment.create () in
          with_handlers
            [
              handler "x" "a";
              State.Compartment.of_ compartment (handler "x" "b");
            ]
            (fun env ->
              ignore (signal env.content "x");
              let effects =
                [
                  State.Compartment.reconfigure compartment
                    State.Extension.empty;
                  State.State_effect.of_ State.State_effect.append_config
                    (handler "y" "c");
                ]
              in
              ok
                (E.dispatch_specs env.view
                   [ State.Transaction.spec ~effects () ]);
              List.iter
                (fun name -> ignore (signal env.content name))
                [ "x"; "y"; "z" ];
              trace "x-a x-b x-a y-c")) );
    ( "EditorView events runs handlers with this bound to the plugin",
      fun () ->
        let called = ref "" in
        let plugin =
          E.Plugin.define
            ~spec:
              {
                View.View_plugin.default_spec with
                event_handlers =
                  [
                    ( "x",
                      fun value _ _ ->
                        called := "yes " ^ value;
                        false );
                  ];
              }
            (fun _ () -> "!")
        in
        with_editor ~extensions:(E.Plugin.extension plugin) ~focus:false ""
          (fun env ->
            ignore (signal env.content "x");
            expect "plugin handler receives its own value" (!called = "yes !"))
    );
  ]

let live_selection_and_transfer () =
  with_editor "abc" (fun env ->
      select env 3 3;
      let point = dom_at env 1 in
      collapse env point.node point.offset;
      selection_change ();
      expect "focused DOM selection becomes the State selection"
        (Range.head (main env) = 1);
      expect "paste event is intercepted by the retained host"
        (not (paste env.content "Q"));
      doc_is env "aQbc";
      select env 1 3;
      expect "copy writes the selected text"
        (copy_or_cut env.content "copy" = Some "Qb");
      doc_is env "aQbc";
      expect "cut writes the selected text"
        (copy_or_cut env.content "cut" = Some "Qb");
      doc_is env "ac")

let normalized_paste () =
  let handle_paste _ event =
    match View.View_event.get View.View_event.paste event with
    | Some (View.Clipboard.Clipboard_data { plain = Some text; _ }) ->
        State.Utf16.equal text (string "https://example.org")
    | _ -> false
  in
  with_editor
    ~extensions:(E.event_handlers [ ("paste", handle_paste) ])
    "abc"
    (fun env ->
      select env 1 1;
      expect "paste handler cancels the browser default"
        (not (paste env.content "https://example.org"));
      doc_is env "abc";
      ignore (paste env.content "Q");
      doc_is env "aQbc")

let focused_editor_owns_selection () =
  with_editor "abc" (fun first ->
      select first 2 2;
      with_editor "def" (fun second ->
          let point = dom_at second 1 in
          collapse second point.node point.offset;
          selection_change ();
          expect "focused editor receives native selection"
            (Range.head (main second) = 1);
          expect "unfocused editor keeps its State selection"
            (Range.head (main first) = 2);
          select first 3 3;
          let actual = get (Selection.read (get (Selection.get second.root))) in
          expect
            "unfocused editor leaves the focused editor's native selection \
             intact"
            (Dom.same_node actual.focus.node point.node
            && actual.focus.offset = point.offset)))

let rewrite_element_boundary_selection () =
  with_editor ~extensions:highlighted_words "abc x" (fun env ->
      let line = get (query env.content ".cm-line") in
      collapse env line 1;
      select env 3 3;
      let actual = get (Selection.read (get (Selection.get env.root))) in
      expect "collapsed selection is rewritten into a text position"
        (Option.is_some (Dom.as_text actual.focus.node)))

let run () =
  let failures =
    List.filter_map
      (fun (name, run) ->
        try
          run ();
          None
        with exn -> Some (name ^ ": " ^ Printexc.to_string exn))
      (dom_cases @ composition_cases @ decorated_composition_cases @ event_cases
      @ [
          ( "retained selection and clipboard transfer",
            live_selection_and_transfer );
          ("typed paste payload and default fallback", normalized_paste);
          ("focused editor owns selection", focused_editor_owns_selection);
          ( "element-boundary selection is rewritten",
            rewrite_element_boundary_selection );
        ])
  in
  if failures <> [] then failwith (String.concat "\n" failures)
