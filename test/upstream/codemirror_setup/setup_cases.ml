module Setup = Codemirror_ml_codemirror
module S = Codemirror_ml_state
module V = Codemirror_ml_view
module E = Setup.Editor_view
module A = Codemirror_ml_autocomplete
module C = Codemirror_ml_commands
module F = Codemirror_ml_language.Editor_fold
module H = Codemirror_ml_commands.History
module L = Codemirror_ml_lint.Lint.Editor
module Search = Codemirror_ml_search.Search_view

let check message condition = if not condition then failwith message
let text = S.Utf16.of_utf8
let insert value = S.Change_set.String (text value)
let contents view = S.Editor_state.slice_doc (E.state view) () |> S.Utf16.to_utf8
let create extensions = S.Editor_state.create ~extensions ()

let groups state =
  V.Keymap.binding_groups (S.Editor_state.facet state E.keymap)

let same_bindings = List.equal ( == )
let same_groups = List.equal same_bindings

let basic_bindings =
  List.concat
    [ A.Closebrackets.close_brackets_keymap; C.Command_view.default_keymap;
      Search.search_keymap; C.Command_view.history_keymap; F.fold_keymap;
      A.View.completion_editor_keymap; L.lint_editor_keymap ]

let minimal_bindings =
  C.Command_view.default_keymap @ C.Command_view.history_keymap

let check_keymaps message expected extension =
  check message (same_groups expected (groups (create extension)))

let ordered_keymaps () =
  let base_view view = V.Editor_view.state view in
  let view = E.create () in
  ignore (base_view view);
  check "exported Editor_view uses the production view type" (Result.is_ok (E.destroy view));
  check_keymaps "basic bindings and duplicated completion shortcuts"
    [ A.View.completion_editor_keymap; basic_bindings ] Setup.basic_setup;
  check_keymaps "minimal bindings"
    [ minimal_bindings ] Setup.minimal_setup;
  let extension =
    A.View.autocompletion ~config:(A.Config.make ~default_keymap:false ()) ()
  in
  check_keymaps "explicit basic completion bindings survive disabling its default keymap"
    [ basic_bindings ] (S.Extension.group [ extension; Setup.basic_setup ]);
  List.iter
    (fun platform ->
      check "complete basic keymap compiles on the platform"
        (Result.is_ok (V.Keymap.state_map ~platform (create Setup.basic_setup))))
    [ V.Keymap.Mac; Windows; Linux; Other ]

let repeat_installation () =
  let open S.Extension in
  check_keymaps "repeated basic setup"
    [ A.View.completion_editor_keymap; basic_bindings ]
    (group [ Setup.basic_setup; Setup.basic_setup ]);
  check_keymaps "repeated minimal setup" [ minimal_bindings ]
    (group [ Setup.minimal_setup; Setup.minimal_setup ]);
  check_keymaps "both basic and minimal setup retain distinct keymap contributions"
    [ A.View.completion_editor_keymap; minimal_bindings; basic_bindings ]
    (group [ Setup.minimal_setup; Setup.basic_setup ]);
  check_keymaps "a repeated preset moves its provider to the highest precedence"
    [ A.View.completion_editor_keymap; minimal_bindings; basic_bindings ]
    (group [ Setup.basic_setup; Setup.minimal_setup; S.Precedence.highest Setup.minimal_setup ]);
  let repeated = create (group [ Setup.basic_setup; Setup.basic_setup ]) in
  check "repeating basic setup retains one number gutter"
    (List.length (S.Editor_state.facet repeated V.Editor_gutter.sources) = 2)

let press ?(ctrl = false) key view =
  let event =
    { V.Keymap.key = V.Keymap.key_of_name key;
      modifiers = { V.Keymap.no_modifiers with ctrl };
      base_key = None; shifted_key = None; is_modifier = false }
  in
  (E.handle_keydown view event).handled

let editor_behavior () =
  let verify ~basic extensions =
    let state = create extensions in
    check "multiple selection defaults"
      (S.Editor_state.facet state S.Editor_state.allow_multiple_selections = basic);
    check "active line gutter only in basic"
      (S.Editor_state.facet state V.Editor_gutter.active_line = basic);
    check "selection drawing enabled in both" (V.Draw_selection.enabled state);
    check "only basic installs the completion state"
      (Option.is_some (S.Editor_state.field_opt state A.State.field) = basic);
    check "only basic installs the indentation filter"
      ((S.Editor_state.facet state S.Editor_state.transaction_filter <> []) = basic);
    check "basic gutters are ordered and minimal has no gutters"
      (match S.Editor_state.facet state V.Editor_gutter.sources with
       | [ V.Editor_gutter.Line_numbers; V.Editor_gutter.Text fold ] ->
           basic && fold.class_name = "cm-foldGutter"
       | [] -> not basic
       | _ -> false);
    let view = E.create ~state () in
    let input = V.View_event.(create before_input (text "(")) in
    check "only basic pairs open brackets" (E.handle_event view input = basic);
    check "paired bracket document" (contents view = if basic then "()" else "");
    if basic then (
      check "paired Backspace wins over default Backspace" (press "Backspace" view);
      check "paired Backspace deletes both characters" (contents view = ""));
    let state = E.state view in
    check "insert a history event"
      (Result.is_ok (E.dispatch_specs view [ S.Editor_state.replace_selection state (insert "edit") ]));
    check "history records the edit" (H.undo_depth (E.state view) > 0);
    check "history command is registered" (press ~ctrl:true "z" view);
    check "only basic opens search from its keymap" (press ~ctrl:true "f" view = basic);
    check "search panel state" (Search.search_panel_open (E.state view) = basic);
    check "destroy view" (Result.is_ok (E.destroy view))
  in
  verify ~basic:true Setup.basic_setup;
  verify ~basic:false Setup.minimal_setup

let cases =
  [
    ("The package exports the production view and ordered keymaps", ordered_keymaps);
    ("Repeated setup identities deduplicate and retain precedence", repeat_installation);
    ("Basic and minimal provide different editor defaults", editor_behavior);
  ]

let () =
  List.iter
    (fun (title, run) ->
      try run () with error -> failwith (title ^ ": " ^ Printexc.to_string error))
    cases;
  Printf.printf "%d CodeMirror setup contracts passed\n" (List.length cases)
