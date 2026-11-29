(* Supplemental cases from Search 6.7.3 src/goto-line.ts and View 6.44.2
   src/dialog.ts, exercised through the real Editor_view transaction entry point. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Editor = View.Editor_view
module Panel = View.Panel_ui
module Goto_line = Codemirror_ml_search.Goto_line

let check reason condition = if not condition then failwith reason
let ok = function Ok () -> () | Error _ -> failwith "Editor_view update failed"
let text = State.Utf16.of_utf8
let insert text = State.Change_set.String (State.Utf16.of_utf8 text)
let panel_id = "cm-goto-line"
let cursor = State.Editor_selection.single
let initial = State.Editor_selection.single ~head:15 1

type focus = Outside | Editor | Panel of string

type harness = {
  view : Editor.t;
  panels : Panel.t list ref;
  focus : focus ref;
  update_focus : focus ref;
  transactions : State.Transaction.t list ref;
  flush : unit -> unit;
}

let create () =
  let panels = ref [] and transactions = ref [] in
  let focus = ref Outside and update_focus = ref Outside in
  let pending = Queue.create () in
  let host =
    {
      View.View_host.inert with
      sync_panels = (fun next -> panels := next);
      defer = (fun callback -> Queue.add callback pending);
      has_focus = (fun () -> !focus = Editor);
      focus = (fun () -> focus := Editor);
      panel_has_focus =
        (fun ~field id ->
          id = panel_id
          && match !focus with
             | Panel name -> field = None || field = Some name
             | _ -> false);
      focus_panel =
        (fun id { field; select } ->
          check "select the goto-line input" (id = panel_id && field = "line" && select);
          check "focus an already mounted panel" (List.length !panels = 1);
          focus := Panel field);
    }
  in
  let view =
    Editor.create ~host ~doc:(insert "ab\n😀Z\nabcde\n12345\nxy\nlast")
      ~selection:initial
      ~extensions:(State.Facet.of_ Editor.update_listener (fun _ -> update_focus := !focus))
      ~dispatch_transactions:(fun next view ->
        transactions := List.rev_append next !transactions;
        Editor.update view next)
      ()
  in
  let flush () =
    while not (Queue.is_empty pending) do
      Queue.take pending ()
    done
  in
  { view; panels; focus; update_focus; transactions; flush }

let open_panel harness =
  let mounting = !(harness.panels) = [] in
  check "goto-line handles opening" (Goto_line.goto_line harness.view);
  match !(harness.panels) with
  | [ panel ] ->
      check "goto-line is focused below the editor"
        (panel.id = panel_id && not panel.top && !(harness.focus) = Panel "line");
      if mounting then
        check "the input is focused before editor update listeners"
          (!(harness.update_focus) = Panel "line");
      panel
  | _ -> failwith "expected one mounted goto-line panel"

let key field name =
  Panel.Key
    ( Some field,
      {
        View.Keymap.key = View.Keymap.key_of_name name;
        modifiers = View.Keymap.no_modifiers;
        base_key = None;
        shifted_key = None;
        is_modifier = false;
      } )

let value panel value =
  check "line input handled" (panel.Panel.on_event (Text_changed ("line", value)))

let closing harness panel event expected =
  let previous_transactions = !(harness.transactions) in
  let previous_selection = State.Editor_state.selection (Editor.state harness.view) in
  let inside =
    match !(harness.focus) with Panel _ -> true | _ -> false
  in
  check "dialog event handled" (panel.Panel.on_event event);
  check "focus restored synchronously only from inside the dialog"
    (!(harness.focus) = if inside then Editor else Outside);
  check "panel and transactions are unchanged before deferred close"
    (List.length !(harness.panels) = 1 && !(harness.transactions) == previous_transactions);
  harness.flush ();
  check "dialog has closed" (!(harness.panels) = []);
  (match !(harness.transactions) with
  | result :: auto_close :: rest ->
      check "automatic close precedes the dialog result"
        (rest == previous_transactions
         && List.length (State.Transaction.effects auto_close) = 1
         && State.Transaction.selection auto_close = None);
      let result_effects = State.Transaction.effects result in
      let target = List.find_map (State.State_effect.get View.Scroll_target.effect_key) result_effects in
      (match (expected, target) with
      | None, None ->
          check "closing sends no selection or scrolling intent"
            (State.Transaction.selection result = None && List.length result_effects = 1)
      | Some pos, Some target ->
          check "navigation combines the selection and centered scroll with the close effect"
            (List.length result_effects = 2 && target.y = Center
             && State.Selection_range.head target.range = pos
             && State.Transaction.selection result = Some (cursor pos))
      | _ -> failwith "unexpected goto-line scroll target")
  | _ -> failwith "expected automatic close and result transactions");
  let expected_selection = Option.fold ~none:previous_selection ~some:cursor expected in
  check "editor selection matches the dialog result"
    (State.Editor_selection.equal expected_selection
       (State.Editor_state.selection (Editor.state harness.view)) ())

let verify_values () =
  let huge = String.make 400 '9' in
  let rows =
    [
      ("2", Some 3); ("+1", Some 19); ("-2", Some 3);
      ("25%", Some 3); ("+25%", Some 22); ("-25%", Some 7);
      ("2:1", Some 4); ("2:4", Some 6); ("2:1%", Some 1);
      ("", Some 13); ("+", Some 13); ("-%", Some 13); (":3", Some 16);
      ("-:3%", Some 16); ("0002:01", Some 4); ("0:90", Some 2);
      (huge ^ ":" ^ huge, Some 26); ("-" ^ huge ^ "%", Some 0);
      ("2%:1", None); ("2:", None); (" 2", None); ("2\n", None);
      ("2.5", None); ("٢", None);
    ]
  in
  List.iter
    (fun (input, expected) ->
      let harness = create () in
      let panel = open_panel harness in
      (try
         value panel (text input);
         closing harness panel Submit expected
       with Failure reason -> failwith (Printf.sprintf "%S: %s" input reason));
      ok (Editor.destroy harness.view))
    rows

let verify_captured_document_and_focus () =
  let harness = create () in
  let panel = open_panel harness in
  let input panel =
    List.find_map
      (function Panel.Text { name = "line"; value; _ } -> Some value | _ -> None)
      panel.Panel.controls
    |> Option.get
  in
  check "the default line uses the selection head" (State.Utf16.equal (input panel) (text "4"));
  check "the initial open appends one configuration effect"
    (match !(harness.transactions) with
     | [ opened ] -> List.length (State.Transaction.effects opened) = 1
     | _ -> false);
  value panel (text "+25%");
  let before = !(harness.transactions) in
  harness.focus := Outside;
  ignore (open_panel harness);
  check "reopen only selects the existing field" (!(harness.transactions) == before);
  ok
    (Editor.dispatch_specs harness.view
       [
         State.Transaction.spec ~selection:(cursor 0)
           ~changes:(State.Change_set.Edit { from = 0; to_ = None; insert = Some (insert "zz\n") })
           ();
       ]);
  let panel = List.hd !(harness.panels) in
  check "a transaction retains the input edit" (State.Utf16.equal (input panel) (text "+25%"));
  closing harness panel (key "line" "Enter") (Some 22);
  let panel = open_panel harness in
  check "a new dialog initializes against the new document" (State.Utf16.equal (input panel) (text "6"));
  value panel (State.Utf16.of_code_units [| 0xd800 |]);
  closing harness panel (key "line" "Escape") None;
  let panel = open_panel harness in
  check "the close icon is outside the form key handler"
    (not (panel.on_event (key "close" "Escape")));
  harness.focus := Outside;
  closing harness panel (Click "close") None;
  ok (Editor.destroy harness.view)

let () =
  verify_values ();
  verify_captured_document_and_focus ()
