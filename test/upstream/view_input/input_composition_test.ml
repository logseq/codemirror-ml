open Codemirror_ml_view_model.Input
open Codemirror_ml_view_model.Domchange

let check label expected actual = if actual <> expected then failwith label

let ascii s =
  of_code_units (Array.init (String.length s) (fun i -> Char.code s.[i]))

let cursor pos = { anchor = pos; head = pos }

let start ?(read_only = false) ?(selection = [])
    ?(main_spans_line_blocks = false) state =
  reduce state
    (Begin_or_update { read_only; selection; main_spans_line_blocks })

let state state event = fst (reduce state event)

let diff_units_and_bias () =
  let actual =
    find_diff ~old_text:(ascii "aaaa") ~new_text:(ascii "aaa") ~preferred_pos:2
      End
  in
  check "ambiguous backspace"
    (Some { from_ = 1; old_to = 2; new_to = 1 })
    actual;
  check "upstream ambiguous backspace in foo"
    (Some { from_ = 1; old_to = 2; new_to = 1 })
    (find_diff ~old_text:(ascii "foo") ~new_text:(ascii "fo") ~preferred_pos:2
       End);
  check "insert after a lone surrogate"
    (Some { from_ = 1; old_to = 1; new_to = 2 })
    (find_diff
       ~old_text:(of_code_units [| 0xd800 |])
       ~new_text:(of_code_units [| 0xd800; 0xdfff |])
       ~preferred_pos:1 Start);
  check "identical texts" None
    (find_diff ~old_text:(ascii "x") ~new_text:(ascii "x") ~preferred_pos:0
       Start)

let detect_selected_replacement () =
  let detect ?(type_over = false) start anchor head before after =
    detect_edit ~region_start:start ~old_text:(ascii before)
      ~new_text:(ascii after) ~main:{ anchor; head } ~type_over Start
  in
  let replacement from_ to_ inserted =
    Some { replaced = { from_; to_ }; inserted = ascii inserted }
  in
  List.iter
    (fun replacement_text ->
      check "replace a selection sharing text with its replacement"
        (replacement 0 7 replacement_text)
        (detect 0 0 7 "foo\nbar" replacement_text))
    [ "f"; "r"; "fa"; "br" ];
  check "matching outside text preserves the full reversed selection extent"
    (replacement 11 16 "o--a")
    (detect 10 16 11 "foo\nbar" "fo--ar");
  check "identical host contents yield no edit" None (detect 0 1 2 "abc" "abc");
  check "type-over yields an edit even when contents are identical"
    (replacement 1 2 "b")
    (detect ~type_over:true 0 1 2 "abc" "abc");
  check "fall back to a region diff when outside text changed"
    (replacement 10 11 "q")
    (detect 10 11 12 "abc" "qbc")

let lifecycle_and_history () =
  let active, _ = start initial in
  check "composition started but no edit" (true, false)
    (started active, composing active);
  let active = state active Record_change in
  check "composition has an edit" true (composing active);
  let active, origin = classify_default_insert active ~now_ms:100. in
  check "first default transaction" "input.type.compose.start"
    (user_event origin);
  let active, _ = start active in
  check "update preserves history grouping" Compose
    (snd (classify_default_insert active ~now_ms:102.));
  let reset = state active End_direct in
  check "direct end clears composition immediately" (false, Type)
    (started reset, snd (classify_default_insert reset ~now_ms:103.));
  let next = fst (start reset) in
  check "rapid next composition starts a new group" Compose_start
    (snd (classify_default_insert (state next Record_change) ~now_ms:104.))

let end_timing_and_key_routing () =
  let active, _ = start initial in
  let end_at pending_changes android_chrome =
    reduce active
      (End_observed { now_ms = 1000.; pending_changes; android_chrome })
  in
  let ended, effects = end_at true false in
  check "queued host flush" [ Flush_changes Microtask ] effects;
  check "Android end flush"
    [ Flush_changes Next_frame ]
    (snd (end_at true true));
  check "composition cleanup"
    [ Refresh_composition_view { delay_ms = 50 } ]
    (snd (end_at false false));
  let consumed, tag = classify_default_insert ended ~now_ms:1049. in
  check "last queued edit extends existing composition" Compose tag;
  check "last queued edit tagged once" Type
    (snd (classify_default_insert consumed ~now_ms:1049.));
  check "50 ms boundary is excluded" Type
    (snd (classify_default_insert ended ~now_ms:1050.));
  let key s now_ms synthetic =
    route_key s ~now_ms ~safari_desktop:true ~synthetic
  in
  check "synthetic key passes and leaves state unchanged" (ended, Dispatch)
    (key ended 1000. true);
  let next, routing = key ended 1099. false in
  check "one real desktop Safari key is suppressed" Ignore_for_composition
    routing;
  check "second key passes" Dispatch (snd (key next 1099. false));
  check "100 ms boundary is excluded" Dispatch (snd (key ended 1100. false));
  let active = state active Record_change in
  check "active composition suppresses real keys" Ignore_for_composition
    (snd (key active 1000. false))

let multiline_start_and_read_only () =
  let selection =
    [ { anchor = 6; head = 1 }; cursor 7; { anchor = 9; head = 10 } ]
  in
  let active, effects = start ~selection ~main_spans_line_blocks:true initial in
  check "initial multiline start deletes all nonempty ranges"
    [ Delete_selection [ { from_ = 1; to_ = 6 }; { from_ = 9; to_ = 10 } ] ]
    effects;
  check "update doesn't issue another deletion" []
    (snd (start ~selection ~main_spans_line_blocks:true active));
  check "read only start doesn't delete" []
    (snd
       (start ~read_only:true ~selection ~main_spans_line_blocks:true initial))

let doc text line_at =
  {
    length = String.length text;
    line_at;
    slice = (fun ~from_ ~to_ -> ascii (String.sub text from_ (to_ - from_)));
  }

let edit from_ to_ inserted =
  { replaced = { from_; to_ }; inserted = ascii inserted }

let propose t document ranges ?(main_index = 0) ?new_main
    ?composition_span_after ?atomic_boundary edit =
  plan_edit t ~document ~read_only:false ~ranges ~main_index ~new_main
    ~composition_span_after ~atomic_boundary edit

let per_range t document ranges ?new_main ?composition_span_after edit =
  match propose t document ranges ?new_main ?composition_span_after edit with
  | Change_by_range plans -> plans
  | _ -> failwith "expected a per-range composition proposal"

let secondary_cursors () =
  let active, _ = start initial in
  let document = doc "oneX\ntwoX" (fun _ -> { from_ = 0; to_ = 4 }) in
  let ranges = [| cursor 4; cursor 9 |] in
  let plans =
    per_range active document ranges ~new_main:(cursor 5) (edit 3 4 "ZY")
  in
  check "replacement at equivalent secondary cursor"
    [|
      Some { edit = edit 3 4 "ZY"; selection_after = Some (cursor 5) };
      Some { edit = edit 8 9 "ZY"; selection_after = Some (cursor 10) };
    |]
    plans;
  let document = doc "oneXY\ntwoXY" (fun _ -> { from_ = 0; to_ = 5 }) in
  let plans =
    per_range active document [| cursor 5; cursor 11 |] (edit 3 4 "Z")
  in
  check "one unit before secondary cursor"
    (Some { edit = edit 9 10 "Z"; selection_after = None })
    plans.(1);
  let document = doc "oneX\ntwoY" (fun _ -> { from_ = 0; to_ = 4 }) in
  check "different replaced text is skipped" None
    (per_range active document ranges (edit 3 4 "Z")).(1)

let same_node_suppression () =
  let active, _ = start initial in
  let document = doc "oneXtwo" (fun _ -> { from_ = 0; to_ = 7 }) in
  let ranges = [| cursor 4; cursor 7 |] in
  check "same line fallback protects composition" None
    (per_range active document ranges (edit 4 4 "Y")).(1);
  let actual =
    per_range active document ranges ~new_main:(cursor 5)
      ~composition_span_after:{ from_ = 0; to_ = 8 } (edit 4 4 "Y")
  in
  check "post-edit composition span is converted to old coordinates" None
    actual.(1)

let ordinary_or_atomic_insert () =
  let document = doc "abcdefgh" (fun _ -> { from_ = 0; to_ = 8 }) in
  let ranges = [| { anchor = 1; head = 4 }; cursor 7 |] in
  check "reconstruct selection with unedited prefix and suffix"
    (Replace_selection (ascii "bZd"))
    (propose initial document ranges (edit 2 3 "Z"));
  let change = edit 0 0 "Z" in
  check "atomic branch places a negatively associated cursor"
    (Atomic_insert { edit = change; cursor_after = 1 })
    (propose initial document ranges ~atomic_boundary:0 change);
  check "read-only rejects normalized buffer edits" Ignore_read_only
    (plan_edit initial ~document ~read_only:true ~ranges ~main_index:0
       ~new_main:None ~composition_span_after:None ~atomic_boundary:None change)

let () =
  List.iter
    (fun test -> test ())
    [
      diff_units_and_bias;
      detect_selected_replacement;
      lifecycle_and_history;
      end_timing_and_key_routing;
      multiline_start_and_read_only;
      secondary_cursors;
      same_node_suppression;
      ordinary_or_atomic_insert;
    ];
  print_endline "composition and DOM change: 8 cases passed"
