open Codemirror_ml_native

module Utf16 = Codemirror_unicode.Utf16

let utf16 units =
  match Utf16.of_code_units (Array.of_list units) with
  | Ok text -> text
  | Error _ -> Alcotest.fail "invalid UTF-16 fixture"

let check_bool = Alcotest.(check bool)
let check_int = Alcotest.(check int)
let check_text label expected actual =
  Alcotest.(check (option (list int))) label expected
    (Option.map (fun text -> Array.to_list (Utf16.to_code_units text)) actual)
let close = Alcotest.(check (float 0.001))
let schedule (_ : Clock.cancel) = ()

let point x y : Geometry.point = { x; y }
let rect left top right bottom : Geometry.rect = { left; top; right; bottom }
let range from to_ : Geometry.range = { from; to_ }
let modifiers = { Input.alt = false; ctrl = false; meta = false; shift = false }

(* editorview.ts requestMeasure, domobserver.ts delayed flush, and input.ts
   gesture timers use the same monotonic host clock. The shared view owns the
   coalescing and ordering of its read and write phases. *)
let clock_delivery () =
  let fake = Fake_host.create () in
  let clock = (Fake_host.host fake).clock in
  let trace = ref [] in
  let add label = trace := (label, clock.now_ms ()) :: !trace in
  let never () = Alcotest.fail "cancelled work ran" in
  let cancelled_frame = ref (fun () -> ()) in
  schedule (clock.request_frame (fun stamp ->
      close "frame timestamp" 8. stamp;
      add "frame";
      !cancelled_frame ();
      schedule (clock.request_frame (fun _ -> add "next frame"))));
  cancelled_frame := clock.request_frame (fun _ -> never ());
  schedule (clock.set_timeout ~delay_ms:4. (fun () ->
      add "timer";
      schedule (clock.set_timeout ~delay_ms:0. (fun () -> add "nested timer"))));
  let cancel = clock.set_timeout ~delay_ms:4. never in
  schedule (clock.set_timeout ~delay_ms:4. (fun () -> add "peer timer"));
  cancel ();
  cancel ();
  Fake_host.advance_to fake 8.;
  Fake_host.run_frame fake;
  Alcotest.(check (list (pair string (float 0.001)))) "first frame"
    [ "timer", 4.; "peer timer", 4.; "nested timer", 4.; "frame", 8. ]
    (List.rev !trace);
  Fake_host.advance_to fake 16.;
  Fake_host.run_frame fake;
  Alcotest.(check (pair string (float 0.001))) "deferred frame" ("next frame", 16.)
    (List.hd !trace)

(* webtest-coords.ts distinguishes precise and imprecise hits and tests visual
   order and character/caret bounds at wrap and bidi edges. *)
let measured_geometry () =
  let fake = Fake_host.create () in
  let { Host.geometry; surface; _ } = Fake_host.host fake in
  let content = surface.root Content in
  check_bool "detached geometry is unavailable" true (geometry.viewport () = None);
  let bounds = rect 4. 12. 204. 92. in
  let caret_before = rect 30. 12. 30. 24. and caret_after = rect 14. 24. 14. 36. in
  let sample = utf16 [0xd83d; 0xde00; 0xd800] in
  let first_cluster : Geometry.cluster =
    { rect = rect 22. 12. 30. 24.; range = range 1 3; direction = Right_to_left }
  in
  let viewport : Geometry.viewport =
    { visible = bounds; document_origin = point 4. 12.; scale = point 2. 1.;
      content_width = 100.; content_height = 400.; padding_top = 6.; padding_bottom = 4.;
      direction = Right_to_left; wrapping = true }
  in
  Fake_host.set_geometry fake
    { (Fake_host.empty_geometry ()) with
      viewport = (fun () -> Some viewport);
      font_metrics = (fun node ->
        if surface.same node content then
          Some { text_height = 9.; line_height = 12.; average_char_width = 8.;
                 ascent = 7.; descent = 2. }
        else None);
      measure_text = (fun node ({ text; direction } : Geometry.text_run) ->
        if surface.same node content && Utf16.equal text sample &&
           direction = Right_to_left then Some { advance = 24.; height = 12. }
        else None);
      hit_test = (fun precision _ ->
        match precision with Precise -> None | Estimated -> Some { pos = 3; affinity = After });
      caret_rect = (fun affinity pos ->
        if pos <> 3 then None
        else match affinity with Before -> Some caret_before | _ -> Some caret_after);
      grapheme_rect = (fun pos -> if pos = 1 then Some first_cluster.rect else None);
      visual_rows = (fun _ ->
        Some [ { range = range 0 3; rect = rect 4. 12. 34. 24.; clusters = [first_cluster] };
               { range = range 3 4; rect = rect 4. 24. 34. 36.; clusters = [] } ]) };
  check_bool "transformed viewport" true (geometry.viewport () = Some viewport);
  check_bool "unrendered precise hit" true (geometry.hit_test Precise (point 60. 88.) = None);
  check_bool "estimated hit with affinity" true
    (geometry.hit_test Estimated (point 60. 88.) = Some { pos = 3; affinity = After });
  check_bool "before side of wrap" true (geometry.caret_rect Before 3 = Some caret_before);
  check_bool "after side of wrap" true (geometry.caret_rect After 3 = Some caret_after);
  check_bool "surrogate pair occupies two units of one cluster" true
    (geometry.grapheme_rect 1 = Some first_cluster.rect && geometry.grapheme_rect 2 = None);
  let rows = Option.get (geometry.visual_rows content) in
  check_int "two wrapped rows" 2 (List.length rows);
  check_bool "reported cluster has absolute UTF-16 interval" true
    ((List.hd rows).clusters = [first_cluster]);
  let metrics = Option.get (geometry.font_metrics content) in
  close "font line height" 12. metrics.line_height;
  let extent = Option.get
    (geometry.measure_text content { text = sample; direction = Right_to_left })
  in
  close "shaper saw untouched text" 24. extent.advance

(* dom.ts scrollRectIntoView translates the remaining rectangle with actual
   scrolling after clamping and stops at sticky or fixed boundaries. *)
let nested_scroll () =
  let fake = Fake_host.create () in
  let host = Fake_host.host fake in
  let element = host.surface.root Content in
  let inner = Fake_host.scroll_target ~element ~initial:(point (-6.) 12.)
      ~bounds:(rect 0. 0. 100. 100.) ~scale:(point 2. 1.5)
      ~x:(Some (-10., 0.)) ~y:(Some (0., 15.)) () in
  let sticky = Fake_host.scroll_target ~stop_at_boundary:true
      ~bounds:(rect 0. 0. 200. 200.) ~scale:(point 1. 1.) ~x:None ~y:None () in
  let outer = Fake_host.scroll_target
      ~bounds:(rect 0. 0. 300. 200.) ~scale:(point 1. 1.)
      ~x:None ~y:(Some (0., 250.)) () in
  Fake_host.set_geometry fake
    { (Fake_host.empty_geometry ()) with scroll_targets = (fun () -> [inner; sticky; outer]) };
  let targets = host.geometry.scroll_targets () in
  let actual = (List.hd targets).scroll_by (point (-9.) 8.) in
  close "RTL local offset clamped" (-4.) actual.x;
  close "vertical clamp returns applied delta" 3. actual.y;
  close "scaled client displacement" (-8.) (actual.x *. inner.scale.x);
  close "live offset" (-10.) (inner.offset ()).x;
  close "live vertical offset" 15. (inner.offset ()).y;
  check_bool "fixed boundary is retained as a non-scrollable target" true
    ((List.nth targets 1).stop_at_boundary && not sticky.scroll_y);
  close "disabled scroll axis ignores movement" 0. (sticky.scroll_by (point 0. 11.)).y;
  close "outer target unaffected by inner clamp" 0. (outer.offset ()).y

(* webtest-motion.ts and webtest-composition.ts exercise directed selection
   and ordered selection/text/composition changes. This trace checks the
   native transport, including a late proposal whose revision is obsolete. *)
let input_delivery () =
  let fake = Fake_host.create () in
  let host = Fake_host.host fake in
  let input = host.input in
  let content = host.surface.root Content in
  let selection : Geometry.selection = { anchor = 5; head = 2; affinity = After } in
  let isolated = utf16 [0xd800] and base_key = utf16 [0x61] in
  let trace = ref [] in
  let cancel = input.listen (fun delivery ->
      close "event timestamp" 20. delivery.time_ms;
      match delivery.event with
      | Input.Focus_changed focus ->
          check_bool "focus is observable before delivery" true (input.focus () = focus);
          trace := "focus" :: !trace;
          Input.pass
      | Selection_changed change ->
          check_bool "directed selection is observable before delivery" true
            (input.selection () = Some selection && input.owns_selection ());
          check_int "selection revision" 7 change.revision;
          trace := "selection" :: !trace;
          Input.pass
      | Composition composition ->
          check_int "composition revision" 7 composition.revision;
          let label =
            match composition.phase with
            | Start -> "start"
            | Update ->
                check_bool "marked span" true (composition.marked = Some (range 2 4));
                "update"
            | End -> "end"
            | Cancel_composition -> Alcotest.fail "unexpected cancellation"
          in
          trace := label :: !trace;
          Input.pass
      | Before_edit intent ->
          check_bool "edit intent can be pre-cancelled independently of input state" true
            (delivery.default_prevented && intent.action = Insert_text &&
             intent.revision = 7 && intent.ranges = [range 2 5]);
          check_text "before-edit text" (Some [0xd800]) intent.text;
          trace := "before edit" :: !trace;
          Input.pass
      | Text_edit edit ->
          check_bool "old UTF-16 offsets and post-edit selection" true
            (edit.replace = range 2 5 && edit.selection = Some selection);
          check_text "lone high and low surrogates" (Some [0xd800; 0x61; 0xdfff])
            (Some edit.insert);
          trace := (if edit.revision = 7 then "edit" else "stale edit") :: !trace;
          Input.pass
      | Key_down key ->
          check_bool "scope target and bubble route" true
            (Option.exists (host.surface.same content) delivery.target && delivery.route = Bubble);
          check_bool "physical, produced, and fallback keys are independent" true
            (key.physical_key = Some "KeyA" && key.composing = Some true &&
             match key.key, key.base_key with
             | Character produced, Some (Character base) ->
                 Utf16.equal produced isolated && Utf16.equal base base_key
             | _ -> false);
          { prevent_default = true; stop_propagation = false }
      | _ -> Alcotest.fail "unexpected event") in
  Fake_host.advance_to fake 20.;
  input.request_focus content ~prevent_scroll:true;
  check_bool "focus request retains no-scroll flag" true
    (match Fake_host.last_focus_request fake with
     | Some (target, true) -> host.surface.same content target | _ -> false);
  let emit event = ignore (Fake_host.emit fake event) in
  let compose phase marked = emit (Composition { phase; revision = 7; marked }) in
  let edit revision =
    emit (Text_edit { revision; replace = range 2 5; insert = utf16 [0xd800; 0x61; 0xdfff];
                      selection = Some selection })
  in
  input.set_selection (Some selection);
  input.set_surrounding_text
    (Some { revision = 7; from = 1; text = isolated; selection; marked = None });
  let context = Option.get (Fake_host.surrounding_text fake) in
  check_int "surrounding text window start" 1 context.from;
  check_text "surrounding text preserves lone surrogate" (Some [0xd800]) (Some context.text);
  emit (Selection_changed { revision = 7; selection = Some selection });
  compose Start None;
  ignore (Fake_host.emit fake ~default_prevented:true
    (Before_edit { action = Insert_text; revision = 7; ranges = [range 2 5];
                   text = Some isolated; transfer = None }));
  edit 7;
  compose Update (Some (range 2 4));
  compose End None;
  edit 6;
  let key : Input.keyboard =
    { key = Character isolated; base_key = Some (Character base_key); shifted_key = None;
      physical_key = Some "KeyA"; legacy_code = None; modifiers; is_modifier = false;
      repeat = false; composing = Some true }
  in
  let outcome = Fake_host.emit fake ~route:Bubble ~target:content (Key_down key) in
  check_bool "prevention need not stop propagation" true
    (outcome.prevent_default && not outcome.stop_propagation);
  input.set_editable false;
  input.set_surrounding_text None;
  check_bool "disabled text input has no context" true
    (not (Fake_host.editable fake) && Fake_host.surrounding_text fake = None);
  Alcotest.(check (list string)) "no selection write echo or lifecycle coalescing"
    [ "focus"; "selection"; "start"; "before edit"; "edit"; "update"; "end"; "stale edit" ]
    (List.rev !trace);
  cancel ();
  cancel ();
  check_bool "cancelled listener receives no further events" true
    (Fake_host.emit fake (Key_down key) = Input.pass)

(* input.ts clipboard fallback and file-drop paths depend on absent vs empty
   formats, OS-shared contents and independently asynchronous file reads. *)
let clipboard_and_drop () =
  let isolated_low = utf16 [0xdfff] in
  let shared = Fake_host.make_clipboard [ Input.Uri_list, isolated_low ] in
  let fake = Fake_host.create ~clipboard:shared () in
  let other = Fake_host.create ~clipboard:shared () in
  let host = Fake_host.host fake in
  let other_clipboard = (Fake_host.host other).input.clipboard in
  check_text "absent plain text" None (host.input.clipboard.read_format Plain_text);
  check_text "URI transfer is independent" (Some [0xdfff]) (host.input.clipboard.read_format Uri_list);
  check_bool "external empty write succeeds" true
    (other_clipboard.replace [Plain_text, Utf16.empty] = Ok ());
  check_text "empty payload is present" (Some []) (host.input.clipboard.read_format Plain_text);
  check_text "replacement clears stale formats" None (host.input.clipboard.read_format Uri_list);
  check_bool "lone surrogate clipboard write succeeds" true
    (host.input.clipboard.replace [Plain_text, utf16 [0xd800]] = Ok ());
  check_text "other view sees shared clipboard contents"
    (Some [0xd800]) (other_clipboard.read_format Plain_text);
  let slow = Fake_host.file fake ~delay_ms:10. ~name:"first" (Ok isolated_low) in
  let fast = Fake_host.file fake ~delay_ms:3. ~name:"second" (Error Denied) in
  let drag = Fake_host.make_transfer ~files:[slow; fast] [] in
  let transfer = Fake_host.transfer drag in
  transfer.set_drag_actions [Copy; Move];
  check_bool "drag action mask retained" true (Fake_host.drag_actions drag = [Copy; Move]);
  let completed = ref [] in
  let read (file : Input.file) =
    file.read_text (fun outcome -> completed := (file.name, outcome) :: !completed)
  in
  let cancelled = read slow in
  cancelled ();
  List.iter (fun file -> schedule (read file)) transfer.files;
  check_bool "file callbacks are asynchronous" true (!completed = []);
  Fake_host.advance_to fake 10.;
  match List.rev !completed with
  | ["second", Error Denied; "first", Ok text] ->
      check_text "successful file result preserves lone surrogate" (Some [0xdfff]) (Some text)
  | _ -> Alcotest.fail "expected independent file results in completion order"

(* webtest-draw-decoration.ts checks a successful widget update retains its
   rendered handle. Panel, tooltip, gutter and layer order and parentage use
   the same host insertion primitive. *)
let retained_surfaces () =
  let fake = Fake_host.create () in
  let host = Fake_host.host fake in
  let s = host.surface in
  let root = s.root Content in
  let widget = s.create (Custom "widget") in
  let line = s.create (Text (utf16 [0xd800])) in
  s.insert ~parent:root ~before:None line;
  s.insert ~parent:root ~before:(Some line) widget;
  s.update widget (Custom "widget updated");
  s.insert ~parent:root ~before:(Some widget) widget;
  let children = Fake_host.children fake root in
  check_int "exactly two retained children" 2 (List.length children);
  check_bool "widget keeps identity and order" true (s.same (List.hd children) widget);
  check_bool "content updated in place" true (Fake_host.content fake widget = Custom "widget updated");
  let slots = [ Surface.Panel `Top; Panel `Bottom; Gutter `Before; Gutter `After;
                Layer `Above; Layer `Below; Tooltip ] in
  List.iter (fun slot ->
      let parent = s.root slot in
      check_bool "slot root stable" true (s.same parent (s.root slot));
      s.insert ~parent ~before:None widget;
      check_bool "move installs the same handle at a new parent" true
        (Option.exists (s.same parent) (s.parent widget))) slots;
  check_bool "moving clears the old sibling links" true
    (match Fake_host.children fake root with [child] -> s.same child line | _ -> false);
  let local = rect 0. 0. 8. 14. and client = rect 30. 25. 46. 53. in
  s.place widget (Some local);
  s.set_attributes widget ["role", "img"];
  Fake_host.set_rect fake widget (Some client);
  check_bool "placement and measured bounds have different coordinate spaces" true
    (Fake_host.placement fake widget = Some local && s.rect widget = Some client);
  check_bool "attributes retained" true (Fake_host.attributes fake widget = ["role", "img"]);
  let pointer : Input.pointer =
    { pointer_id = 18; device = Mouse; at = point 1. 2.; button = Some Primary;
      buttons = [Primary]; click_count = 1; modifiers }
  in
  let targets = ref [] in
  let cancel = host.input.listen (fun delivery ->
      targets := Option.exists (s.same widget) delivery.target :: !targets;
      { prevent_default = false; stop_propagation = true }) in
  check_bool "capture supported" true (host.input.capture_pointer widget pointer.pointer_id = Ok ());
  let emit phase = Fake_host.emit fake ~target:line (Pointer (phase, pointer)) in
  let outcome = emit Move in
  check_bool "propagation can stop independently" true
    (outcome.stop_propagation && not outcome.prevent_default);
  ignore (emit Capture_lost);
  ignore (emit Move);
  Alcotest.(check (list bool)) "capture retargets until lost" [true; true; false] (List.rev !targets);
  cancel ();
  s.detach widget;
  check_bool "detached subtree remains reusable" true
    (s.parent widget = None && Fake_host.content fake widget = Custom "widget updated");
  s.release widget;
  Alcotest.check_raises "released nodes cannot be reinserted"
    (Invalid_argument "Fake_host surface has been released")
    (fun () -> s.insert ~parent:root ~before:None widget);
  check_text "surrounding line preserved" (Some [0xd800])
    (match Fake_host.content fake line with Text text -> Some text | _ -> None)

let () =
  Alcotest.run "native host contract" [
    "clock", [Alcotest.test_case "frame snapshot and timer order" `Quick clock_delivery];
    "geometry", [
      Alcotest.test_case "measured and estimated position geometry" `Quick measured_geometry;
      Alcotest.test_case "scroll targets and clamped deltas" `Quick nested_scroll ];
    "input", [
      Alcotest.test_case "focus, key, selection and IME delivery" `Quick input_delivery;
      Alcotest.test_case "clipboard and async file transfers" `Quick clipboard_and_drop ];
    "surface", [Alcotest.test_case "retained surfaces and pointer capture" `Quick retained_surfaces]
  ]
