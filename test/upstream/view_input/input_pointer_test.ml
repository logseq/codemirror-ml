open Codemirror_ml_view
open Pointer
module State = Codemirror_ml_state
module Selection = State.Editor_selection
module Range = State.Selection_range
module Editor = State.Editor_state
module Transaction = State.Transaction

(* Selection cases adapted from CodeMirror state test/test-selection.ts at
   651084c8a322b3a19b2bb3e00eee7d4a61d641af (MIT, Marijn Haverbeke and
   contributors). Gesture cases are derived from view src/input.ts at
   8a90c7f7cd110aab365568221c37a3faa12794b8. *)

let check message condition = if not condition then failwith message
let point x y = { x; y }

let layout =
  {
    hit_test =
      (fun at -> Some { offset = max 0 (int_of_float at.x); assoc = Before });
    line_bounds = (fun _ -> None);
    scroll_bounds = None;
  }

let make_state ?(doc = String.make 100 'x') ?selection ?(extensions = []) () =
  Editor.create
    ~doc:(State.Change_set.String (State.Utf16.of_utf8 doc))
    ?selection
    ~extensions:(State.Extension.group extensions)
    ()

let context =
  {
    state = make_state ();
    focused = true;
    platform = Other;
    layout;
    adjust_selection = Fun.id;
  }

let down ?(time_ms = 5000.) ?(button = Primary) ?(click = Single)
    ?(shift = false) ?(meta = false) ?(ctrl = false) ?(inside = false)
    ?adds_range_override at =
  Mouse_down
    {
      at;
      time_ms;
      button;
      click;
      modifiers = { shift; meta; ctrl };
      inside_primary_selection = Some inside;
      adds_range_override;
    }

let move ?(held = true) at = Mouse_move { at; any_button_down = held }

let transaction (effects : effects) =
  match effects.transaction with
  | Some tr -> tr
  | None -> failwith "expected a selection transaction"

let changed effects = Transaction.new_selection (transaction effects)
let editor_after effects = Transaction.state (transaction effects)

let expect_range message ~anchor ~head ~assoc ~undirectional result =
  check message
    (Range.anchor result = anchor
    && Range.head result = head
    && Range.assoc result = assoc
    && Range.is_undirectional result = undirectional)

let range anchor head = Range.range ~anchor head
let selection = Selection.create
let main = Selection.main

let endpoints selection =
  List.map
    (fun range -> (Range.anchor range, Range.head range))
    (Selection.ranges selection)

let test_upstream_selection_normalization () =
  let cases =
    [
      ( "primary range remains directed",
        1,
        [ (0, 1); (3, 2); (4, 5) ],
        [ (0, 1); (3, 2); (4, 5) ],
        1 );
      ( "normalization sorts and merges overlaps",
        0,
        [ (10, 12); (6, 7); (4, 5); (3, 4); (0, 6); (7, 8); (9, 13); (13, 14) ],
        [ (0, 6); (6, 7); (7, 8); (9, 13); (13, 14) ],
        3 );
      ( "normalization merges adjacent point ranges",
        0,
        [ (10, 12); (12, 12); (12, 12); (10, 10); (8, 10) ],
        [ (8, 10); (10, 12) ],
        1 );
      ( "the last range sets merged direction",
        0,
        [ (0, 2); (10, 1) ],
        [ (10, 0) ],
        0 );
    ]
  in
  List.iter
    (fun (message, main_index, input, expected, expected_main) ->
      let result =
        selection ~main_index (List.map (fun (a, b) -> range a b) input)
      in
      check message
        (endpoints result = expected
        && Selection.main_index result = expected_main))
    cases

let test_single_click () =
  let state, effects = step context initial (down (point 7. 0.)) in
  check "single click starts a gesture and consumes mouse down"
    (gesture_active state && effects.prevent_default);
  expect_range "single click preserves the hit association" ~anchor:7 ~head:7
    ~assoc:(-1) ~undirectional:false
    (main (changed effects));
  let current = { context with state = editor_after effects } in
  let state, same_click = step current initial (down (point 7. 0.)) in
  check "focused equal selection is not redispatched"
    (same_click.transaction = None);
  let _, up = step current state Mouse_up in
  check "regular mouse up consumes the event without updating selection"
    (up.prevent_default && up.transaction = None);
  let after_hit _ = Some { offset = 7; assoc = After } in
  let use_after =
    { current with layout = { layout with hit_test = after_hit } }
  in
  let _, different_affinity = step use_after initial (down (point 7. 0.)) in
  expect_range "a cursor association change is observable while selecting"
    ~anchor:7 ~head:7 ~assoc:1 ~undirectional:false
    (main (changed different_affinity));
  let _, from_blur =
    step { current with focused = false } initial (down (point 7. 0.))
  in
  check "clicking from blur focuses without scroll and forces a transaction"
    (from_blur.focus_without_scroll
    && Selection.equal (changed from_blur)
         (Editor.selection current.state)
         ~include_assoc:true ());
  let tr = transaction effects in
  check "pointer dispatch is a selection-only transaction without scroll"
    (Transaction.start_state tr == context.state
    && Option.is_some (Transaction.selection tr)
    && (not (Transaction.doc_changed tr))
    && (not (Transaction.scroll_into_view tr))
    && Transaction.annotation tr Transaction.user_event = Some "select.pointer"
    && Transaction.is_user_event tr "select");
  let filter tr =
    if Transaction.is_user_event tr "select.pointer" then
      Editor.Specs [ Transaction.spec ~selection:(Selection.single 9) () ]
    else Editor.Transaction tr
  in
  let extensions = [ State.Facet.of_ Editor.transaction_filter filter ] in
  let filtered = { context with state = make_state ~extensions () } in
  let _, effects = step filtered initial (down (point 7. 0.)) in
  check "pointer dispatch uses the editor's transaction filters"
    (endpoints (Editor.selection (editor_after effects)) = [ (9, 9) ])

let test_click_groups_and_drag_direction () =
  let hit_test at =
    Some
      {
        offset = int_of_float at.x;
        assoc = (if at.y > 0. then After else Before);
      }
  in
  let ctx =
    {
      context with
      state = make_state ~doc:" abc.!?;z" ();
      layout = { layout with hit_test };
    }
  in
  let _, before = step ctx initial (down ~click:Double (point 4. 0.)) in
  let state, after = step ctx initial (down ~click:Double (point 4. 1.)) in
  expect_range "double click uses the preceding group at a boundary" ~anchor:1
    ~head:4 ~assoc:0 ~undirectional:true
    (main (changed before));
  expect_range "double click uses the following punctuation at a boundary"
    ~anchor:4 ~head:8 ~assoc:0 ~undirectional:true
    (main (changed after));
  let ctx_after = { ctx with state = editor_after after } in
  let _, backwards = step ctx_after state (move (point 2. 0.)) in
  expect_range "backward double drag joins groups with a reversed range"
    ~anchor:8 ~head:1 ~assoc:1 ~undirectional:false
    (main (changed backwards));
  let state, _ = step ctx initial (down ~click:Double (point 2. 0.)) in
  let _, forwards = step ctx state (move (point 6. 0.)) in
  expect_range "forward double drag joins groups with a forward range" ~anchor:1
    ~head:8 ~assoc:(-1) ~undirectional:false
    (main (changed forwards));
  let unicode = { ctx with state = make_state ~doc:"a💡!  z" () } in
  let _, punctuation =
    step unicode initial (down ~click:Double (point 3. 0.))
  in
  expect_range
    "double click groups an astral symbol without splitting its UTF-16 pair"
    ~anchor:1 ~head:4 ~assoc:0 ~undirectional:true
    (main (changed punctuation));
  let _, spaces = step unicode initial (down ~click:Double (point 4. 1.)) in
  expect_range "hit affinity chooses the whitespace run next to a symbol"
    ~anchor:4 ~head:6 ~assoc:0 ~undirectional:true
    (main (changed spaces))

let test_visual_line_selection () =
  let line_bounds (hit : hit) =
    let span from_ to_ = { from_; to_ } in
    if hit.offset < 5 then
      Some { logical = span 0 12; visual = Some (span 0 5); has_break = true }
    else if hit.offset < 13 then
      Some { logical = span 0 12; visual = Some (span 5 12); has_break = true }
    else None
  in
  let ctx =
    {
      context with
      state = make_state ~doc:"abcdefghijkl\nabcde" ();
      layout = { layout with line_bounds };
    }
  in
  let check_click message at anchor head =
    let _, effects = step ctx initial (down ~click:Line (point at 0.)) in
    expect_range message ~anchor ~head ~assoc:0 ~undirectional:true
      (main (changed effects))
  in
  check_click "a wrapped line fragment excludes the logical newline" 3. 0 5;
  check_click "the last wrapped fragment includes the logical newline" 9. 5 13;
  check_click "logical fallback at EOF ends at the document boundary" 15. 13 18

let test_extension_and_multiselect () =
  let secondary = Range.cursor ~bidi_level:3 ~goal_column:12 20 in
  let base = selection [ range 3 5; secondary ] in
  let extensions = [ State.Facet.of_ Editor.allow_multiple_selections true ] in
  let ctx =
    { context with state = make_state ~selection:base ~extensions () }
  in
  let state, extension =
    step ctx initial (down ~shift:true ~ctrl:true (point 9. 0.))
  in
  let extended = changed extension in
  check "shift takes priority and preserves the other range and its metadata"
    (endpoints extended = [ (3, 9); (20, 20) ]
    && Selection.main_index extended = 0
    && Range.bidi_level (List.nth (Selection.ranges extended) 1) = Some 3
    && Range.goal_column (List.nth (Selection.ranges extended) 1) = Some 12);
  let _, reverse =
    step { ctx with state = editor_after extension } state (move (point 2. 0.))
  in
  expect_range "shift drag keeps the original anchor after crossing it"
    ~anchor:3 ~head:2 ~assoc:(-1) ~undirectional:false
    (main (changed reverse));
  let _, added = step ctx initial (down ~ctrl:true (point 12. 0.)) in
  check "ctrl on non-Mac adds a sorted range and makes it main"
    (endpoints (changed added) = [ (3, 5); (12, 12); (20, 20) ]
    && Selection.main_index (changed added) = 1);
  let mac = { ctx with platform = Mac } in
  let _, ctrl = step mac initial (down ~ctrl:true (point 12. 0.)) in
  let _, meta = step mac initial (down ~meta:true (point 12. 0.)) in
  check "Mac uses meta instead of ctrl"
    (endpoints (changed ctrl) = [ (12, 12) ]
    && Selection.equal (changed meta) (changed added) ());
  let _, forced =
    step mac initial (down ~adds_range_override:true (point 12. 0.))
  in
  let _, blocked =
    step
      { mac with state = make_state ~selection:(Selection.as_single base) () }
      initial
      (down ~adds_range_override:true (point 12. 0.))
  in
  check "the resolved override still requires the multiple-selection facet"
    (Selection.equal (changed forced) (changed added) ()
    && Selection.equal (changed blocked) (changed ctrl) ());
  let _, removed_primary = step ctx initial (down ~ctrl:true (point 5. 0.)) in
  check "a modifier click removes a range at its inclusive boundary"
    (endpoints (changed removed_primary) = [ (20, 20) ]
    && Selection.main_index (changed removed_primary) = 0);
  let base = selection ~main_index:2 [ range 3 5; range 12 12; secondary ] in
  let _, removed_other =
    step
      { ctx with state = make_state ~selection:base ~extensions () }
      initial
      (down ~ctrl:true (point 12. 0.))
  in
  check "removing a range before the primary preserves its identity"
    (endpoints (changed removed_other) = [ (3, 5); (20, 20) ]
    && Selection.main_index (changed removed_other) = 1)

let test_drag_arbitration_and_cancel () =
  let ctx =
    {
      context with
      state = make_state ~selection:(Selection.single ~head:20 5) ();
    }
  in
  let state, pending = step ctx initial (down ~inside:true (point 10. 22.)) in
  check "single down inside the main range leaves drag arbitration to the host"
    (gesture_active state && pending.transaction = None
    && not pending.prevent_default);
  let state, short = step ctx state (move (point 19. 31.)) in
  check "a diagonal move under ten pixels on each axis remains pending"
    (short.transaction = None);
  let stopped, click = step ctx state Mouse_up in
  check "mouse up commits the pending click at the original point"
    (endpoints (changed click) = [ (10, 10) ]
    && click.prevent_default
    && not (gesture_active stopped));
  let moved, long = step ctx state (move (point 11. 32.)) in
  check "moving ten pixels on either axis selects immediately"
    (endpoints (changed long) = [ (10, 11) ]);
  let stopped, lost_button = step ctx moved (move ~held:false (point 30. 0.)) in
  check "lost buttons discard a gesture without a release selection"
    ((not (gesture_active stopped)) && lost_button.transaction = None);
  let native_drag, _ = step ctx state Host_drag_started in
  let native_drag, drag_move = step ctx native_drag (move (point 50. 0.)) in
  let stopped, drag_up = step ctx native_drag Mouse_up in
  check
    "host drag takeover suppresses model selection and leaves mouseup \
     unconsumed"
    (drag_move.transaction = None
    && drag_up.transaction = None
    && (not drag_up.prevent_default)
    && not (gesture_active stopped));
  let cancelled, cancel = step ctx state Cancel in
  let _, up = step ctx cancelled Mouse_up in
  check "cancelling an unresolved gesture leaves the selection untouched"
    ((not (gesture_active cancelled))
    && cancel.transaction = None && up.transaction = None
    && not up.prevent_default)

let test_touch_mouse_suppression () =
  let at = point 6. 4. in
  let state, touch =
    step context initial (Touch_start { time_ms = 1000.; at = Some at })
  in
  check "touch starts an origin without dispatching editor selection"
    (touch_active state
    && last_touch_point state = Some at
    && touch.record_pointer_origin && touch.transaction = None);
  let state, touch_move = step context state Touch_move in
  check "touch movement continues to mark pointer origin"
    touch_move.record_pointer_origin;
  let state, _ = step context state Touch_cancel in
  let ignored_state, ignored = step context state (down ~time_ms:2999. at) in
  check
    "touch cancellation ends touch activity but preserves the two-second \
     suppression"
    ((not (touch_active state))
    && (not (gesture_active ignored_state))
    && ignored.transaction = None
    && (not ignored.prevent_default)
    && not ignored.record_pointer_origin);
  let state, accepted = step context state (down ~time_ms:3000. at) in
  check "a mouse down is eligible at exactly two seconds"
    (gesture_active state && endpoints (changed accepted) = [ (6, 6) ]);
  let _, non_primary = step context initial (down ~button:Non_primary at) in
  check "non-primary clicks leave selection to the host"
    (non_primary.record_pointer_origin
    && non_primary.transaction = None
    && not non_primary.prevent_default)

let test_remap_and_adjustment () =
  let insert editor from text =
    let changes =
      State.Change_set.Edit
        {
          from;
          to_ = None;
          insert = Some (State.Change_set.String (State.Utf16.of_utf8 text));
        }
    in
    Editor.update editor [ Transaction.spec ~changes () ]
  in
  let ctx =
    {
      context with
      state = make_state ~selection:(Selection.single ~head:4 7) ();
    }
  in
  let gesture, extension = step ctx initial (down ~shift:true (point 9. 0.)) in
  let edit = insert (editor_after extension) 7 "💡!" in
  let gesture = apply_transactions gesture [ transaction extension; edit ] in
  let _, after_edit =
    step
      { ctx with state = Transaction.state edit }
      gesture
      (move (point 12. 0.))
  in
  check
    "real document updates map the original reverse range with inward endpoint \
     associations"
    (endpoints (changed after_edit) = [ (7, 12) ]);

  let hit_test at = Some { offset = int_of_float at.x; assoc = After } in
  let scroll_bounds = Some { left = 0.; top = 0.; right = 50.; bottom = 50. } in
  let ctx = { context with layout = { layout with hit_test; scroll_bounds } } in
  let gesture, click = step ctx initial (down (point 9. 0.)) in
  let first = insert (editor_after click) 7 "💡!" in
  let second = insert (Transaction.state first) 12 "zz" in
  let gesture =
    apply_transactions gesture [ transaction click; first; second ]
  in
  let ctx = { ctx with state = Transaction.state second } in
  let gesture, after_edit = step ctx gesture (move (point 14. 0.)) in
  check
    "the batch maps the initial hit with the default association, even for an \
     After hit"
    (endpoints (changed after_edit) = [ (12, 14) ]);

  let editor = editor_after after_edit in
  let edit = insert editor 0 "x" in
  let typed =
    Editor.update (Transaction.state edit)
      [ Transaction.spec ~user_event:"input.type.compose" () ]
  in
  let cancelled =
    apply_transactions gesture [ transaction after_edit; edit; typed ]
  in
  let _, release =
    step { ctx with state = Transaction.state typed } cancelled Mouse_up
  in
  check
    "a typing subevent cancels even a batch that also contains a document edit"
    (scroll_intent gesture = { dx = 0.; dy = -8. }
    && scroll_intent cancelled = { dx = 0.; dy = 0. }
    && (not (gesture_active cancelled))
    && release.transaction = None
    && not release.prevent_default);

  let adjust_selection value =
    if Range.head (main value) = 10 then Selection.single 11 else value
  in
  let ctx = { context with adjust_selection } in
  let gesture, click = step ctx initial (down (point 7. 0.)) in
  let _, adjusted =
    step
      { context with state = editor_after click }
      gesture
      (move (point 10. 0.))
  in
  check "a gesture retains its captured selection policy"
    (endpoints (changed adjusted) = [ (11, 11) ])

let test_scroll_intent () =
  let close a b = abs_float (a -. b) < 0.0001 in
  let scroll_bounds =
    Some { left = 10.; top = 20.; right = 110.; bottom = 120. }
  in
  let ctx = { context with layout = { layout with scroll_bounds } } in
  let state, _ = step ctx initial (down (point 50. 50.)) in
  let state, edge = step ctx state (move (point 16. 130.)) in
  let delta = scroll_intent state in
  check
    "edge scrolling uses independent axes and increases speed outside the \
     viewport"
    (close delta.dx (-8.) && close delta.dy 15. && scroll_interval_ms = 50);
  let scrolled_hit point =
    Some { offset = int_of_float point.x - 4; assoc = Before }
  in
  let after_scroll =
    {
      ctx with
      state = editor_after edge;
      layout = { ctx.layout with hit_test = scrolled_hit };
    }
  in
  let _, tick = step after_scroll state Scrolled in
  check "scroll ticks re-hit-test the latest point against the updated layout"
    (endpoints (changed tick) = [ (50, 12) ]);
  let centered, _ = step ctx state (move (point 50. 50.)) in
  let cancelled, _ = step ctx state Cancel in
  let released, _ = step ctx state Mouse_up in
  let zero = { dx = 0.; dy = 0. } in
  check "moving away from edges, release and cancellation all stop scrolling"
    (List.for_all
       (fun state -> scroll_intent state = zero)
       [ centered; cancelled; released ])

let () =
  test_upstream_selection_normalization ();
  test_single_click ();
  test_click_groups_and_drag_direction ();
  test_visual_line_selection ();
  test_extension_and_multiselect ();
  test_drag_arbitration_and_cancel ();
  test_touch_mouse_suppression ();
  test_remap_and_adjustment ();
  test_scroll_intent ()
