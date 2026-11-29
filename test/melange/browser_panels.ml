module Browser = Codemirror_ml_melange
module Dom = Browser.Dom
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Editor = View.Editor_view

let edit_field : Dom.element -> unit =
  [%mel.raw {|field => {
    field.setRangeText("x", 1, 1, "end")
    field.dispatchEvent(new InputEvent("input", {bubbles: true}))
  }|}]

let press_unicode_key : Dom.element -> bool =
  [%mel.raw {|field => field.dispatchEvent(new KeyboardEvent("keydown", {
    key: "😀", bubbles: true, cancelable: true
  }))|}]

external caret : Dom.element -> int = "selectionStart" [@@mel.get]

let check message result = if not result then failwith message
let text = State.Utf16.of_utf8

let run () =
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
  let commit = State.State_effect.define () in
  let field =
    State.State_field.define ~create:(fun _ -> text "seed")
      ~update:(fun previous tr ->
        List.find_map (State.State_effect.get commit) (State.Transaction.effects tr)
        |> Option.value ~default:previous)
      ()
  in
  let scope = "panel-contract" in
  let panel view =
    let value = State.Editor_state.field (Editor.state view) field in
    Some View.Panel_ui.{
      id = scope; class_name = scope; top = false; position = 0; scope = Some scope;
      controls = [Text { name = "query"; label = "Query"; value; main = true }];
      on_event = (function
        | Text_changed ("query", next) ->
            Result.is_ok (Editor.dispatch_specs view
              [State.Transaction.spec ~effects:[State.State_effect.of_ commit next] ()])
        | _ -> false);
    }
  in
  let select pos view =
    Result.is_ok (Editor.dispatch_specs view
      [State.Transaction.spec ~selection:(State.Editor_selection.single pos) ()])
  in
  let key = Result.get_ok (View.Keymap.parse_shortcut "\240\159\152\128") in
  let extensions =
    State.Extension.group [
      State.State_field.extension field;
      State.Facet.of_ Editor.panels panel;
      State.Facet.of_ Editor.keymap [
        Editor.key_binding ~key ~run:(select 1) ();
        Editor.key_binding ~key ~scopes:[scope] ~run:(select 2) ();
      ];
    ]
  in
  let view = Editor.create ~host:binding.host ~extensions
      ~doc:(State.Change_set.String (text "abc")) () in
  binding.attach view;
  Fun.protect
    ~finally:(fun () ->
      Result.get_ok (Editor.destroy view);
      Dom.remove_child body (Dom.node_of_element editor))
    (fun () ->
      let field_element () =
        Option.get (Dom.query_selector root ".panel-contract input")
      in
      Editor.focus_panel view scope { field = "query"; select = true };
      let input = field_element () in
      edit_field input;
      check "input commits into editor state"
        (State.Utf16.equal (text "sxeed")
           (State.Editor_state.field (Editor.state view) field));
      check "panel input retains its caret when the transaction renders"
        (Dom.same_node (Dom.node_of_element input) (Dom.node_of_element (field_element ()))
         && caret input = 2 && Editor.panel_has_focus ~field:"query" view scope);
      check "panel key prevents default" (not (press_unicode_key input));
      let selection = State.Editor_state.selection (Editor.state view) in
      check "a non-BMP key uses the panel scope"
        (State.Selection_range.head (State.Editor_selection.main selection) = 2);
      check "panel command preserves input focus" (Editor.panel_has_focus view scope))
