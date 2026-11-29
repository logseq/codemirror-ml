open Codemirror_ml_view.Input
open Codemirror_ml_view.Domchange
module State = Codemirror_ml_state
module Editor = State.Editor_state
module Facet = State.Facet
module Change = State.Change_set
module Range = State.Selection_range
module Selection = State.Editor_selection
module Text = State.Text
module Transaction = State.Transaction
module Utf16 = State.Utf16

let check label expected actual = if actual <> expected then failwith label

let ascii s =
  of_code_units (Array.init (String.length s) (fun i -> Char.code s.[i]))

let cursor pos = Range.cursor pos
let range anchor head = Range.range ~anchor head
let text s = Text.of_string (ascii s)

let check_text label expected actual =
  if not (Text.equal (text expected) actual) then failwith label

let start ?(read_only = false) ?(selection = Selection.single 0)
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
      ~new_text:(ascii after) ~main:(range anchor head) ~type_over Start
  in
  let replacement from_ to_ inserted =
    Some { replaced = { from_; to_ }; inserted = text inserted }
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
  let selection = Selection.create [ range 6 1; cursor 7; range 9 10 ] in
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
    line_separator = None;
    slice = (fun ~from_ ~to_ -> ascii (String.sub text from_ (to_ - from_)));
  }

let edit from_ to_ inserted =
  { replaced = { from_; to_ }; inserted = text inserted }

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
  let ranges = [| range 1 4; cursor 7 |] in
  check "reconstruct selection with unedited prefix and suffix"
    (Replace_selection (text "bZd"))
    (propose initial document ranges (edit 2 3 "Z"));
  let change = edit 0 0 "Z" in
  check "atomic branch places a negatively associated cursor"
    (Atomic_insert { edit = change; cursor_after = 1 })
    (propose initial document ranges ~atomic_boundary:0 change);
  check "read-only rejects normalized buffer edits" Ignore_read_only
    (plan_edit initial ~document ~read_only:true ~ranges ~main_index:0
       ~new_main:None ~composition_span_after:None ~atomic_boundary:None change)

let editor ?(extensions = State.Extension.empty)
    ?(selection = Selection.single 0) source =
  Editor.create ~doc:(Change.String (ascii source)) ~selection ~extensions ()

let multi = Facet.of_ Editor.allow_multiple_selections true
let heads selection = List.map Range.head (Selection.ranges selection)

let apply ?handle ?(now_ms = 10.) ?new_main ?composition_span_after
    ?atomic_boundary input state edit =
  apply_edit ?handle input ~state ~now_ms ~new_main ~composition_span_after
    ~atomic_boundary edit

let expect_transaction (input, tr) = (input, Option.get tr)

let check_event expected tr =
  check "user event" (Some expected)
    (Transaction.annotation tr Transaction.user_event)

let observed_edit ?(preference = Start) state ~from ~to_ normalized =
  detect_state_edit state ~from ~to_ ~new_text:normalized ~type_over:false
    preference
  |> Option.get

let normalized_dom_transactions () =
  (* webtest-domchange.ts, from the normalized region and selection onward. *)
  let foo = editor ~selection:(Selection.single 2) "foo" in
  let edit = observed_edit foo ~preference:End ~from:0 ~to_:3 (ascii "fo") in
  let _, tr = apply initial foo edit |> expect_transaction in
  check_text "ambiguous backspace text" "fo" (Transaction.new_doc tr);
  check "ambiguous backspace cursor" [ 1 ]
    (heads (Transaction.new_selection tr));
  check_event "input.type" tr;
  check "typing scrolls" true (Transaction.scroll_into_view tr);
  let crlf = Facet.of_ Editor.line_separator (ascii "\r\n") in
  let editor = editor ~extensions:crlf "abc" in
  let normalized =
    Utf16.concat [ ascii "ab"; line_break_placeholder; ascii "c" ]
  in
  let edit = observed_edit editor ~from:0 ~to_:3 normalized in
  let _, tr =
    apply ~new_main:(cursor 3) initial editor edit |> expect_transaction
  in
  check "CRLF structural length" 4 (Text.length (Transaction.new_doc tr));
  check "CRLF rendered text" (ascii "ab\r\nc")
    (Editor.slice_doc (Transaction.state tr) ());
  check "CRLF cursor" [ 3 ] (heads (Transaction.new_selection tr));
  let isolated_surrogate = of_code_units [| 0xd800 |] in
  let editor =
    Editor.create ~doc:(Change.String isolated_surrogate)
      ~selection:(Selection.single 1) ()
  in
  let normalized = of_code_units [| 0xd800; 0x78; 0xdfff |] in
  let edit = observed_edit editor ~from:0 ~to_:1 normalized in
  let _, tr = apply initial editor edit |> expect_transaction in
  check "lone surrogates survive edits" [| 0xd800; 0x78; 0xdfff |]
    (to_code_units (Text.to_string (Transaction.new_doc tr)))

let multi_selection_replacement () =
  let state =
    editor ~extensions:multi
      ~selection:
        (Selection.create ~main_index:1 [ cursor 0; range 6 1; cursor 7 ])
      "foo\nbar"
  in
  let edit = observed_edit state ~from:0 ~to_:7 (ascii "fo--ar") in
  let _, tr = apply initial state edit |> expect_transaction in
  let upstream =
    Editor.update state
      [ Editor.replace_selection state (Change.Text (text "o--a")) ]
  in
  check_text "replacement preserves selected prefix and suffix" "o--afo--aro--a"
    (Transaction.new_doc tr);
  check "selection and association agree with State.replace_selection" true
    (Selection.equal ~include_assoc:true
       (Transaction.new_selection tr)
       (Transaction.new_selection upstream)
       ());
  check "main cursor remains second" 1
    (Selection.main_index (Transaction.new_selection tr))

let composition_transactions () =
  (* webtest-composition.ts, normalized edits and selection observations. *)
  let source =
    editor ~extensions:multi
      ~selection:(Selection.create [ cursor 3; cursor 7 ])
      "one\ntwo"
  in
  let input, _ =
    begin_or_update initial ~state:source ~main_spans_line_blocks:false
  in
  let input, first =
    apply ~new_main:(cursor 4) input source (edit 3 3 "X") |> expect_transaction
  in
  check_event "input.type.compose.start" first;
  check_text "first mirrored composition" "oneX\ntwoX"
    (Transaction.new_doc first);
  check "first mirrored cursors" [ 4; 9 ]
    (heads (Transaction.new_selection first));
  let input, second =
    apply ~new_main:(cursor 5) input (Transaction.state first) (edit 4 4 "Y")
    |> expect_transaction
  in
  check_event "input.type.compose" second;
  let _, third =
    apply input (Transaction.state second) (edit 3 4 "Z") |> expect_transaction
  in
  check_text "composition before both cursors" "oneZY\ntwoZY"
    (Transaction.new_doc third);
  check "mapped cursor when host provides no new selection" [ 5; 11 ]
    (heads (Transaction.new_selection third));
  let same_node =
    editor ~extensions:multi
      ~selection:(Selection.create [ cursor 3; cursor 6 ])
      "onetwo"
  in
  let input, _ =
    begin_or_update initial ~state:same_node ~main_spans_line_blocks:false
  in
  let _, single =
    apply ~new_main:(cursor 5) input same_node (edit 3 3 "XY")
    |> expect_transaction
  in
  check_text "shared node suppresses mirroring" "oneXYtwo"
    (Transaction.new_doc single);
  check "untouched cursor follows insertion" [ 5; 8 ]
    (heads (Transaction.new_selection single));
  let adjacent =
    editor ~extensions:multi
      ~selection:(Selection.create [ cursor 1; cursor 4; cursor 5 ])
      "aa\naa"
  in
  let input, _ =
    begin_or_update initial ~state:adjacent ~main_spans_line_blocks:false
  in
  let _, tr = apply input adjacent (edit 0 1 "XY") |> expect_transaction in
  let spec =
    Editor.change_by_range adjacent (fun range ->
        let to_ = Range.head range in
        let changes =
          Change.Edit
            {
              from = to_ - 1;
              to_ = Some to_;
              insert = Some (Change.Text (text "XY"));
            }
        in
        let range =
          Range.map range (Change.desc (Editor.changes adjacent changes))
        in
        { Editor.range; changes = Some changes; effects = [] })
  in
  let expected = Editor.update adjacent [ spec ] in
  check_text "adjacent secondary edits compose" "XYa\nXYXY"
    (Transaction.new_doc tr);
  check "adjacent edits keep State mapping at shared boundaries" true
    (Selection.equal ~include_assoc:true
       (Transaction.new_selection tr)
       (Transaction.new_selection expected)
       ());
  let overlap =
    editor ~extensions:multi
      ~selection:
        (Selection.create ~main_index:1
           [ cursor 2; cursor 13; range 18 17; cursor 19 ])
      "aaaa\naaaa\naaaa\naaaa"
  in
  let input, _ =
    begin_or_update initial ~state:overlap ~main_spans_line_blocks:false
  in
  let _, tr = apply input overlap (edit 11 14 "b") |> expect_transaction in
  let ranges = Selection.ranges (Transaction.new_selection tr) in
  check "a replaced reversed selection preserves State's independent endpoints"
    [ (0, 0); (9, 9); (13, 12); (13, 13) ]
    (List.map (fun range -> (Range.from range, Range.to_ range)) ranges)

let composition_start_end_and_handlers () =
  let source =
    editor ~extensions:multi
      ~selection:(Selection.create [ range 4 1; range 5 6 ])
      "abc\ndef"
  in
  let input, directives =
    begin_or_update initial ~state:source ~main_spans_line_blocks:true
  in
  let tr = List.hd directives |> directive_transaction source |> Option.get in
  check_event "input" tr;
  check_text "multiline composition predelete" "adf" (Transaction.new_doc tr);
  check "predelete selection is mapped" [ 1; 2 ]
    (heads (Transaction.new_selection tr));
  let source = Transaction.state tr in
  let handler _ ~default:_ = true in
  let next, handled = apply ~handle:handler input source (edit 1 1 "!") in
  check "handler takes dispatch" None handled;
  check "handled edit still marks composition active" true (composing next);
  let handler _ ~default =
    let first = default () in
    check "default is memoized for input handlers" true (first == default ());
    check_event "input.type.compose.start" first;
    false
  in
  let input, tr =
    apply ~handle:handler next source (edit 1 1 "!") |> expect_transaction
  in
  check_event "input.type.compose.start" tr;
  let ended =
    state input
      (End_observed
         { now_ms = 10.; pending_changes = true; android_chrome = false })
  in
  let ended, late =
    apply ~now_ms:11. ended (Transaction.state tr) (edit 1 2 "X")
    |> expect_transaction
  in
  check_event "input.type.compose" late;
  check "last queued transaction consumes the pending flag" false
    (has_pending_change ended);
  let locked =
    editor ~extensions:(Facet.of_ Editor.read_only_facet true) "abc"
  in
  check "read-only leaves composition and transaction untouched" (initial, None)
    (apply initial locked (edit 1 2 "x"))

let atomic_and_selection_only () =
  let source = editor ~selection:(Selection.single 2) "abXYcd" in
  let _, tr =
    apply ~atomic_boundary:4 initial source (edit 4 4 "!") |> expect_transaction
  in
  check_text "edit next to atom" "abXY!cd" (Transaction.new_doc tr);
  let range = Selection.main (Transaction.new_selection tr) in
  check "cursor after atomic edit" (5, -1) (Range.head range, Range.assoc range);
  let observed = Selection.single 3 in
  let select = selection_transaction source ~editable:true in
  check "editable background observations are ignored" None
    (select ~has_focus:false ~recent_origin:None observed);
  check "equal head and anchor are ignored" None
    (select ~has_focus:true ~recent_origin:None (Editor.selection source));
  let tr =
    select ~has_focus:true ~recent_origin:(Some Keyboard) observed |> Option.get
  in
  check_event "select" tr;
  check "recent keyboard selection scrolls" true
    (Transaction.scroll_into_view tr);
  let tr =
    selection_transaction
      ~skip_pointer_atoms:(fun _ -> Selection.single 4)
      source ~editable:true ~has_focus:true ~recent_origin:(Some Pointer)
      observed
    |> Option.get
  in
  check_event "select.pointer" tr;
  check "pointer selection is adjusted by host" [ 4 ]
    (heads (Transaction.new_selection tr));
  check "pointer selection does not scroll" false
    (Transaction.scroll_into_view tr)

let composition_history () =
  let module History = Codemirror_ml_commands.State_history in
  let now = ref 10. in
  let state =
    Editor.create
      ~doc:(Change.String (ascii "one\ntwo"))
      ~selection:(Selection.single 3) ~extensions:(History.history ())
      ~clock:(fun () -> !now)
      ()
  in
  let begin_ input state =
    fst (begin_or_update input ~state ~main_spans_line_blocks:false)
  in
  let insert input state pos =
    let input, tr =
      apply ~now_ms:!now
        ~new_main:(cursor (pos + 1))
        input state
        (edit pos pos (if pos = 9 then "." else "!"))
      |> expect_transaction
    in
    (input, Transaction.state tr)
  in
  let input, first = insert (begin_ initial state) state 3 in
  now := 1010.;
  let input, first = insert input first 4 in
  let input, _ =
    reduce input
      (End_observed
         { now_ms = !now; pending_changes = false; android_chrome = false })
  in
  now := 1011.;
  let next_selection = Selection.single 9 in
  let observation =
    selection_transaction first ~editable:true ~has_focus:true
      ~recent_origin:None next_selection
    |> Option.get
  in
  let first = Transaction.state observation in
  let _, finished = insert (begin_ input first) first 9 in
  check_text "both compositions finish" "one!!\ntwo." (Editor.doc finished);
  let undo state = History.undo state |> Option.get |> Transaction.state in
  let undone_second = undo finished in
  check_text "rapid restart on another line gets its own undo" "one!!\ntwo"
    (Editor.doc undone_second);
  check "undo restores the second composition's start selection" [ 9 ]
    (heads (Editor.selection undone_second));
  let undone_first = undo undone_second in
  check_text "composition updates share undo even past the normal delay"
    "one\ntwo" (Editor.doc undone_first);
  check "undo restores the first composition's start selection" [ 3 ]
    (heads (Editor.selection undone_first));
  check "undo depth is two" true (Option.is_none (History.undo undone_first))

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
      normalized_dom_transactions;
      multi_selection_replacement;
      composition_transactions;
      composition_start_end_and_handlers;
      atomic_and_selection_only;
      composition_history;
    ];
  print_endline "composition and DOM change: 14 cases passed"
