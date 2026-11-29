module A = Codemirror_ml_autocomplete
module S = Codemirror_ml_state
module E = Codemirror_ml_view.Editor_view
module Host = Codemirror_ml_melange
module Dom = Host.Dom
module Lint = Codemirror_ml_lint.Lint

let require label = function Some value -> value | None -> failwith label
let check label value = if not value then failwith label
let units s = S.Utf16.of_utf8 s |> S.Utf16.to_code_units
external attr : Dom.element -> string -> string option = "getAttribute"
[@@mel.send] [@@mel.return null_to_opt]
external text_content : Dom.element -> string = "textContent" [@@mel.get]

let wait_for : (unit -> bool) -> unit Js.Promise.t =
  [%mel.raw {| (ready) => new Promise((resolve, reject) => {
    const start = performance.now()
    function check() {
      try {
        if (ready()) resolve()
        else if (performance.now() - start > 2000) reject(Error("Editor did not settle"))
        else requestAnimationFrame(check)
      } catch (error) { reject(error) }
    }
    check()
  }) |}]

let press : Dom.element -> string -> bool =
  [%mel.raw {| (element, key) => !element.dispatchEvent(
    new KeyboardEvent("keydown", {key, bubbles: true, cancelable: true})
  ) |}]

let mouse_down : Dom.element -> bool =
  [%mel.raw {| element => !element.dispatchEvent(new MouseEvent("mousedown", {
    button: 0, bubbles: true, cancelable: true
  })) |}]

let mouse_move : Dom.element -> unit =
  [%mel.raw {| element => {
    element.dispatchEvent(new MouseEvent("mousemove", {bubbles: true}))
  } |}]

let text_input : Dom.element -> Host.Utf16.t -> bool =
  [%mel.raw {| (element, data) => !element.dispatchEvent(new InputEvent("beforeinput", {
    inputType: "insertText", data, bubbles: true, cancelable: true
  })) |}]

let list_in root = Dom.query_selector root "[role=listbox]"

let editor_in_body () =
  let document = require "document" (Dom.global_document ()) in
  let body = require "body" (Dom.body document) in
  let root = Dom.Document document in
  let add parent tag =
    let element = Dom.create_element document tag in
    Dom.append_child (Dom.node_of_element parent) (Dom.node_of_element element);
    element
  in
  let editor = add body "div" in
  let scroller = add editor "div" in
  let content = add scroller "div" in
  let outside = add body "button" in
  Dom.set_attribute editor "style" "width:400px;height:160px";
  let hosted = Host.Editor_host.bind_retained ~root ~editor ~scroller ~content () in
  (root, editor, content, outside, hosted)

let typed view text =
  let state = E.state view in
  let selection = S.Editor_selection.main (S.Editor_state.selection state) in
  let from = S.Selection_range.from selection in
  let to_ = S.Selection_range.to_ selection in
  let text = S.Utf16.of_utf8 text in
  let end_ = from + S.Utf16.length text in
  let changes = S.Change_set.Edit { from; to_ = Some to_; insert = Some (String text) } in
  let transaction =
    S.Transaction.spec ~changes ~selection:(S.Editor_selection.single end_)
      ~user_event:"input.type" () in
  check "type transaction" (Result.is_ok (E.dispatch_specs view [transaction]))

let pinned_dom () =
  let root, editor, _, _, hosted = editor_in_body () in
  let static labels =
    A.Completion.complete_from_editor_list
      (List.map (fun label -> A.Completion.make (units label)) labels)
  in
  let start source =
    let view = E.create ~host:hosted.host
        ~extensions:(A.View.autocompletion
          ~config:(A.Config.make ~override:[source] ~activate_on_typing_delay:0. ()) ()) () in
    hosted.attach view;
    E.focus view;
    view
  in
  let source = static ["primitive-classnames"; "print"; "proxy"] in
  let queried = ref false in
  let once = A.Completion.source (fun context ->
      if !queried then Immediate None else (
        queried := true;
        A.Completion.run_source source context)) in
  let view = start once in
  let selected () =
    Option.map text_content (Dom.query_selector root "[aria-selected=true]")
  in
  typed view "p";
  wait_for (fun () -> selected () = Some "primitive-classnames")
  |> Js.Promise.then_ (fun () ->
    typed view "rin";
    wait_for (fun () -> selected () = Some "print"))
  |> Js.Promise.then_ (fun () ->
    check "destroy refinement editor" (Result.is_ok (E.destroy view));
    let parent = require "editor parent" (Dom.parent (Dom.node_of_element editor)) in
    Dom.remove_child parent (Dom.node_of_element editor);
    let root, _, _, _, hosted = editor_in_body () in
    let view = E.create ~host:hosted.host
        ~doc:(S.Change_set.String (S.Utf16.of_utf8 "woo o"))
        ~selection:(S.Editor_selection.single 5)
        ~extensions:(A.View.autocompletion
          ~config:(A.Config.make ~override:[static ["one"; "two"]] ()) ()) () in
    hosted.attach view;
    check "start completion for retention" (A.View.start_completion view);
    let tooltip () = Dom.query_selector root ".cm-tooltip-autocomplete" in
    wait_for (fun () -> Option.is_some (tooltip ()))
    |> Js.Promise.then_ (fun () ->
      let dialog = require "initial dialog" (tooltip ()) in
      let changes = S.Change_set.Edit {from = 0; to_ = None; insert = Some (String (S.Utf16.of_utf8 "!"))} in
      check "insert before the completion span"
        (Result.is_ok (E.dispatch_specs view [S.Transaction.spec ~changes ()]));
      let after = require "dialog after unrelated edit" (tooltip ()) in
      check "upstream dialog survives an edit before its range"
        (Dom.same_node (Dom.node_of_element dialog) (Dom.node_of_element after));
      check "destroy retention editor" (Result.is_ok (E.destroy view));
      Js.Promise.resolve ()))

let host_contract () =
  let root, _, content, outside, hosted = editor_in_body () in
  let options = List.init 20 (fun i ->
      A.Completion.make ~info:(Text (units "Candidate details"))
        (units (Printf.sprintf "candidate %02d" i))) in
  let source = A.Completion.source (fun _ ->
      Immediate (Some (A.Completion.result ~from:0 options))) in
  let view = E.create ~host:hosted.host
      ~extensions:(S.Extension.group [
        A.View.autocompletion ~config:(A.Config.make ~override:[source] ~interaction_delay:0. ()) ();
        A.Closebrackets.close_brackets ();
        S.Facet.of_ Codemirror_ml_view.Keymap.keymap A.Closebrackets.close_brackets_keymap])
      () in
  hosted.attach view;
  let doc () = S.Utf16.to_utf8 (S.Editor_state.slice_doc (E.state view) ()) in
  E.focus view;
  check "start completion" (A.View.start_completion view);
  wait_for (fun () -> Option.is_some (list_in root))
  |> Js.Promise.then_ (fun () ->
    let list = require "listbox" (list_in root) in
    let id = require "list id" (attr list "id") in
    check "editor refers to the listbox" (attr content "aria-controls" = Some id);
    check "selected option is exposed" (attr content "aria-activedescendant" = Some (id ^ "-0"));
    check "page down handled" (press content "PageDown");
    let selected = require "page index" (A.View.selected_completion_index (E.state view)) in
    check "measured page advances multiple rows" (selected > 1 && selected < 20);
    check "selected row is announced"
      (attr content "aria-activedescendant" = Some (id ^ "-" ^ string_of_int selected));
    check "unrelated transaction accepted" (Result.is_ok (E.dispatch_specs view [S.Transaction.spec ()]));
    let current = require "retained list" (list_in root) in
    check "irrelevant transaction preserves the DOM list"
      (Dom.same_node (Dom.node_of_element list) (Dom.node_of_element current));
    let row = require "mouse target" (Dom.query_selector root ("#" ^ id ^ "-2")) in
    check "row mousedown handled" (mouse_down row);
    check "click applies the row rather than current selection"
      (doc () = "candidate 02");
    check "ordinary beforeinput activates close brackets"
      (text_input content (Host.Utf16.of_js_string "("));
    check "paired text inserted"
      (doc () = "candidate 02()");
    check "host keymap handles paired Backspace" (press content "Backspace");
    check "paired text removed"
      (doc () = "candidate 02");
    check "reopen completion" (A.View.start_completion view);
    wait_for (fun () -> Option.is_some (list_in root)))
  |> Js.Promise.then_ (fun () ->
    Dom.focus outside;
    wait_for (fun () -> Option.is_none (list_in root)))
  |> Js.Promise.then_ (fun () ->
    check "destroy editor" (Result.is_ok (E.destroy view));
    Js.Promise.resolve ())

let lint_contract () =
  let root, _, content, _, hosted = editor_in_body () in
  let view =
    E.create ~host:hosted.host
      ~doc:(S.Change_set.String (S.Utf16.of_utf8 "alpha\nbeta"))
      ~extensions:(S.Extension.group [
        Lint.Editor.lint_gutter ~config:(Lint.Editor.gutter_config ~hover_time:0. ()) ();
        Lint.keymap Lint.lint_keymap]) ()
  in
  hosted.attach view;
  let applied = ref None in
  let action = Lint.{name = "Fix"; button_class = None;
                     apply = (fun _ range -> applied := Some range)} in
  let point = Result.get_ok
      (Lint.create ~severity:Lint.Warning ~message:"point" Lint.{from = 1; to_ = 1}) in
  let marked = Result.get_ok
      (Lint.create ~actions:[action] ~severity:Lint.Error
        ~message:"repair" Lint.{from = 6; to_ = 10}) in
  check "publish lint diagnostics"
    (Result.is_ok (E.dispatch_specs view [Lint.set_diagnostics (E.state view) [point; marked]]));
  let find selector = Dom.query_selector root selector in
  wait_for (fun () -> Option.is_some (find "#cm-lint-gutter-6"))
  |> Js.Promise.then_ (fun () ->
    check "point marker is in the document DOM" (Option.is_some (find ".cm-line .cm-lintPoint-warning"));
    check "range marker is in the document DOM" (Option.is_some (find ".cm-line .cm-lintRange-error"));
    mouse_move (require "gutter marker" (find "#cm-lint-gutter-6"));
    wait_for (fun () -> Option.is_some (find ".cm-tooltip-lint")))
  |> Js.Promise.then_ (fun () ->
    Lint.Editor.hide_hover view;
    check "open lint panel" (Lint.open_lint_panel view);
    let list = require "lint panel list" (find ".cm-panel-lint [role=listbox]") in
    let focused node =
      Option.fold ~none:false ~some:(fun active ->
        Dom.same_node (Dom.node_of_element node) (Dom.node_of_element active))
        (Dom.active_element root)
    in
    check "lint panel list receives focus" (focused list);
    check "ArrowDown navigates diagnostics" (press list "ArrowDown");
    let id = require "panel active diagnostic" (attr list "aria-activedescendant") in
    let selected = require "selected diagnostic" (find ("#" ^ id)) in
    check "panel selection moved to the second diagnostic"
      (String.starts_with ~prefix:"repair" (text_content selected));
    let button = require "lint action" (find ("#" ^ id ^ " button")) in
    check "lint action handles mouse down" (mouse_down button);
    check "lint action receives resolved editor range" (!applied = Some Lint.{from = 6; to_ = 10});
    check "Escape closes the lint panel" (press list "Escape");
    check "closed lint panel returns focus to the content" (focused content);
    check "F8 invokes the installed lint keymap" (press content "F8");
    check "destroy lint editor" (Result.is_ok (E.destroy view));
    Js.Promise.resolve ())

let run () =
  Autocomplete_fixtures.Test_registration.run ();
  pinned_dom () |> Js.Promise.then_ host_contract |> Js.Promise.then_ lint_contract
