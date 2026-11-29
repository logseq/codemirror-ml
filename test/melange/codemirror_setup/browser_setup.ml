module S = Codemirror_ml_state
module Setup = Codemirror_ml_codemirror
module E = Setup.Editor_view
module Host = Codemirror_ml_melange
module Dom = Host.Dom

let check message condition = if not condition then failwith message
let require = function Some value -> value | None -> failwith "Missing browser element"
let node = Dom.node_of_element

let keyboard : Dom.element -> string -> bool -> bool -> bool =
  [%mel.raw {| (el, key, ctrlKey, metaKey) => !el.dispatchEvent(
    new KeyboardEvent("keydown", {key, ctrlKey, metaKey, bubbles: true, cancelable: true})
  ) |}]

let before_input : Dom.element -> string -> bool =
  [%mel.raw {| (el, data) => !el.dispatchEvent(new InputEvent("beforeinput", {
    data, inputType: "insertText", bubbles: true, cancelable: true
  })) |}]

let settle : unit -> unit Js.Promise.t =
  [%mel.raw {| () => new Promise(resolve =>
    requestAnimationFrame(() => requestAnimationFrame(() => resolve()))) |}]

let run () =
  let document = require (Dom.global_document ()) in
  let root = Dom.Document document in
  let append parent =
    let child = Dom.create_element document "div" in
    Dom.append_child (node parent) (node child);
    child
  in
  let editor = append (require (Dom.body document)) in
  Dom.set_attribute editor "id" "setup-editor";
  Dom.set_attribute editor "style" "width:360px;height:120px";
  let scroller = append editor in
  let content = append scroller in
  let hosted = Host.Editor_host.bind_retained ~root ~editor ~scroller ~content () in
  let extension = S.Compartment.create () in
  let value = S.Utf16.of_utf8 "word word\nA\226\128\139B\n(a)\n" in
  let view = E.create ~host:hosted.host ~doc:(S.Change_set.String value)
      ~extensions:(S.Compartment.of_ extension Setup.basic_setup) () in
  hosted.attach view;
  E.focus view;
  let has selector =
    Option.is_some (Dom.query_selector root ("#setup-editor " ^ selector))
  in
  let state () = E.state view in
  let edit specs = check "editor transaction" (Result.is_ok (E.dispatch_specs view specs)) in
  let select ?head anchor =
    edit [ S.Transaction.spec ~selection:(S.Editor_selection.single ?head anchor) () ]
  in
  Js.Promise.then_
    (fun () ->
      List.iter (fun selector -> check ("Basic setup renders " ^ selector) (has selector))
        [ ".cm-lineNumbers .cm-gutterElement";
          ".cm-lineNumbers .cm-activeLineGutter";
          ".cm-foldGutter";
          ".cm-activeLine";
          ".cm-specialChar" ];
      select ~head:4 0;
      check "basic highlights the other occurrence of a selection" (has ".cm-selectionMatch");
      let third_line = S.Text.line_bounds (S.Editor_state.doc (state ())) 3 in
      select (third_line.from + 1);
      check "basic highlights matching brackets" (has ".cm-matchingBracket");
      select (S.Utf16.length value);
      check "basic browser input pairs opening brackets" (before_input content "(");
      check "paired Backspace wins in the browser"
        (keyboard content "Backspace" false false
         && S.Utf16.equal (S.Editor_state.slice_doc (state ()) ()) value);
      let mac = E.keyboard_platform view = Codemirror_ml_view.Keymap.Mac in
      check "basic Mod-f is handled" (keyboard content "f" (not mac) mac);
      check "basic Mod-f opens the search panel" (has ".cm-search");
      check "closing the search panel"
        (Codemirror_ml_search.Search_view.close_search_panel view);
      edit [ S.Transaction.spec ~effects:[S.Compartment.reconfigure extension Setup.minimal_setup] () ];
      Js.Promise.then_
        (fun () ->
          check "minimal setup keeps special-character highlighting" (has ".cm-specialChar");
          List.iter
            (fun selector -> check ("Minimal setup removes " ^ selector) (not (has selector)))
            [ ".cm-lineNumbers"; ".cm-foldGutter"; ".cm-activeLine" ];
          select (third_line.from + 1);
          check "minimal omits bracket matching" (not (has ".cm-matchingBracket"));
          select ~head:4 0;
          check "minimal omits selection matches" (not (has ".cm-selectionMatch"));
          check "the search panel stays closed" (not (has ".cm-search"));
          check "minimal Mod-f is unhandled" (not (keyboard content "f" (not mac) mac));
          check "destroy the editor" (Result.is_ok (E.destroy view));
          Js.Promise.resolve "CodeMirror setup browser contract passed")
        (settle ()))
    (settle ())
