(* Derived from copiedRange, doPaste, dragstart and dropText in
   CodeMirror view 6.44.2, src/input.ts (139478818ccfd18b2625d3b6a7e5449087065225). *)

open Codemirror_ml_state
open Codemirror_ml_view.Clipboard

let utf16 = Utf16.of_code_units
let ascii = Utf16.of_utf8
let same_text actual expected = assert (Utf16.equal actual expected)
let cursor = Selection_range.cursor
let range anchor head = Selection_range.range ~anchor head

let state_for ?(extensions = []) ?clock lines ranges main_index =
  let extensions =
    Extension.group
      (Facet.of_ Editor_state.allow_multiple_selections true :: extensions)
  in
  let doc = Change_set.Text (Text.of_lines lines) in
  let selection = Editor_selection.create ~main_index ranges in
  Editor_state.create ~doc ~selection ~extensions ?clock ()

let line_state ?extensions text = state_for ?extensions [ text ]
let separator value = Facet.of_ Editor_state.line_separator (ascii value)
let read_only = Facet.of_ Editor_state.read_only_facet true

let expect_transaction state transaction user_event ~scroll =
  assert (Transaction.start_state transaction == state);
  assert (
    Transaction.annotation transaction Transaction.user_event = Some user_event);
  assert (Transaction.is_user_event transaction user_event);
  assert (Transaction.scroll_into_view transaction = scroll)

let expect_document transaction lines =
  let doc = Editor_state.doc (Transaction.state transaction) in
  assert (Text.equal doc (Text.of_lines lines))

let expect_cursors transaction main_index expected =
  let selection = Transaction.new_selection transaction in
  assert (Editor_selection.main_index selection = main_index);
  let ranges = Editor_selection.ranges selection in
  assert (
    List.map
      (fun range ->
        assert (Selection_range.is_empty range);
        (Selection_range.head range, Selection_range.assoc range))
      ranges
    = expected)

let expect_paste state marker plain uri_list =
  match paste state ~marker (Clipboard_data { plain; uri_list }) with
  | Pasted transaction ->
      expect_transaction state transaction "input.paste" ~scroll:true;
      assert (Option.is_some (Transaction.selection transaction));
      transaction
  | _ -> failwith "expected paste transaction"

let expect_copy state action =
  match copy state ~owns_selection:true action with
  | Copied { text; marker; cut } -> (text, marker, cut)
  | Copy_unhandled -> failwith "expected clipboard write"

let cross_editor_linewise () =
  let source = line_state (ascii "abc") [ cursor 1 ] 0 in
  let original = cursor ~assoc:1 ~bidi_level:2 ~goal_column:8 2 in
  let target = line_state (ascii "def") [ cursor 1; original ] 1 in
  let text, marker, cut = expect_copy source Copy in
  assert (cut = None);
  same_text text (ascii "abc");
  let paste = expect_paste target marker (Some text) None in
  expect_document paste [ ascii "abc"; ascii "def" ];
  expect_cursors paste 1 [ (5, -1); (6, 1) ];
  let main = Editor_selection.main (Transaction.new_selection paste) in
  assert (Selection_range.bidi_level main = Some 2);
  assert (Selection_range.goal_column main = Some 8)

let paste_insertion_and_deletion_at_same_start () =
  let state = line_state (ascii "abcdef") [ cursor 1; range 3 1 ] 1 in
  let paste = complete_paste state ~marker:empty_marker (ascii "X\n") in
  expect_transaction state paste "input.paste" ~scroll:true;
  expect_document paste [ ascii "aXdef" ];
  expect_cursors paste 0 [ (1, -1); (2, -1) ]

let copy_cut_and_marker_lifecycle () =
  let first text state =
    assert (Editor_state.selection state |> Editor_selection.main_index = 1);
    same_text text (ascii "a||de");
    ascii "first"
  in
  let second text _ =
    same_text text (ascii "first");
    ascii "second"
  in
  let extensions =
    [
      separator "||";
      Facet.of_ clipboard_output_filter second;
      Precedence.high (Facet.of_ clipboard_output_filter first);
    ]
  in
  let make extensions =
    state_for ~extensions
      ~clock:(fun () -> 42.)
      [ ascii "abc"; ascii "de" ]
      [ range 1 0; cursor 2; range 4 6 ]
      1
  in
  let state = make extensions in
  assert (copy state ~owns_selection:false Cut = Copy_unhandled);
  let text, cleared_marker, cut = expect_copy state Cut in
  same_text text (ascii "second");
  let cut = Option.get cut in
  expect_transaction state cut "delete.cut" ~scroll:true;
  assert (Transaction.annotation cut Transaction.time = Some 42.);
  assert (Transaction.selection cut = None);
  expect_document cut [ ascii "bc"; ascii "" ];
  expect_cursors cut 1 [ (0, 1); (1, 0); (3, -1) ];
  let text, _, cut = expect_copy (make (read_only :: extensions)) Cut in
  same_text text (ascii "second");
  assert (cut = None);
  let empty_output = Facet.of_ clipboard_output_filter (fun _ _ -> ascii "") in
  let filtered = make [ empty_output ] in
  assert (copy filtered ~owns_selection:true Cut = Copy_unhandled);
  let target = line_state (ascii "abc") [ cursor 1 ] 0 in
  let ordinary =
    expect_paste target cleared_marker (Some (ascii "second")) None
  in
  (* A selected copy clears even a matching previous linewise marker. *)
  expect_document ordinary [ ascii "asecondbc" ];
  let filtered =
    line_state ~extensions:[ empty_output ] (ascii "abc") [ cursor 1 ] 0
  in
  let text, marker, cut = expect_copy filtered Copy in
  assert (Utf16.length text = 0 && cut = None);
  let linewise = expect_paste target marker (Some text) None in
  expect_document linewise [ ascii ""; ascii "abc" ]

let linewise_cut_and_custom_separator () =
  let extensions = [ separator "||" ] in
  let source =
    state_for ~extensions
      [ ascii "abc"; ascii "de" ]
      [ cursor 1; cursor 2; cursor 6 ]
      0
  in
  let text, marker, cut = expect_copy source Cut in
  same_text text (ascii "abc||de");
  let cut = Option.get cut in
  expect_transaction source cut "delete.cut" ~scroll:true;
  expect_document cut [ ascii "" ];
  expect_cursors cut 0 [ (0, 0) ];
  let target =
    state_for ~extensions [ ascii "123"; ascii "456" ] [ cursor 1; cursor 5 ] 1
  in
  let distributed = expect_paste target marker (Some text) None in
  expect_document distributed [ ascii "1abc23"; ascii "4de56" ];
  expect_cursors distributed 1 [ (4, -1); (10, -1) ];
  let raw_lf = complete_paste target ~marker:empty_marker (ascii "a\nb") in
  expect_document raw_lf [ ascii "1a\nb23"; ascii "4a\nb56" ];
  let lf_source =
    state_for
      [ ascii "A"; ascii "B"; ascii "C" ]
      [ cursor 0; cursor 2; cursor 4 ]
      0
  in
  let text, marker, _ = expect_copy lf_source Copy in
  let target =
    state_for [ ascii "12"; ascii "345" ] [ cursor 0; cursor 1; cursor 4 ] 2
  in
  let linewise = expect_paste target marker (Some text) None in
  expect_document linewise (List.map ascii [ "A"; "12"; "B"; "345" ]);
  expect_cursors linewise 2 [ (2, -1); (3, 0); (8, -1) ]

let paste_payload_and_utf16_distribution () =
  let first text _ =
    if Utf16.equal text (ascii "uri") then ascii "filter1" else text
  in
  let second text _ =
    if Utf16.equal text (ascii "filter1") then
      utf16 [| 0xd83d; 0xdca1; 0x0d; 0x0a; 0xd800 |]
    else text
  in
  let make extensions =
    line_state ~extensions (ascii "abcdef") [ range 1 2; range 3 4 ] 1
  in
  let state =
    make
      [
        Facet.of_ clipboard_input_filter first;
        Facet.of_ clipboard_input_filter second;
      ]
  in
  assert (paste state ~marker:empty_marker Clipboard_unavailable = Capture_paste);
  assert (
    paste (make [ read_only ]) ~marker:empty_marker Clipboard_unavailable
    = Paste_consumed);
  let uri = Some (ascii "uri") in
  let distributed = expect_paste state empty_marker (Some (ascii "")) uri in
  expect_document distributed
    [ utf16 [| 97; 0xd83d; 0xdca1; 99; 0xd800; 101; 102 |] ];
  expect_cursors distributed 1 [ (3, -1); (5, -1) ];
  let repeated =
    expect_paste state empty_marker (Some (ascii "x\r\ny\rz")) uri
  in
  expect_document repeated (List.map ascii [ "ax"; "y"; "zcx"; "y"; "zef" ]);
  expect_cursors repeated 1 [ (6, -1); (12, -1) ];
  let adjacent = line_state (ascii "abc") [ range 0 1; range 1 2 ] 1 in
  let empty = expect_paste adjacent empty_marker None None in
  expect_document empty [ ascii "c" ];
  expect_cursors empty 0 [ (0, 0) ];
  let live =
    line_state ~extensions:[ read_only ] (ascii "live") [ cursor 4 ] 0
  in
  let captured = complete_paste live ~marker:empty_marker (ascii "!") in
  expect_transaction live captured "input.paste" ~scroll:true;
  expect_document captured [ ascii "live!" ]

let drag_start_selects_and_maps_source () =
  let main = range 5 3 in
  let make extensions =
    line_state ~extensions (ascii "abcdef") [ range 0 1; main ] 1
  in
  let state =
    make
      [
        Facet.of_ clipboard_output_filter (fun text _ ->
            if Utf16.equal text (ascii "f") then ascii "moved" else text);
      ]
  in
  let drag =
    start_drag state
      ~draggable_widget:(Some { from = 2; to_ = 4 })
      ~transfer_available:true
  in
  assert (Selection_range.anchor drag.source = 5);
  assert (Selection_range.head drag.source = 3);
  same_text (Option.get drag.transfer_text) (ascii "de");
  let widget =
    start_drag state
      ~draggable_widget:(Some { from = 5; to_ = 6 })
      ~transfer_available:true
  in
  assert (
    Selection_range.from widget.source = 5
    && Selection_range.to_ widget.source = 6);
  assert (Selection_range.is_undirectional widget.source);
  same_text (Option.get widget.transfer_text) (ascii "moved");
  let unavailable =
    start_drag
      (make
         [
           Facet.of_ clipboard_output_filter (fun _ _ ->
               failwith "unexpected drag output filter");
         ])
      ~draggable_widget:(Some { from = 1; to_ = 3 })
      ~transfer_available:false
  in
  assert (
    Selection_range.from unavailable.source = 1
    && Selection_range.to_ unavailable.source = 3);
  assert (unavailable.transfer_text = None);
  let change =
    Editor_state.update state
      [
        Transaction.spec
          ~changes:
            (Change_set.Edit
               {
                 from = 3;
                 to_ = None;
                 insert = Some (Change_set.String (ascii "!"));
               })
          ();
      ]
  in
  let source =
    map_drag_source drag.source (Change_set.desc (Transaction.changes change))
  in
  assert (Selection_range.anchor source = 6 && Selection_range.head source = 4);
  let live = Transaction.state change in
  match
    drop live
      ~position:(fun () -> 0)
      ~local_source:(Some source)
      ~move:(fun () -> true)
      (Transfer { text = drag.transfer_text; files = [] })
  with
  | Dropped transaction ->
      expect_transaction live transaction "move.drop" ~scroll:false;
      expect_document transaction [ ascii "deabc!f" ]
  | _ -> failwith "expected a move using the remapped drag source"

let direct_drop_mapping () =
  let source = range 1 4 in
  let state = line_state (ascii "abcdef") [ source ] 0 in
  let text = utf16 [| 0xd83d; 0xdca1; 0x21 |] in
  let transfer = Transfer { text = Some text; files = [] } in
  let expect_drop pos local_source move event prefix suffix anchor head =
    match drop state ~position:(fun () -> pos) ~local_source ~move transfer with
    | Dropped transaction ->
        expect_transaction state transaction event ~scroll:false;
        expect_document transaction
          [ Utf16.concat [ ascii prefix; text; ascii suffix ] ];
        let selection = Option.get (Transaction.selection transaction) in
        let main = Editor_selection.main selection in
        assert (Selection_range.anchor main = anchor);
        assert (Selection_range.head main = head)
    | _ -> failwith "expected a text drop"
  in
  List.iter
    (fun (pos, prefix, suffix, anchor, head) ->
      expect_drop pos (Some source)
        (fun () -> true)
        "move.drop" prefix suffix anchor head)
    [
      (0, "", "aef", 0, 3);
      (1, "a", "ef", 1, 1);
      (2, "a", "ef", 1, 1);
      (4, "a", "ef", 1, 4);
      (5, "ae", "f", 2, 5);
    ];
  expect_drop 2 (Some source) (fun () -> false) "input.drop" "ab" "cdef" 2 5;
  expect_drop 2 None
    (fun () -> failwith "external drop consulted move policy")
    "input.drop" "ab" "cdef" 2 5

let drop_payload_and_delayed_files () =
  let source = range 1 2 in
  let make extensions = line_state ~extensions (ascii "abc") [ source ] 0 in
  let state = make [] in
  let deferred state transfer =
    drop state
      ~position:(fun () -> failwith "unexpected hit test")
      ~local_source:(Some source)
      ~move:(fun () -> failwith "unexpected move policy")
      transfer
  in
  let readonly = make [ read_only ] in
  let empty = Transfer { text = Some (ascii ""); files = [] } in
  assert (deferred readonly No_transfer = Drop_unhandled);
  assert (deferred readonly empty = Drop_consumed);
  assert (deferred state empty = Drop_unhandled);
  assert (deferred state (Transfer { text = None; files = [] }) = Drop_unhandled);
  let text = Some (ascii "ignored") in
  let filtered =
    make [ Facet.of_ clipboard_input_filter (fun _ _ -> ascii "") ]
  in
  assert (deferred filtered (Transfer { text; files = [] }) = Drop_consumed);
  let files = [ "first"; "binary"; "failed"; "empty"; "last" ] in
  assert (deferred state (Transfer { text; files }) = Read_files files);
  let control_pair = utf16 [| 8; 0x1f |] in
  let text_with_controls = utf16 [| 8; 0x0a; 0x1f |] in
  let input_filter text state =
    assert (Editor_state.read_only state);
    assert (Utf16.to_code_units text = [| 97; 124; 124; 124; 124; 8; 10; 31 |]);
    text
  in
  let live =
    line_state
      ~extensions:
        [
          read_only;
          separator "||";
          Facet.of_ clipboard_input_filter input_filter;
        ]
      (ascii "abcdefgh")
      [ cursor 4 ]
      0
  in
  let transaction =
    complete_file_drop live
      ~position:(fun () -> 7)
      [
        Some (ascii "a");
        Some control_pair;
        None;
        Some (ascii "");
        Some text_with_controls;
      ]
    |> Option.get
  in
  expect_transaction live transaction "input.drop" ~scroll:false;
  expect_document transaction
    [ ascii "abcdefga"; ascii ""; Utf16.append text_with_controls (ascii "h") ];
  let selection =
    Editor_selection.main (Transaction.new_selection transaction)
  in
  assert (
    Selection_range.anchor selection = 7 && Selection_range.head selection = 13);
  assert (
    complete_file_drop state
      ~position:(fun () -> failwith "empty drop hit-tested")
      [ None; Some control_pair ]
    = None)

let () =
  cross_editor_linewise ();
  paste_insertion_and_deletion_at_same_start ();
  copy_cut_and_marker_lifecycle ();
  linewise_cut_and_custom_separator ();
  paste_payload_and_utf16_distribution ();
  drag_start_selects_and_maps_source ();
  direct_drop_mapping ();
  drop_payload_and_delayed_files ();
  print_endline "8 clipboard and drag/drop transaction fixture groups passed"
