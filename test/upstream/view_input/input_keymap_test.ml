(* Display-free cases derived from CodeMirror View keymap.ts at
   8a90c7f7cd110aab365568221c37a3faa12794b8 and CodeMirror Commands
   commands.ts at 2d2511920a7201ba65e3a9d86e5bd941aef8dc25. *)

open Codemirror_ml_view
open Keymap

let shortcut_name name =
  match parse_shortcut name with
  | Ok shortcut -> shortcut
  | Error _ -> failwith ("Could not parse " ^ name)

let compiled ?(platform = Linux) bindings =
  match compile ~platform bindings with
  | Ok map -> map
  | Error (Prefix_conflict name) ->
      failwith ("Unexpected prefix conflict: " ^ name)

let key_event ?(modifiers = no_modifiers) ?base ?shifted ?(is_modifier = false)
    name =
  {
    key = key_of_name name;
    modifiers;
    base_key = Option.map key_of_name base;
    shifted_key = Option.map key_of_name shifted;
    is_modifier;
  }

let probe ?context ?editor ?scope ?(now_ms = 0.) ?(handled = []) map event =
  let context = Option.value ~default:(create_context ()) context in
  let editor = Option.value ~default:(create_editor_id ()) editor in
  let calls = ref [] in
  let run command event_seen =
    assert (event_seen = event);
    calls := command :: !calls;
    if List.mem command handled then Handled else Pass
  in
  let result = dispatch map context ~now_ms ~editor ?scope event ~run in
  (List.rev !calls, result.prevent_default, result.stop_propagation)

let test_platform_and_grammar () =
  let keys =
    [
      binding ~key:(shortcut_name "Mod-k") ~mac:(shortcut_name "m-j")
        ~windows:(shortcut_name "control--")
        ~run:"platform" ();
      binding ~linux:(shortcut_name "C-aLt-Space") ~run:"linux-only" ();
      binding ~key:(shortcut_name "Space") ~shift:"shift-space" ();
      binding ~key:(shortcut_name "S-Escape") ~run:"shift-escape" ();
      binding ~key:(shortcut_name " ") ~run:"literal-space" ();
      binding
        ~key:(shortcut (stroke ~modifiers:[ Mod ] (key_of_name "t")) [])
        ~run:"typed" ();
    ]
  in
  let ctrl = { no_modifiers with ctrl = true } in
  let meta = { no_modifiers with meta = true } in
  let shift = { no_modifiers with shift = true } in
  List.iter
    (fun (platform, event, expected) ->
      assert (probe (compiled ~platform keys) event = (expected, false, false)))
    [
      (Mac, key_event ~modifiers:meta "j", [ "platform" ]);
      (Mac, key_event ~modifiers:meta "k", []);
      (Windows, key_event ~modifiers:ctrl "-", [ "platform" ]);
      (Linux, key_event ~modifiers:ctrl "k", [ "platform" ]);
      (Other, key_event ~modifiers:ctrl "k", [ "platform" ]);
      (Mac, key_event ~modifiers:meta "t", [ "typed" ]);
      (Linux, key_event ~modifiers:ctrl "t", [ "typed" ]);
      ( Linux,
        key_event ~modifiers:{ ctrl with alt = true } " ",
        [ "linux-only" ] );
      (Mac, key_event ~modifiers:{ ctrl with alt = true } " ", []);
      (Linux, key_event ~modifiers:shift " ", [ "shift-space" ]);
      (Linux, key_event ~modifiers:shift "Escape", [ "shift-escape" ]);
      (Linux, key_event " ", [ "literal-space" ]);
    ];
  assert (parse_shortcut "" = Error Empty_shortcut);
  assert (parse_shortcut "a  b" = Error Empty_key);
  assert (parse_shortcut "Hyper-k" = Error (Unknown_modifier "Hyper"))

let test_precedence_and_cancellation () =
  let map =
    compiled
      [
        binding ~any:"early" ();
        binding ~key:(shortcut_name "x") ~run:"declines" ~stop_propagation:true
          ();
        binding ~any:"middle" ();
        binding ~key:(shortcut_name "x") ~run:"wins" ();
        binding ~any:"late" ();
        binding ~key:(shortcut_name "x") ~run:"declines" ~prevent_default:true
          ();
        binding ~key:(shortcut_name "y") ~run:"declines" ~stop_propagation:true
          ();
        binding ~key:(shortcut_name "z") ~prevent_default:true ();
        binding ~key:(shortcut_name "z") ~run:"panel"
          ~scopes:[ "search"; "lint" ] ();
      ]
  in
  assert (
    probe ~handled:[ "wins" ] map (key_event "x")
    = ([ "early"; "declines"; "middle"; "wins" ], true, true));
  assert (
    probe map (key_event "x")
    = ( [ "early"; "declines"; "middle"; "wins"; "late"; "middle"; "late" ],
        true,
        true ));
  assert (
    probe map (key_event "y")
    = ([ "early"; "middle"; "late"; "declines" ], false, false));
  assert (
    probe ~handled:[ "declines" ] map (key_event "y")
    = ([ "early"; "middle"; "late"; "declines" ], true, true));
  assert (
    probe map (key_event "z") = ([ "early"; "middle"; "late" ], true, false));
  let forced =
    dispatch map (create_context ()) ~now_ms:0. ~editor:(create_editor_id ())
      (key_event "z") ~run:(fun _ _ -> Pass)
  in
  assert (forced.prevent_default && not forced.handled);
  List.iter
    (fun scope ->
      assert (
        probe ~scope ~handled:[ "panel" ] map (key_event "z")
        = ([ "panel" ], true, false)))
    [ "search"; "lint" ];
  assert (probe ~scope:"other" map (key_event "x") = ([], false, false))

let test_character_fallbacks () =
  (* Ordinary OCaml strings contain UTF-8 bytes on both backends. *)
  let unicode_key = "\240\159\152\128" in
  let surrogate_key = "\237\160\128" in
  let map =
    compiled
      [
        binding ~any:"same" ();
        binding ~key:(shortcut_name ("Ctrl-" ^ unicode_key)) ~run:"same" ();
        binding ~key:(shortcut_name "Shift-Ctrl-x") ~run:"same" ();
        binding ~any:"same" ();
        binding ~key:(shortcut_name "Shift-Ctrl-x") ~run:"base" ();
        binding ~key:(shortcut_name "Ctrl-X") ~run:"shifted-layout" ();
        binding
          ~key:(shortcut_name ("Shift-Ctrl-" ^ unicode_key))
          ~run:"shifted-produced" ();
        binding ~key:(shortcut_name surrogate_key) ~run:"surrogate" ();
      ]
  in
  let modifiers = { no_modifiers with ctrl = true; shift = true } in
  assert (
    probe
      ~handled:[ "shifted-layout"; "shifted-produced" ]
      map
      (key_event ~modifiers ~base:"x" ~shifted:"X" unicode_key)
    = ( [ "same"; "same"; "same"; "same"; "base"; "same"; "shifted-layout" ],
        true,
        false ));
  assert (
    probe ~handled:[ "shifted-produced" ] map
      (key_event ~modifiers ~base:unicode_key unicode_key)
    = ([ "same"; "same"; "same"; "same"; "shifted-produced" ], true, false));
  assert (
    probe ~handled:[ "surrogate" ] map
      (key_event ~modifiers:{ no_modifiers with shift = true } surrogate_key)
    = ([ "same"; "same"; "surrogate" ], true, false))

let test_altgr_and_option () =
  let bindings =
    [
      binding ~key:(shortcut_name "Ctrl-Alt-q") ~run:"ctrl-alt-base" ();
      binding ~key:(shortcut_name "Alt-q") ~run:"alt-base" ();
      binding ~key:(shortcut_name "Alt-Shift-@") ~run:"shift-produced" ();
      binding ~key:(shortcut_name "Ctrl-Alt-Shift-@") ~run:"shift-produced" ();
      binding ~key:(shortcut_name "Meta-Alt-q") ~run:"meta-alt-base" ();
    ]
  in
  let probe platform modifiers =
    probe
      ~handled:
        [ "ctrl-alt-base"; "alt-base"; "meta-alt-base"; "shift-produced" ]
      (compiled ~platform bindings)
      (key_event ~modifiers ~base:"q" "@")
  in
  let alt = { no_modifiers with alt = true } in
  let ctrl_alt = { alt with ctrl = true } in
  assert (probe Linux ctrl_alt = ([ "ctrl-alt-base" ], true, false));
  assert (probe Windows ctrl_alt = ([], false, false));
  assert (
    probe Windows { ctrl_alt with shift = true }
    = ([ "shift-produced" ], true, false));
  assert (probe Linux alt = ([ "alt-base" ], true, false));
  assert (probe Mac alt = ([], false, false));
  assert (
    probe Mac { alt with shift = true } = ([ "shift-produced" ], true, false));
  assert (probe Mac { alt with meta = true } = ([ "meta-alt-base" ], true, false))

let test_chords () =
  let map =
    compiled
      [
        binding ~any:"early" ();
        binding ~key:(shortcut_name "a b c") ~run:"complete" ();
        binding ~key:(shortcut_name "Ctrl-k b c") ~shift:"shifted" ();
        binding ~key:(shortcut_name "a Space") ~run:"space" ();
        binding ~key:(shortcut_name "c") ~run:"single" ();
        binding ~any:"late" ();
      ]
  in
  let editor = create_editor_id () and other = create_editor_id () in
  let context = create_context () in
  (* This origin exceeds JavaScript's signed 32-bit integer range. *)
  let origin = 1_795_965_600_000. in
  let press ?(editor = editor) ?scope ?modifiers ?base ?is_modifier elapsed key
      =
    probe ~context ~editor ?scope ~now_ms:(origin +. elapsed)
      ~handled:[ "complete"; "shifted"; "single"; "space" ]
      map
      (key_event ?modifiers ?base ?is_modifier key)
  in
  assert (press 0. "a" = ([], true, false));
  assert (press ~editor:other 1. "b" = ([ "early"; "late" ], false, false));
  assert (press ~scope:"panel" 2. "b" = ([], false, false));
  assert (
    press ~is_modifier:true 3. "CapsLock" = ([ "early"; "late" ], false, false));
  assert (press 3_999. "b" = ([], true, false));
  assert (press 7_998. "c" = ([ "early"; "complete" ], true, false));
  assert (press 8_000. "a" = ([], true, false));
  (* An unrelated scope cannot consume the chord. An unknown continuation can. *)
  assert (press ~scope:"panel" 8_001. "q" = ([], false, false));
  assert (press 8_002. "q" = ([ "early"; "late" ], true, false));
  assert (press 8_003. "c" = ([ "early"; "single" ], true, false));
  assert (press 12_000. "a" = ([], true, false));
  assert (press 16_000. "b" = ([ "early"; "late" ], false, false));
  assert (press 16_001. "a" = ([], true, false));
  assert (press ~editor:other 16_002. "a" = ([], true, false));
  assert (press 16_003. "b" = ([ "early"; "late" ], false, false));
  assert (press ~editor:other 16_004. " " = ([ "early"; "space" ], true, false));
  assert (
    press ~modifiers:{ no_modifiers with shift = true } 16_005. "A"
    = ([ "early"; "late" ], false, false));
  assert (
    press
      ~modifiers:{ no_modifiers with ctrl = true; shift = true }
      ~base:"k" 16_006. "K"
    = ([], true, false));
  assert (press 16_007. "b" = ([], true, false));
  assert (press 16_008. "c" = ([ "early"; "shifted" ], true, false))

let test_prefix_conflict () =
  let single = binding ~key:(shortcut_name "c-k") ~scopes:[ "one" ] () in
  let chord = binding ~key:(shortcut_name "Ctrl-k x") ~scopes:[ "two" ] () in
  let check bindings =
    assert (compile ~platform:Linux bindings = Error (Prefix_conflict "Ctrl-k"))
  in
  check [ single; chord ];
  check [ chord; single ]

let resolved_state_map platform state =
  match state_map ~platform state with
  | Ok map -> map
  | Error (Prefix_conflict name) ->
      failwith ("Unexpected state keymap prefix conflict: " ^ name)

let test_state_dispatch () =
  let open Codemirror_ml_state in
  let live = ref (Editor_state.create ()) in
  let transactions = ref [] in
  let saw_catch_all = ref false in
  let pressed = key_event ~modifiers:{ no_modifiers with ctrl = true } "a" in
  let insert_tab =
    state_command (fun ~state ~dispatch ->
        (* Upstream insertTab with empty ranges, followed by a deliberate
           fall-through to exercise keymap dispatch after a transaction. *)
        let tab = Change_set.String (Utf16.of_utf8 "\t") in
        let transaction =
          Editor_state.update state
            [
              Editor_state.replace_selection state tab;
              Transaction.spec ~scroll_into_view:true ~user_event:"input" ();
            ]
        in
        dispatch transaction;
        assert (List.hd !transactions == transaction);
        assert (Utf16.to_utf8 (Editor_state.slice_doc !live ()) = "a\t😀\tb!");
        false)
  in
  let any ~state ~dispatch:_ event =
    assert (not !saw_catch_all);
    assert (event == pressed);
    assert (state == !live);
    assert (Utf16.to_utf8 (Editor_state.slice_doc state ()) = "a\t😀\tb!");
    saw_catch_all := true;
    Pass
  in
  let select_all =
    state_command (fun ~state ~dispatch ->
        (* Upstream standardKeymap's Mod-a -> selectAll. *)
        assert !saw_catch_all;
        let head = Text.length (Editor_state.doc state) in
        dispatch
          (Editor_state.update state
             [
               Transaction.spec
                 ~selection:(Editor_selection.single ~head 0)
                 ~user_event:"select" ();
             ]);
        true)
  in
  let key = shortcut_name "Mod-a" in
  let initial =
    Editor_state.create
      ~doc:(Change_set.String (Utf16.of_utf8 "a😀b"))
      ~selection:
        (Editor_selection.create ~main_index:1
           [ Selection_range.cursor 1; Selection_range.cursor 3 ])
      ~extensions:
        (Extension.group
           [
             Facet.of_ Editor_state.allow_multiple_selections true;
             Facet.of_ keymap
               [ state_binding ~key ~run:select_all ~stop_propagation:true () ];
             Precedence.high
               (Facet.of_ keymap
                  [
                    state_binding ~key ~run:insert_tab ();
                    state_binding ~key ~run:insert_tab ();
                    state_binding ~any ();
                  ]);
           ])
      ()
  in
  live := initial;
  let dispatch_transaction transaction =
    assert (Transaction.start_state transaction == !live);
    transactions := transaction :: !transactions;
    live := Transaction.state transaction;
    if Transaction.doc_changed transaction then
      (* A host can bring the editor up to a more recent state while applying
         a command's transaction. Fallbacks must read that state. *)
      let changes =
        Change_set.Edit
          {
            from = Text.length (Editor_state.doc !live);
            to_ = None;
            insert = Some (Change_set.String (Utf16.of_utf8 "!"));
          }
      in
      live :=
        Transaction.state
          (Editor_state.update !live [ Transaction.spec ~changes () ])
  in
  let result =
    dispatch_state
      (resolved_state_map Linux !live)
      (create_context ()) ~now_ms:0. ~editor:(create_editor_id ()) pressed
      ~state:(fun () -> !live)
      ~dispatch_transaction
  in
  assert (result.handled && result.prevent_default && result.stop_propagation);
  match List.rev !transactions with
  | [ tab; select ] ->
      assert (Transaction.start_state tab == initial);
      assert (Transaction.is_user_event tab "input");
      assert (Transaction.scroll_into_view tab);
      let cursors = Editor_selection.ranges (Transaction.new_selection tab) in
      assert (List.map Selection_range.head cursors = [ 2; 5 ]);
      assert (Editor_selection.main_index (Transaction.new_selection tab) = 1);
      assert (Transaction.is_user_event select "select");
      assert (not (Transaction.doc_changed select));
      assert (Transaction.state select == !live);
      let main = Editor_selection.main (Editor_state.selection !live) in
      assert (Selection_range.anchor main = 0 && Selection_range.head main = 7)
  | _ -> failwith "Expected one tab transaction followed by one selection"

let test_state_keymap_reconfiguration () =
  let open Codemirror_ml_state in
  let compartment = Compartment.create () in
  let chord = shortcut_name "Mod-k x" in
  let original = [ state_binding ~key:chord () ] in
  let initial =
    Editor_state.create
      ~doc:(Change_set.String (Utf16.of_utf8 "😀"))
      ~extensions:(Compartment.of_ compartment (Facet.of_ keymap original))
      ()
  in
  let initial_map = resolved_state_map Linux initial in
  let mac_map = resolved_state_map Mac initial in
  assert (initial_map != mac_map);
  let reconfigure state bindings =
    let effects =
      [ Compartment.reconfigure compartment (Facet.of_ keymap bindings) ]
    in
    Transaction.state
      (Editor_state.update state [ Transaction.spec ~effects () ])
  in
  let same = reconfigure initial original in
  assert (resolved_state_map Linux same == initial_map);
  assert (resolved_state_map Mac same == mac_map);
  let context = create_context () and editor = create_editor_id () in
  let live = ref same in
  let press now_ms key =
    dispatch_state
      (resolved_state_map Linux !live)
      context ~now_ms ~editor key
      ~state:(fun () -> !live)
      ~dispatch_transaction:(fun transaction ->
        live := Transaction.state transaction)
  in
  let prefix =
    press 0. (key_event ~modifiers:{ no_modifiers with ctrl = true } "k")
  in
  assert (prefix.handled && prefix.prevent_default);
  let cursor_doc_end =
    state_command (fun ~state ~dispatch ->
        let selection =
          Editor_selection.single (Text.length (Editor_state.doc state))
        in
        dispatch
          (Editor_state.update state
             [
               Transaction.spec ~selection ~scroll_into_view:true
                 ~user_event:"select" ();
             ]);
        true)
  in
  live :=
    reconfigure same
      [
        (* Allocate a separate terminal first so the chord's trie node changes. *)
        state_binding ~key:(shortcut_name "a") ();
        state_binding ~key:chord ~run:cursor_doc_end ();
      ];
  assert (resolved_state_map Linux !live != initial_map);
  let result = press 1. (key_event "x") in
  assert (
    result.handled && result.prevent_default && not result.stop_propagation);
  let main = Editor_selection.main (Editor_state.selection !live) in
  assert (Selection_range.anchor main = 2 && Selection_range.head main = 2)

let () =
  test_platform_and_grammar ();
  test_precedence_and_cancellation ();
  test_character_fallbacks ();
  test_altgr_and_option ();
  test_chords ();
  test_prefix_conflict ();
  test_state_dispatch ();
  test_state_keymap_reconfiguration ()
