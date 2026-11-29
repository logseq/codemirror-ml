open Codemirror_ml_view
open Clipboard

let utf16 units =
  match Text.of_utf16 units with
  | Ok text -> text
  | Error _ -> failwith "invalid fixture text"

let ascii value =
  utf16 (Array.init (String.length value) (fun i -> Char.code value.[i]))

let span from to_ = { from; to_ }

let editor_for texts ranges main_index =
  let rec indexed from = function
    | [] -> []
    | text :: rest ->
        let to_ = from + Text.length text in
        { span = span from to_; text } :: indexed (to_ + 1) rest
  in
  let lines = indexed 0 texts in
  let length = (List.hd (List.rev lines)).span.to_ in
  let units =
    texts
    |> List.map (fun text -> Array.map Option.some (Text.to_utf16 text))
    |> List.mapi (fun i line ->
        if i = 0 then [ line ] else [ [| None |]; line ])
    |> List.concat |> Array.concat
  in
  let document =
    {
      length;
      line_at =
        (fun pos -> List.find (fun (line : line) -> pos <= line.span.to_) lines);
      slice =
        (fun ~separator ~from ~to_ ->
          let separator = Array.to_list (Text.to_utf16 separator) in
          Array.sub units from (to_ - from)
          |> Array.to_list
          |> List.concat_map (function
            | None -> separator
            | Some unit -> [ unit ])
          |> Array.of_list |> utf16);
    }
  in
  {
    document;
    selection = { ranges; main_index };
    line_separator = None;
    read_only = false;
    input_filters = [];
    output_filters = [];
  }

let line_editor text = editor_for [ text ]
let equal_text actual expected = Text.to_utf16 actual = Text.to_utf16 expected
let same_text actual expected = assert (equal_text actual expected)

let expect_paste editor marker plain uri_list =
  match paste editor ~marker (Clipboard_data { plain; uri_list }) with
  | Pasted transaction ->
      assert (
        transaction.scroll_into_view && not transaction.focus_before_dispatch);
      assert (user_event_name transaction.user_event = "input.paste");
      transaction
  | _ -> failwith "expected paste transaction"

let expect_edits transaction expected =
  let actual =
    List.map
      (fun (edit : edit) ->
        let insert = edit.insert in
        let units = List.map Text.to_utf16 insert.lines in
        assert (
          insert.length
          = List.fold_left (fun n line -> n + Array.length line + 1) (-1) units);
        (edit.span, units))
      transaction.edits
  in
  assert (
    actual
    = List.map
        (fun (span, texts) -> (span, List.map Text.to_utf16 texts))
        expected)

let expect_copy editor action =
  match copy editor ~owns_selection:true action with
  | Copied { text; marker; cut } -> (text, marker, cut)
  | Copy_unhandled -> failwith "expected clipboard write"

(* Derived from doPaste and copiedRange in view input.ts at 8a90c7f. *)
let cross_editor_linewise () =
  let source = line_editor (ascii "abc") [ span 1 1 ] 0 in
  let target = line_editor (ascii "def") [ span 1 1; span 2 2 ] 1 in
  let payload, marker =
    match copy source ~owns_selection:true Copy with
    | Copied { text; marker; cut = None } -> (text, marker)
    | _ -> failwith "expected a linewise copy"
  in
  same_text payload (ascii "abc");
  match
    paste target ~marker
      (Clipboard_data { plain = Some payload; uri_list = None })
  with
  | Pasted { edits = [ { span = at; insert } ]; selection; user_event; _ } ->
      assert (at = span 0 0);
      assert (insert.length = 4);
      assert (List.map Text.to_utf16 insert.lines = [ [| 97; 98; 99 |]; [||] ]);
      assert (
        selection
        = Set_cursors
            {
              cursors =
                [ After_paste 5; Mapped_cursor { pos = 6; source_index = 1 } ];
              main_index = 1;
            });
      assert (user_event = Input_paste)
  | _ -> failwith "expected an insert above the target line"

let paste_insertion_and_deletion_at_same_start () =
  let editor = line_editor (ascii "abcdef") [ span 1 1; span 1 3 ] 1 in
  let transaction = complete_paste editor ~marker:empty_marker (ascii "X\n") in
  assert (
    transaction.selection
    = Set_cursors { cursors = [ After_paste 1; After_paste 2 ]; main_index = 0 })

let copy_cut_and_marker_lifecycle () =
  let separator = ascii "||" in
  let base =
    editor_for [ ascii "abc"; ascii "de" ] [ span 0 1; span 2 2; span 4 6 ] 1
  in
  let editor =
    {
      base with
      line_separator = Some separator;
      output_filters =
        [
          (fun text ->
            if equal_text text (ascii "a||de") then ascii "first" else text);
          (fun text ->
            if equal_text text (ascii "first") then ascii "second" else text);
        ];
    }
  in
  assert (copy editor ~owns_selection:false Cut = Copy_unhandled);
  let text, cleared_marker, cut = expect_copy editor Cut in
  same_text text (ascii "second");
  let cut = Option.get cut in
  expect_edits cut [ (span 0 1, [ ascii "" ]); (span 4 6, [ ascii "" ]) ];
  assert (
    cut.selection = Map_existing
    && cut.scroll_into_view
    && not cut.focus_before_dispatch);
  assert (user_event_name cut.user_event = "delete.cut");
  let text, _, cut = expect_copy { editor with read_only = true } Cut in
  same_text text (ascii "second");
  assert (cut = None);
  let empty_filter _ = ascii "" in
  let filtered = { editor with output_filters = [ empty_filter ] } in
  assert (copy filtered ~owns_selection:true Cut = Copy_unhandled);
  let cursor = line_editor (ascii "abc") [ span 1 1 ] 0 in
  let ordinary =
    expect_paste cursor cleared_marker (Some (ascii "second")) None
  in
  expect_edits ordinary [ (span 1 1, [ ascii "second" ]) ];
  let text, marker, cut =
    expect_copy { cursor with output_filters = [ empty_filter ] } Copy
  in
  assert (Text.length text = 0 && cut = None);
  let linewise = expect_paste cursor marker (Some text) None in
  expect_edits linewise [ (span 0 0, [ ascii ""; ascii "" ]) ]

let linewise_cut_and_custom_separator () =
  let source =
    editor_for [ ascii "abc"; ascii "de" ] [ span 1 1; span 2 2; span 6 6 ] 0
  in
  let source = { source with line_separator = Some (ascii "||") } in
  let text, marker, cut = expect_copy source Cut in
  same_text text (ascii "abc||de");
  expect_edits (Option.get cut)
    [ (span 0 4, [ ascii "" ]); (span 4 6, [ ascii "" ]) ];
  let target =
    editor_for [ ascii "123"; ascii "456" ] [ span 1 1; span 5 5 ] 1
  in
  let target = { target with line_separator = source.line_separator } in
  let distributed = expect_paste target marker (Some text) None in
  expect_edits distributed
    [ (span 1 1, [ ascii "abc" ]); (span 5 5, [ ascii "de" ]) ];
  let raw_lf = complete_paste target ~marker:empty_marker (ascii "a\nb") in
  expect_edits raw_lf
    [ (span 1 1, [ ascii "a\nb" ]); (span 5 5, [ ascii "a\nb" ]) ];
  let lf_source =
    editor_for
      [ ascii "A"; ascii "B"; ascii "C" ]
      [ span 0 0; span 2 2; span 4 4 ]
      0
  in
  let text, marker, _ = expect_copy lf_source Copy in
  let target =
    editor_for [ ascii "12"; ascii "345" ] [ span 0 0; span 1 1; span 4 4 ] 2
  in
  let linewise = expect_paste target marker (Some text) None in
  expect_edits linewise
    [ (span 0 0, [ ascii "A"; ascii "" ]); (span 3 3, [ ascii "B"; ascii "" ]) ];
  assert (
    linewise.selection
    = Set_cursors
        {
          cursors =
            [
              After_paste 2;
              Mapped_cursor { pos = 3; source_index = 1 };
              After_paste 8;
            ];
          main_index = 2;
        })

let paste_payload_and_utf16_distribution () =
  let editor = line_editor (ascii "abcdef") [ span 1 2; span 3 4 ] 1 in
  assert (
    paste editor ~marker:empty_marker Clipboard_unavailable = Capture_paste);
  assert (
    paste
      { editor with read_only = true }
      ~marker:empty_marker Clipboard_unavailable
    = Paste_consumed);
  let editor =
    {
      editor with
      input_filters =
        [
          (fun text ->
            if equal_text text (ascii "uri") then ascii "filter1" else text);
          (fun text ->
            if equal_text text (ascii "filter1") then
              utf16 [| 0xd83d; 0xdca1; 0x0d; 0x0a; 0xd800 |]
            else text);
        ];
    }
  in
  let uri = Some (ascii "uri") in
  let transaction = expect_paste editor empty_marker (Some (ascii "")) uri in
  expect_edits transaction
    [
      (span 1 2, [ utf16 [| 0xd83d; 0xdca1 |] ]);
      (span 3 4, [ utf16 [| 0xd800 |] ]);
    ];
  assert (
    transaction.selection
    = Set_cursors { cursors = [ After_paste 3; After_paste 5 ]; main_index = 1 });
  let transaction =
    expect_paste editor empty_marker (Some (ascii "x\r\ny\rz")) uri
  in
  let all_lines = [ ascii "x"; ascii "y"; ascii "z" ] in
  expect_edits transaction [ (span 1 2, all_lines); (span 3 4, all_lines) ];
  assert (
    transaction.selection
    = Set_cursors
        { cursors = [ After_paste 6; After_paste 12 ]; main_index = 1 });
  let adjacent = line_editor (ascii "abc") [ span 0 1; span 1 2 ] 1 in
  let transaction = expect_paste adjacent empty_marker None None in
  expect_edits transaction
    [ (span 0 1, [ ascii "" ]); (span 1 2, [ ascii "" ]) ];
  assert (
    transaction.selection
    = Set_cursors { cursors = [ Merged_cursor 0 ]; main_index = 0 })

let drag_start_selects_source () =
  let base = line_editor (ascii "abcdef") [ span 0 1; span 3 5 ] 1 in
  let editor =
    {
      base with
      output_filters =
        [
          (fun text ->
            if equal_text text (ascii "f") then ascii "moved" else text);
        ];
    }
  in
  let drag =
    start_drag editor
      ~draggable_widget:(Some (span 2 4))
      ~transfer_available:true
  in
  assert (drag.source = span 3 5);
  same_text (Option.get drag.transfer_text) (ascii "de");
  let drag =
    start_drag editor
      ~draggable_widget:(Some (span 5 6))
      ~transfer_available:true
  in
  assert (drag.source = span 5 6);
  same_text (Option.get drag.transfer_text) (ascii "moved");
  let editor =
    {
      editor with
      output_filters = [ (fun _ -> failwith "unexpected drag output filter") ];
    }
  in
  let filtered =
    start_drag editor
      ~draggable_widget:(Some (span 1 3))
      ~transfer_available:false
  in
  assert (filtered.source = span 1 3 && filtered.transfer_text = None)

let direct_drop_mapping () =
  let editor = line_editor (ascii "abcdef") [ span 1 4 ] 0 in
  let source = span 1 4 in
  let text = utf16 [| 0xd83d; 0xdca1; 0x21 |] in
  let transfer = Transfer { text = Some text; files = [] } in
  List.iter
    (fun (pos, insertion, anchor, head) ->
      match
        drop editor
          ~position:(fun () -> pos)
          ~local_source:(Some source)
          ~move:(fun () -> true)
          transfer
      with
      | Dropped transaction ->
          let deletion = (source, [ ascii "" ]) in
          let addition = (span insertion insertion, [ text ]) in
          let edits =
            if pos < source.from then [ addition; deletion ]
            else [ deletion; addition ]
          in
          expect_edits transaction edits;
          assert (transaction.selection = Select_drop { anchor; head });
          assert (
            transaction.focus_before_dispatch
            && not transaction.scroll_into_view);
          assert (user_event_name transaction.user_event = "move.drop")
      | _ -> failwith "expected direct local move")
    [ (0, 0, 0, 3); (1, 4, 1, 1); (2, 4, 1, 1); (4, 4, 1, 4); (5, 5, 2, 5) ];
  let copy local_source move =
    match drop editor ~position:(fun () -> 2) ~local_source ~move transfer with
    | Dropped transaction ->
        expect_edits transaction [ (span 2 2, [ text ]) ];
        assert (transaction.selection = Select_drop { anchor = 2; head = 5 });
        assert (user_event_name transaction.user_event = "input.drop")
    | _ -> failwith "expected direct copy"
  in
  copy (Some source) (fun () -> false);
  copy None (fun () -> failwith "external drop consulted move policy")

let drop_payload_and_delayed_files () =
  let editor = line_editor (ascii "abc") [ span 1 2 ] 0 in
  let deferred editor transfer =
    drop editor
      ~position:(fun () -> failwith "unexpected hit test")
      ~local_source:(Some (span 1 2))
      ~move:(fun () -> failwith "unexpected move policy")
      transfer
  in
  let readonly = { editor with read_only = true } in
  let empty = Transfer { text = Some (ascii ""); files = [] } in
  assert (deferred readonly No_transfer = Drop_unhandled);
  assert (deferred readonly empty = Drop_consumed);
  assert (deferred editor empty = Drop_unhandled);
  assert (
    deferred editor (Transfer { text = None; files = [] }) = Drop_unhandled);
  let text = Some (ascii "ignored") in
  let filtered = { editor with input_filters = [ (fun _ -> ascii "") ] } in
  assert (deferred filtered (Transfer { text; files = [] }) = Drop_consumed);
  let files = [ "first"; "binary"; "failed"; "empty"; "last" ] in
  assert (deferred editor (Transfer { text; files }) = Read_files files);
  let live = line_editor (ascii "abcdefgh") [ span 4 4 ] 0 in
  let control_pair = utf16 [| 8; 0x1f |] in
  let text_with_controls = utf16 [| 8; 0x0a; 0x1f |] in
  let expected_last = text_with_controls in
  let live =
    {
      live with
      read_only = true;
      line_separator = Some (ascii "||");
      input_filters =
        [
          (fun text ->
            assert (Text.to_utf16 text = [| 97; 124; 124; 124; 124; 8; 10; 31 |]);
            text);
        ];
    }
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
  expect_edits transaction
    [ (span 7 7, [ ascii "a"; ascii ""; expected_last ]) ];
  assert (transaction.user_event = Input_drop);
  assert (transaction.selection = Select_drop { anchor = 7; head = 13 });
  assert (
    complete_file_drop editor
      ~position:(fun () -> failwith "empty drop hit-tested")
      [ None; Some control_pair ]
    = None)

let () =
  cross_editor_linewise ();
  paste_insertion_and_deletion_at_same_start ();
  copy_cut_and_marker_lifecycle ();
  linewise_cut_and_custom_separator ();
  paste_payload_and_utf16_distribution ();
  drag_start_selects_source ();
  direct_drop_mapping ();
  drop_payload_and_delayed_files ();
  print_endline "8 clipboard and drag/drop fixture groups passed"
