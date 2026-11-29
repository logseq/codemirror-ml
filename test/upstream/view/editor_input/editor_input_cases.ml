(* Adapted from CodeMirror's test/webtest-composition.ts and
   test/webtest-domchange.ts at 139478818ccfd18b2625d3b6a7e5449087065225.
   Copyright (C) 2018-2021 Marijn Haverbeke and others. MIT license.
   https://code.haverbeke.berlin/codemirror/view/src/commit/139478818ccfd18b2625d3b6a7e5449087065225

   These partial browser ports begin with a normalized edit or host selection.
   DOM mutation collection, node identity, and composition decorations require
   a DOM host. *)

module V = Codemirror_ml_view
module E = V.Editor_view
module H = V.View_host
module S = Codemirror_ml_state
module D = V.Domchange
module R = S.Selection_range
module T = S.Transaction

let check label condition = if not condition then failwith label

let equal_text label expected actual =
  if expected <> actual then
    failwith (Printf.sprintf "%s: expected %S, got %S" label expected actual)

let run label test =
  try test () with Failure detail -> failwith (label ^ ": " ^ detail)

let ok = function
  | Ok () -> ()
  | Error _ -> failwith "EditorView dispatch failed"

let utf16 = S.Utf16.of_utf8
let text value = S.Text.of_string (utf16 value)
let doc state = S.Text.to_string (S.Editor_state.doc state) |> S.Utf16.to_utf8
let selection state = S.Editor_state.selection state
let endpoints range = (R.anchor range, R.head range)

let ranges state =
  List.map endpoints (S.Editor_selection.ranges (selection state))

let cursor pos = R.cursor pos
let main state = S.Editor_selection.main (selection state)
let event tr = T.annotation tr T.user_event

let edit from_ to_ inserted : D.edit =
  { replaced = { from_; to_ }; inserted = text inserted }

let change from to_ insert =
  T.spec
    ~changes:
      (S.Change_set.Edit
         { from; to_ = Some to_; insert = Some (S.Change_set.Text insert) })
    ()

type observation =
  | Dispatch of T.t list
  | Render of H.render
  | Selection of R.t
  | Publish of E.t V.View_update.t * S.Editor_state.t
  | Listen of E.t V.View_update.t
  | Report of string * exn
  | Reset

type harness = {
  view : E.t;
  clock : float ref;
  deferred : (unit -> unit) Queue.t;
  observations : observation Queue.t;
}

let make ?(focused = true) ?selection ?(extensions = S.Extension.empty) source =
  let observations = Queue.create () in
  let record value = Queue.add value observations in
  let focused = ref focused and clock = ref 100. in
  let deferred = Queue.create () in
  let host =
    {
      H.inert with
      now_ms = (fun () -> !clock);
      defer = (fun callback -> Queue.add callback deferred);
      has_focus = (fun () -> !focused);
      focus = (fun () -> focused := true);
      render =
        (fun update ->
          record (Render update);
          true);
      set_selection = (fun range -> record (Selection range));
    }
  in
  let dispatch_transactions transactions view =
    record (Dispatch transactions);
    E.update view transactions
  in
  let listener =
    S.Facet.of_ E.update_listener (fun update -> record (Listen update))
  in
  let view =
    E.create ?selection
      ~doc:(S.Change_set.String (utf16 source))
      ~extensions:(S.Extension.group [ extensions; listener ])
      ~host ~dispatch_transactions
      ~report_exception:(fun context error -> record (Report (context, error)))
      ()
  in
  E.observe_input_updates view (function
    | Published update -> record (Publish (update, E.state view))
    | Reset -> record Reset);
  Queue.clear observations;
  { view; clock; deferred; observations }

let state harness = E.state harness.view

let finish_dispatch ?(doc_changed = true) harness before =
  let after = state harness in
  let observations = List.of_seq (Queue.to_seq harness.observations) in
  Queue.clear harness.observations;
  match observations with
  | [
   Dispatch [ tr ];
   Publish (published, publish_state);
   Render render;
   Selection range;
   Listen listened;
  ] ->
      check "transaction starts at the EditorView snapshot"
        (T.start_state tr == before);
      check "host renders the committed EditorView snapshot"
        (render.state == after);
      check "host writes the committed main selection"
        (endpoints range = endpoints (main after));
      check "input observer publishes the committed transaction and state"
        (publish_state == after && listened == published
        && V.View_update.start_state published == before
        && V.View_update.state published == after
        && V.View_update.view published == harness.view
        &&
        match V.View_update.transactions published with
        | [ observed ] -> observed == tr
        | _ -> false);
      check "host and published update agree on document changes"
        (V.View_update.doc_changed published = doc_changed
        &&
        match render.changes with
        | Some changes -> S.Change_set.is_empty changes <> doc_changed
        | None -> false);
      tr
  | _ ->
      let label = function
        | Dispatch _ -> "dispatch"
        | Publish _ -> "input publication"
        | Render _ -> "host render"
        | Selection _ -> "host selection"
        | Listen _ -> "update listener"
        | Reset -> "reset"
        | Report (context, error) -> context ^ ": " ^ Printexc.to_string error
      in
      failwith
        ("expected dispatch, input publication, host render and selection, \
          then listener; got "
        ^ String.concat ", " (List.map label observations))

let expect_quiet harness =
  check "no transaction, render, selection write, or publication"
    (Queue.is_empty harness.observations)

let apply ?new_main ?composition_span_after harness change =
  E.apply_input_edit harness.view ~new_main ~composition_span_after change

let commit ?new_main ?composition_span_after harness change =
  let before = state harness in
  check "normalized host edit applied"
    (apply ?new_main ?composition_span_after harness change = E.Applied);
  finish_dispatch harness before

let observe_region ?new_main ?(preference = D.Start) harness ~from ~to_ new_text
    =
  match
    D.detect_state_edit (state harness) ~from ~to_ ~new_text ~type_over:false
      preference
  with
  | Some change -> commit ?new_main harness change
  | None -> failwith "expected an edit from the normalized host region"

let normalized multiline =
  String.split_on_char '\n' multiline
  |> String.concat (S.Utf16.to_utf8 D.line_break_placeholder)
  |> utf16

let normalized_dom_edits () =
  (* webtest-domchange.ts:11-118. Browser line breaks arrive as normalized
     placeholders, and Backspace intent is already known at this boundary. *)
  let case ?region ?selection ?(preference = D.Start) ?head_after ?expected name
      source observed =
    run name (fun () ->
        let selection =
          Option.map
            (fun (anchor, head) -> S.Editor_selection.single ~head anchor)
            selection
        in
        let harness = make ?selection source in
        let from, to_ =
          Option.value region ~default:(0, S.Utf16.length (utf16 source))
        in
        let tr =
          observe_region ~preference harness ~from ~to_ (normalized observed)
        in
        equal_text "document"
          (Option.value expected ~default:observed)
          (doc (state harness));
        Option.iter
          (fun expected ->
            check "selection head" (R.head (main (state harness)) = expected))
          head_after;
        check "ordinary text edit is annotated and requests scroll"
          (event tr = Some "input.type" && T.scroll_into_view tr))
  in
  let repeat s count = String.concat "" (List.init count (fun _ -> s)) in
  let long_doc = repeat "foo\nbar\n" 15 in
  let source = "foo\nbar" in
  case "notices text changes" source "froo\nbar";
  case ~region:(0, 3) ~expected:"foo\n\nbar" "handles browser enter behavior"
    source "foo\n";
  case "supports deleting lines" "1\n2\n3\n4\n5\n6" "1\n6";
  case "can deal with large insertions" "okay"
    ("okay" ^ repeat "\nayayayayayay" 100);
  case ~selection:(2, 2) ~preference:D.End ~head_after:1
    "properly handles selection for ambiguous backspace" "foo" "fo";
  case ~region:(120, 120) ~expected:(long_doc ^ "a")
    "notices text changes at the end of a long document" long_doc "a";
  let replace = case ~selection:(0, 7) in
  replace "handles replacing a selection with a prefix of itself" source "f";
  replace "handles replacing a selection with a suffix of itself" source "r";
  replace
    "handles replacing a selection with a prefix of itself and something else"
    source "fa";
  replace
    "handles replacing a selection with a suffix of itself and something else"
    source "br";
  case ~selection:(1, 6)
    "handles replacing a selection with new content that shares a prefix and a \
     suffix"
    source "fo--ar";
  case ~selection:(7, 7) "handles appending" source "foo\nbar\n";
  case "handles deleting the first line and the newline after it"
    "foo\nbar\n\nbaz" "bar\n\nbaz";
  case "handles deleting a line with an empty line after it" "foo\nbar\n\nbaz"
    "foo\n\nbaz"

let normalized_crlf () =
  (* webtest-domchange.ts:205,215. The host character offset 4 has already
     been translated to the structural editor position 3. *)
  List.iter
    (fun separator ->
      let extensions =
        match separator with
        | None -> S.Extension.empty
        | Some separator ->
            S.Facet.of_ S.Editor_state.line_separator (utf16 separator)
      in
      let harness = make ~extensions "abc" in
      ignore
        (observe_region ~new_main:(cursor 3) harness ~from:0 ~to_:3
           (normalized "ab\nc"));
      let state = state harness in
      equal_text "document uses structural newline" "ab\nc" (doc state);
      equal_text "slice preserves the configured separator"
        ("ab" ^ Option.value separator ~default:"\n" ^ "c")
        (S.Editor_state.slice_doc state () |> S.Utf16.to_utf8);
      check "selection follows the structural newline" (R.head (main state) = 3))
    [ None; Some "\r\n" ]

let begin_composition harness =
  E.begin_composition harness.view;
  check "composition started but has no edit yet"
    (E.input_started harness.view && not (E.composing harness.view))

let end_composition ?(pending_changes = false) ?(android_chrome = false) harness
    =
  let directives =
    E.end_composition harness.view ~pending_changes ~android_chrome
  in
  check "composition is no longer active"
    (not (E.input_started harness.view || E.composing harness.view));
  directives

let composing_edits harness edits =
  List.iteri
    (fun i (from_, to_, insert, head) ->
      let tr = commit ~new_main:(cursor head) harness (edit from_ to_ insert) in
      check "composition is active after an edit" (E.composing harness.view);
      check "composition transaction annotation"
        (event tr
        = Some
            (if i = 0 then "input.type.compose.start" else "input.type.compose")
        ))
    edits

let simple_compositions () =
  (* webtest-composition.ts:79,88,97,105,116,140. At the normalized boundary
     the two end-of-line cases have the same edit sequence. *)
  List.iter
    (fun (name, source, edits, expected) ->
      run name (fun () ->
          let harness = make source in
          begin_composition harness;
          composing_edits harness edits;
          check "idle end schedules a view refresh"
            (end_composition harness
            = [ V.Input.Refresh_composition_view { delay_ms = 50 } ]);
          equal_text "document" expected (doc (state harness))))
    [
      ( "supports composition on an empty line",
        "foo\n\nbar",
        [ (4, 4, "a", 5); (5, 5, "b", 6); (6, 6, "c", 7) ],
        "foo\nabc\nbar" );
      ( "supports composition at end of line",
        "foo",
        [ (3, 3, "!", 4); (4, 4, "?", 5) ],
        "foo!?" );
      ( "supports composition at start of line in a new node",
        "foo",
        [ (0, 0, "!", 1); (1, 1, "?", 2) ],
        "!?foo" );
      ( "supports composition inside existing text",
        "foo",
        [ (1, 1, "x", 2); (2, 2, "y", 3); (3, 3, "z", 4) ],
        "fxyzoo" );
      ( "handles replacement of existing words",
        "one two three",
        [ (4, 7, "five", 8); (4, 8, "seven", 9); (4, 9, "zero", 8) ],
        "one zero three" );
    ]

let multiple_selections =
  S.Facet.of_ S.Editor_state.allow_multiple_selections true

let multi_cursor_composition () =
  (* webtest-composition.ts:348,358,368. The same-node variant enables the
     multiple-selection facet to exercise actual secondary-cursor suppression. *)
  let step harness i
      (from_, to_, insert, head, span_to, expected, expected_heads) =
    let tr =
      commit ~new_main:(cursor head)
        ~composition_span_after:{ from_ = 0; to_ = span_to }
        harness (edit from_ to_ insert)
    in
    let expected_event =
      if i = 0 then "input.type.compose.start" else "input.type.compose"
    in
    check "composition annotation" (event tr = Some expected_event);
    equal_text "document" expected (doc (state harness));
    check "full view selection follows secondary edits"
      (ranges (state harness)
      = List.map (fun head -> (head, head)) expected_heads)
  in
  List.iter
    (fun (name, source, second_cursor, edits) ->
      run name (fun () ->
          let selection =
            S.Editor_selection.create [ cursor 3; cursor second_cursor ]
          in
          let harness =
            make ~selection ~extensions:multiple_selections source
          in
          begin_composition harness;
          List.iteri (step harness) edits;
          ignore (end_composition harness)))
    [
      ( "applies compositions at secondary cursors",
        "one\ntwo",
        7,
        [
          (3, 3, "·", 4, 4, "one·\ntwo·", [ 4; 9 ]);
          (3, 4, "-", 4, 4, "one-\ntwo-", [ 4; 9 ]);
          (3, 4, "→", 4, 4, "one→\ntwo→", [ 4; 9 ]);
        ] );
      ( "applies compositions at secondary cursors even when the change is \
         before the cursor",
        "one\ntwo",
        7,
        [
          (3, 3, "X", 4, 4, "oneX\ntwoX", [ 4; 9 ]);
          (4, 4, "Y", 5, 5, "oneXY\ntwoXY", [ 5; 11 ]);
          (3, 4, "Z", 4, 5, "oneZY\ntwoZY", [ 4; 10 ]);
        ] );
      ( "doesn't try to apply multi-cursor composition in a single node",
        "onetwo",
        6,
        [
          (3, 3, "X", 4, 7, "oneXtwo", [ 4; 7 ]);
          (4, 4, "Y", 5, 8, "oneXYtwo", [ 5; 8 ]);
        ] );
    ]

let android_newline_after_composition () =
  (* webtest-composition.ts:126. The host supplies the pending normalized
     newline and its translated selection when it executes the frame flush. *)
  let harness = make "abcdef" in
  begin_composition harness;
  composing_edits harness [ (3, 3, "x", 4); (4, 4, "y", 5) ];
  check "Android composition end requests a frame flush"
    (end_composition ~pending_changes:true ~android_chrome:true harness
    = [ V.Input.Flush_changes Next_frame ]);
  harness.clock := !(harness.clock) +. 16.;
  let tr = commit ~new_main:(cursor 6) harness (edit 5 5 "\n") in
  check "queued edit retains the composition annotation"
    (event tr = Some "input.type.compose");
  check "late edit doesn't start a new composition"
    (not (E.input_started harness.view || E.composing harness.view));
  equal_text "document" "abcxy\ndef" (doc (state harness));
  check "selection is on the next line" (R.head (main (state harness)) = 6)

let composition_with_external_change () =
  (* webtest-composition.ts:244,254,264,283,315. The fake host supplies the
     updated coordinates after the programmatic change. *)
  let external_change_cases =
    [
      ( 244,
        "change elsewhere",
        "one\ntwo\nthree",
        [ (4, 4, "x", 5); (5, 5, "y", 6) ],
        (1, 2, "!"),
        Some (6, 6, "z", 7),
        "o!e\nxyztwo\nthree" );
      ( 254,
        "composition moved into a new line",
        "one\ntwo three",
        [ (13, 13, "x", 14); (14, 14, "y", 15) ],
        (4, 4, "\n"),
        Some (16, 16, "z", 17),
        "one\n\ntwo threexyz" );
      ( 264,
        "line break inserted in front",
        "one two three",
        [ (13, 13, "x", 14); (14, 14, "y", 15) ],
        (8, 8, "\n"),
        Some (16, 16, "z", 17),
        "one two \nthreexyz" );
      ( 283,
        "line break inserted at composition end",
        "one two three",
        [ (7, 7, "o", 8) ],
        (8, 8, "\n"),
        None,
        "one twoo\n three" );
      ( 315,
        "newline replaces the preceding space",
        "one\ntwo three",
        [ (13, 13, "x", 14); (14, 14, "y", 15) ],
        (7, 8, "\n"),
        Some (15, 15, "z", 16),
        "one\ntwo\nthreexyz" );
    ]
  in
  List.iter
    (fun (_, name, source, edits, (from_, to_, inserted), last, expected) ->
      run name (fun () ->
          let harness = make source in
          begin_composition harness;
          composing_edits harness edits;
          let before = state harness in
          ok
            (E.dispatch_specs harness.view [ change from_ to_ (text inserted) ]);
          ignore (finish_dispatch harness before);
          check "programmatic document updates preserve composing"
            (E.composing harness.view);
          Option.iter
            (fun (from_, to_, inserted, head) ->
              let tr =
                commit ~new_main:(cursor head) harness (edit from_ to_ inserted)
              in
              check "continuation isn't annotated as a new start"
                (event tr = Some "input.type.compose"))
            last;
          equal_text "document" expected (doc (state harness));
          ignore (end_composition harness)))
    external_change_cases

let rapid_compositions () =
  (* webtest-composition.ts:325. The host delivers the queued edit from the
     first composition before beginning the second one. *)
  let harness = make "one\ntwo" in
  begin_composition harness;
  composing_edits harness [ (3, 3, "!", 4) ];
  ignore (end_composition harness);
  ignore (commit harness (edit 4 4 "!"));
  begin_composition harness;
  composing_edits harness [ (9, 9, ".", 10) ];
  check "focus offset is 4 in the second line"
    (R.head (main (state harness)) - 6 = 4);
  ignore (end_composition harness);
  equal_text "document" "one!!\ntwo." (doc (state harness))

let multiline_composition_and_pending_edit () =
  let selection =
    S.Editor_selection.create [ R.range ~anchor:4 1; R.range ~anchor:5 6 ]
  in
  let harness = make ~selection ~extensions:multiple_selections "abc\ndef" in
  let view = harness.view and before = state harness in
  begin_composition harness;
  let tr = finish_dispatch harness before in
  check "start deletion is a plain input transaction" (event tr = Some "input");
  equal_text "start deletes all nonempty ranges" "adf" (doc (state harness));
  check "deletions map both selections"
    (ranges (state harness) = [ (1, 1); (2, 2) ]);
  E.begin_composition view;
  expect_quiet harness;
  E.end_direct_composition view;
  check "direct end clears the active phase" (not (E.input_started view));
  expect_quiet harness;
  let selection = S.Editor_selection.create [ cursor 3; cursor 7 ] in
  let harness = make ~selection ~extensions:multiple_selections "one\ntwo" in
  begin_composition harness;
  composing_edits harness [ (3, 3, "X", 4) ];
  check "pending end requests a microtask flush"
    (end_composition ~pending_changes:true harness
    = [ V.Input.Flush_changes Microtask ]);
  harness.clock := !(harness.clock) +. 1.;
  let last = commit ~new_main:(cursor 4) harness (edit 3 4 "!") in
  check "pending edit remains part of composition"
    (event last = Some "input.type.compose");
  equal_text "pending edit reaches both cursors" "one!\ntwo!"
    (doc (state harness));
  check "pending flush preserves both cursors"
    (ranges (state harness) = [ (4, 4); (9, 9) ]);
  let following = commit ~new_main:(cursor 1) harness (edit 0 1 "O") in
  check "late flush consumes the pending composition"
    (event following = Some "input.type");
  equal_text "following edit applies once" "One!\ntwo!" (doc (state harness));
  begin_composition harness;
  ignore (end_composition ~pending_changes:true harness);
  E.abort_composition harness.view;
  expect_quiet harness;
  let after_abort = commit harness (edit 0 1 "o") in
  check "abort clears the pending composition"
    (event after_abort = Some "input.type")

let input_handlers_and_read_only () =
  (* webtest-domchange.ts:187,197. Restore is the signal for a real host to
     repair the edited surface from the unchanged EditorView state. *)
  let calls = ref [] in
  let inspect view (change : D.edit) ~default =
    calls := "inspect" :: !calls;
    check "handler sees the observed replacement span"
      (change.replaced = { from_ = 3; to_ = 3 });
    let tr = default () in
    check "default transaction is memoized and uses the current view state"
      (tr == default () && T.start_state tr == E.state view);
    equal_text "default contains original text" "abcd" (doc (T.state tr));
    false
  in
  let uppercase view (observed : D.edit) ~default:_ =
    calls := "uppercase" :: !calls;
    let insert =
      S.Text.to_string observed.inserted
      |> S.Utf16.to_utf8 |> String.uppercase_ascii |> text
    in
    let { D.from_; to_ } = observed.replaced in
    ok (E.dispatch_specs view [ change from_ to_ insert ]);
    true
  in
  let unexpected _ _ ~default:_ =
    failwith "handler ran after the handled edit"
  in
  let handlers =
    S.Extension.group
      (List.map
         (S.Facet.of_ E.input_handler)
         [ inspect; uppercase; unexpected ])
  in
  let harness = make ~extensions:handlers "abc" in
  let before = state harness in
  check "EditorView reports handler-owned dispatch"
    (apply harness (edit 3 3 "d") = E.Handled);
  ignore (finish_dispatch harness before);
  check "handlers run in precedence order"
    (List.rev !calls = [ "inspect"; "uppercase" ]);
  equal_text "handled document" "abcD" (doc (state harness));
  calls := [];
  let extensions =
    S.Extension.group
      [ S.Facet.of_ S.Editor_state.read_only_facet true; handlers ]
  in
  let harness = make ~extensions "abc" in
  let before = state harness in
  begin_composition harness;
  check "read-only requests restoration"
    (apply harness (edit 2 3 "x") = E.Restore);
  equal_text "read-only document" "abc" (doc (state harness));
  check "read-only bypasses handlers and retains the previous State snapshot"
    (!calls = [] && state harness == before);
  check "read-only mutation doesn't advance composition"
    (not (E.composing harness.view));
  expect_quiet harness

let focus_and_selection_origin () =
  let atom =
    E.Atomic_ranges
      (S.Range_set.singleton
         (S.Range.create ~from:2 ~to_:4 (S.Range_value.create ())))
  in
  let extensions = S.Facet.of_ E.atomic_ranges (fun _ -> atom) in
  let harness = make ~extensions ~focused:false "abXYcd" in
  let view = harness.view in
  let observe pos = E.observe_input_selection view (cursor pos) in
  let expect_selection pos head user_event scroll =
    let before = state harness in
    check "selection observation applied" (observe pos = E.Applied);
    let tr = finish_dispatch ~doc_changed:false harness before in
    check "selection origin controls annotation and scroll"
      (event tr = Some user_event && T.scroll_into_view tr = scroll);
    check "selection head committed" (R.head (main (state harness)) = head)
  in
  E.observe_selection_origin view D.Pointer;
  check "unfocused editable observation is ignored" (observe 3 = E.Unchanged);
  expect_quiet harness;
  E.focus view;
  Queue.iter (fun callback -> callback ()) harness.deferred;
  Queue.clear harness.deferred;
  check "EditorView focuses the host" (E.has_focus view);
  Queue.clear harness.observations;
  E.observe_selection_origin view D.Pointer;
  expect_selection 3 4 "select.pointer" false;
  E.observe_selection_origin view D.Keyboard;
  expect_selection 3 3 "select" true;
  E.observe_selection_origin view D.Pointer;
  harness.clock := !(harness.clock) +. 51.;
  expect_selection 1 1 "select" false;
  check "duplicate anchor and head don't dispatch" (observe 1 = E.Unchanged);
  expect_quiet harness

let pointer_updates_editor () =
  let module P = V.Pointer in
  let harness = make ~focused:false "abcdef" in
  let view = harness.view in
  let layout : P.layout =
    {
      hit_test = (fun at -> Some { offset = int_of_float at.x; assoc = Before });
      line_bounds = (fun _ -> None);
      scroll_bounds = None;
    }
  in
  let run = E.run_pointer view ~platform:P.Other ~layout in
  let down () =
    P.Mouse_down
      {
        at = { x = 3.; y = 0. };
        time_ms = !(harness.clock);
        button = Primary;
        click = Single;
        modifiers = { shift = false; ctrl = false; meta = false };
        inside_primary_selection = Some false;
        adds_range_override = None;
      }
  in
  check "touch leaves selection to the host"
    (not (run (P.Touch_start { time_ms = !(harness.clock); at = None })));
  check "mouse events immediately after touch are suppressed"
    (not (run (down ())));
  check "suppressed input doesn't steal focus" (not (E.has_focus view));
  expect_quiet harness;
  check "touch end leaves selection to the host" (not (run P.Touch_end));
  harness.clock := !(harness.clock) +. 2100.;
  let before = state harness in
  check "primary click consumes the event" (run (down ()));
  check "primary click focuses the host" (E.has_focus view);
  let tr = finish_dispatch ~doc_changed:false harness before in
  check "default pointer click selects without scrolling"
    (event tr = Some "select.pointer" && not (T.scroll_into_view tr));
  let range = main (state harness) in
  check "primary click commits position and affinity"
    (endpoints range = (3, 3) && R.assoc range = -1);
  check "mouse up finishes without redispatch" (run P.Mouse_up);
  expect_quiet harness

let () =
  normalized_dom_edits ();
  run "CRLF and configured multi-character separator" normalized_crlf;
  simple_compositions ();
  multi_cursor_composition ();
  run "Android-style newline after composition"
    android_newline_after_composition;
  composition_with_external_change ();
  run "rapidly consecutive compositions" rapid_compositions;
  run "composition predeletion and pending flush"
    multiline_composition_and_pending_edit;
  run "input handlers and read-only recovery" input_handlers_and_read_only;
  run "focus and selection origin" focus_and_selection_origin;
  run "pointer updates the EditorView" pointer_updates_editor
