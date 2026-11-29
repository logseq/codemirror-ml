module Browser = Codemirror_ml_melange
module Dom = Browser.Dom
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Editor = View.Editor_view
module History = Codemirror_ml_commands.History
module Search = Codemirror_ml_search.Search_view

let check message result = if not result then failwith message
let text = State.Utf16.of_utf8

let with_editor ~doc ~extensions run =
  let document = Option.get (Dom.global_document ()) in
  let root = Dom.Document document in
  let body = Dom.node_of_element (Option.get (Dom.body document)) in
  let add parent =
    let element = Dom.create_element document "div" in
    Dom.append_child parent (Dom.node_of_element element);
    element
  in
  let editor = add body in
  let scroller = add (Dom.node_of_element editor) in
  let content = add (Dom.node_of_element scroller) in
  let binding = Browser.Editor_host.bind_retained ~root ~editor ~scroller ~content () in
  let view =
    Editor.create ~host:binding.host ~extensions
      ~doc:(State.Change_set.String (text doc)) ()
  in
  binding.attach view;
  let cleanup () =
    Result.get_ok (Editor.destroy view);
    Dom.remove_child body (Dom.node_of_element editor)
  in
  match run root editor content view with
  | value ->
      cleanup ();
      value
  | exception error ->
      cleanup ();
      raise error

let contents view =
  State.Editor_state.doc (Editor.state view) |> State.Text.to_string
  |> State.Utf16.to_utf8

let history_event : string -> [ `Text_input ] Browser.Input.event =
  [%mel.raw {|inputType => new InputEvent("beforeinput", {
    inputType, bubbles: true, cancelable: true
  })|}]

external dispatch_input : Dom.element -> [ `Text_input ] Browser.Input.event -> bool
  = "dispatchEvent" [@@mel.send]

let history () =
  let current_event = ref None in
  let cancellations = ref [] in
  let extensions =
    State.Extension.group [
      History.history ();
      State.Facet.of_ Editor.update_listener (fun update ->
        if View.View_update.doc_changed update then
          Option.iter
            (fun event ->
              cancellations := Browser.Input.default_prevented event :: !cancellations)
            !current_event);
    ]
  in
  with_editor ~doc:"before" ~extensions
    (fun _ _ content view ->
      let fire_history input_type =
        let event = history_event input_type in
        current_event := Some event;
        not (dispatch_input content event)
      in
      let change = State.Change_set.Edit
          { from = 0; to_ = Some 6; insert = Some (String (text "after")) }
      in
      Result.get_ok
        (Editor.dispatch_specs view [State.Transaction.spec ~changes:change ()]);
      check "document has pending browser undo" (contents view = "after");
      check "historyUndo cancels the browser default"
        (fire_history "historyUndo");
      check "browser undo updates EditorState" (contents view = "before");
      check "empty historyUndo still cancels the browser default"
        (fire_history "historyUndo");
      check "historyRedo cancels the browser default"
        (fire_history "historyRedo");
      check "browser redo updates EditorState" (contents view = "after");
      check "each History update sees the native event already cancelled"
        (!cancellations = [true; true]))

let query_count : Dom.element -> string -> int =
  [%mel.raw {|(editor, selector) => editor.querySelectorAll(selector).length|}]

let change_input : Dom.element -> string -> unit =
  [%mel.raw {|(input, value) => {
    input.value = value
    input.dispatchEvent(new InputEvent("input", {bubbles: true}))
  }|}]

let commit_input : Dom.element -> unit =
  [%mel.raw {|input => input.dispatchEvent(new KeyboardEvent("keyup", {bubbles: true}))|}]

let editor_key : Dom.element -> string -> int -> bool -> bool -> bool -> bool =
  [%mel.raw {|(element, key, keyCode, mod, shiftKey, altKey) => {
    const mac = /^(Mac|iP)/.test(navigator.platform)
    return !element.dispatchEvent(new KeyboardEvent("keydown", {
      key, keyCode, shiftKey, altKey, metaKey: mod && mac, ctrlKey: mod && !mac,
      cancelable: true, bubbles: true
    }))
  }|}]

external text_content : Dom.element -> string = "textContent" [@@mel.get]

let is_selection view from to_ =
  let range = State.Editor_selection.main (State.Editor_state.selection (Editor.state view)) in
  State.Selection_range.from range = from && State.Selection_range.to_ range = to_

let search () =
  let focused_on_mount = ref false in
  let extensions =
    State.Extension.group [
      State.Facet.of_ Editor.keymap Search.search_keymap;
      State.Facet.of_ Editor.update_listener (fun update ->
        let view = View.View_update.view update in
        if Search.search_panel_open (Editor.state view)
           && Editor.panel_has_focus ~field:"search" view "search"
        then focused_on_mount := true);
    ]
  in
  with_editor ~doc:"word other word" ~extensions
    (fun root editor content view ->
      let element selector = Option.get (Dom.query_selector root selector) in
      Editor.focus view;
      check "Mod-f opens Search" (editor_key content "f" 70 true false false);
      check "the opening update sees input focus" !focused_on_mount;
      let input = element ".cm-search input[name=search]" in
      change_input input "word";
      check "input waits for a search commit" (query_count editor ".cm-searchMatch" = 0);
      commit_input input;
      check "visible search matches render through retained View"
        (query_count editor ".cm-searchMatch" = 2);
      check "panel F3 selects the first match"
        (editor_key input "F3" 114 false false false && is_selection view 0 4);
      check "panel F3 advances to the second match"
        (editor_key input "F3" 114 false false false && is_selection view 11 15);
      check "selection match styling and announcement update"
        (query_count editor ".cm-searchMatch-selected" = 1
         && text_content (element ".cm-announced[aria-live=polite]") <> "");
      check "panel Shift-F3 goes to the previous match"
        (editor_key input "F3" 114 false true false && is_selection view 0 4);
      let replacement = element ".cm-search input[name=replace]" in
      change_input replacement "x";
      commit_input replacement;
      check "Enter in replacement input replaces the match and advances"
        (editor_key replacement "Enter" 13 false false false && contents view = "x other word"
         && is_selection view 8 12);
      check "Escape removes the Search panel and returns focus"
        (editor_key input "Escape" 27 false false false
         && not (Search.search_panel_open (Editor.state view))
         && Editor.has_focus view && query_count editor ".cm-searchMatch" = 0);
      check "Mod-Alt-g opens goto-line and focuses its text field"
        (editor_key content "g" 71 true false true
         && Editor.panel_has_focus ~field:"line" view "cm-goto-line"))
