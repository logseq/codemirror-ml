open Codemirror_merge
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Editor = View.Editor_view
module Editor_state = State.Editor_state
module Transaction = State.Transaction

let check condition label = if not condition then failwith label

let ok = function
  | Ok () -> ()
  | Error Editor.Update_in_progress -> failwith "view update in progress"
  | Error (Editor.Transaction_start_mismatch index) ->
      failwith ("transaction start mismatch " ^ string_of_int index)

let config ?selection ?(extensions = State.Extension.empty) text :
    Mergeview.editor_config =
  {
    doc = Some (State.Change_set.String (Utf16.of_utf8 text));
    selection;
    extensions;
  }

let doc view = Editor_state.doc (Editor.state view)

let contents view =
  Editor_state.slice_doc (Editor.state view) () |> State.Utf16.to_utf8

let edit from to_ text =
  State.Change_set.Edit
    { from; to_ = Some to_; insert = Some (String (Utf16.of_utf8 text)) }

let transaction view from to_ text =
  Editor_state.update (Editor.state view)
    [ Transaction.spec ~changes:(edit from to_ text) () ]

let synchronizes_batches_and_reverts_logical_sides () =
  let revert_from_b = ref false in
  let a_extensions =
    State.Facet.of_ Editor.update_listener (fun update ->
        if
          List.exists
            (fun tr -> Transaction.is_user_event tr "revert")
            (View.View_update.transactions update)
        then revert_from_b := true)
  in
  let split =
    Mergeview.create ~revert:B_to_a
      ~a:(config ~extensions:a_extensions "same\n💙a")
      ~b:(config ~selection:(State.Editor_selection.single 2) "same\n💚b")
      ()
  in
  let a = Mergeview.a split and b = Mergeview.b split in
  let b_initial = Editor.state b in
  check
    (State.Selection_range.head
       (State.Editor_selection.main (Editor_state.selection b_initial))
    = 2)
    "initial B selection is preserved";
  ok
    (Editor.dispatch_specs a
       [ Transaction.spec ~selection:(State.Editor_selection.single 1) () ]);
  check
    (Editor.state b == b_initial)
    "selection-only dispatch leaves B untouched";
  let first = transaction a 7 8 "A" in
  let second =
    Editor_state.update (Transaction.state first)
      [ Transaction.spec ~changes:(edit 5 7 "💛") () ]
  in
  check
    (Editor.dispatch_transactions a [ first; first ]
    = Error (Editor.Transaction_start_mismatch 1))
    "invalid transaction batch is rejected";
  check (contents a = "same\n💙a") "a rejected batch leaves A untouched";
  ok (Editor.dispatch_transactions a [ first; second ]);
  check (contents a = "same\n💛A") "composed edits use UTF-16 offsets";
  let chunks = Mergeview.chunks split in
  check
    (chunks = Chunk.build (doc a) (doc b))
    "incremental chunks match a fresh diff";
  List.iter
    (fun view ->
      check
        (Editor_state.field (Editor.state view) Merge.chunks_field == chunks)
        "both pane states share the current chunks")
    [ a; b ];
  ok
    (Mergeview.reconfigure split ~orientation:B_a ~highlight_changes:false
       ~gutter:false ());
  check
    (Mergeview.a split == a && Mergeview.b split == b)
    "orientation preserves logical pane identity";
  check
    ((Mergeview.layout split).orientation = B_a)
    "orientation is visible in the layout";
  List.iter
    (fun view ->
      match Editor_state.facet (Editor.state view) Merge.config with
      | Some { highlight_changes = false; mark_gutter = false; _ } -> ()
      | _ -> failwith "both panes receive highlight and gutter configuration")
    [ a; b ];
  check (not (Mergeview.revert_chunk split (-1))) "invalid index has no action";
  check (Mergeview.revert_chunk split 0) "visible direction can revert a chunk";
  check
    (contents a = "same\n💚b" && contents b = "same\n💚b")
    "B to A targets logical A and preserves the unterminated last line";
  check !revert_from_b "destination receives a revert user event";
  check (Mergeview.chunks split = []) "applying the final chunk clears the diff";
  ok (Editor.dispatch b (transaction b 7 8 "B"));
  ok (Mergeview.reconfigure split ~revert:(Some A_to_b) ());
  check
    (Mergeview.revert_chunk split 0 && contents b = contents a)
    "changing direction can apply the next chunk to B";
  ok (Editor.dispatch b (transaction b 7 8 "B"));
  ok (Mergeview.reconfigure split ~revert:None ());
  check
    (not (Mergeview.revert_chunk split 0))
    "clearing revert disables the action";
  Mergeview.destroy split

let diff_reconfiguration_is_deferred () =
  let split = Mergeview.create ~a:(config "alpha") ~b:(config "omega") () in
  let before = Mergeview.chunks split in
  let no_changes = Diff.config ~override:(fun _ _ -> []) () in
  ok (Mergeview.reconfigure split ~diff_config:(Some no_changes) ());
  check
    (Mergeview.chunks split == before)
    "new diff config leaves existing chunks";
  let a = Mergeview.a split in
  ok (Editor.dispatch a (transaction a 0 1 "A"));
  check (Mergeview.chunks split = []) "next edit uses the new diff override";
  ok (Mergeview.reconfigure split ~diff_config:None ());
  check
    (Mergeview.chunks split = [])
    "clearing diff config leaves existing chunks";
  ok (Editor.dispatch a (transaction a 0 1 "a"));
  check
    (Mergeview.chunks split <> [])
    "next edit no longer uses the cleared override";
  Mergeview.destroy split

let local_edit_limits_diff_work () =
  let lines = 8000 in
  let fixture changed =
    List.init lines (fun line ->
        if changed && line = lines - 7 then "zyxwvutsrq" else "abcdefghij")
    |> String.concat "\n"
  in
  let split =
    Mergeview.create ~a:(config (fixture true)) ~b:(config (fixture false)) ()
  in
  let unchanged = List.hd (Mergeview.chunks split) in
  let input_units = ref 0 in
  let diff_config =
    Diff.config
      ~override:(fun left right ->
        input_units := !input_units + Utf16.length left + Utf16.length right;
        (Diff.diff left right).changes)
      ()
  in
  ok (Mergeview.reconfigure split ~diff_config:(Some diff_config) ());
  let a = Mergeview.a split in
  let from = (State.Text.line_bounds (doc a) 4000).from in
  ok (Editor.dispatch a (transaction a from (from + 1) "X"));
  check
    (!input_units > 0 && !input_units <= 4100)
    "the editor edit rediffs only a local window";
  check
    (match Mergeview.chunks split with
    | [ _; last ] -> last == unchanged
    | _ -> false)
    "the remote chunk record survives a local editor edit";
  Printf.printf "split edit: %d diff input units from %d units per document\n%!"
    !input_units
    (State.Text.length (doc a));
  Mergeview.destroy split

let viewport_and_frame_lifecycle () =
  let frames = Queue.create () in
  let request_frame run =
    let live = ref true in
    Queue.push (fun () -> if !live then run ()) frames;
    fun () -> live := false
  in
  let flush_frames () =
    let rec flush budget =
      if Queue.is_empty frames then ()
      else if budget = 0 then failwith "merge frames did not settle"
      else (
        (Queue.pop frames) ();
        flush (budget - 1))
    in
    flush 20
  in
  let host scroll =
    let read_layout () : View.View_host.layout option =
      Some
        {
          viewport = { left = 0.; top = 0.; right = 600.; bottom = 80. };
          document_origin = { x = 0.; y = -. !scroll };
          scale = { x = 1.; y = 1. };
          content_width = 600.;
          content_height = 6016.;
          editor_size = { x = 600.; y = 80. };
          padding_top = 0.;
          padding_bottom = 0.;
          scroll_offset = !scroll;
          scrolled_to_bottom = false;
          line_height = 16.;
          char_width = 8.;
          text_height = 16.;
          wrapping = false;
          direction = Left_to_right;
        }
    in
    { View.View_host.inert with read_layout; request_frame }
  in
  let scroll = ref 0. in
  let tail =
    List.init 374 (fun index -> "common line " ^ string_of_int (index + 2))
    |> String.concat "\n"
  in
  let last_layout = ref None in
  let split =
    Mergeview.create ~revert:A_to_b ~host_a:(host scroll) ~host_b:(host scroll)
      ~on_layout:(fun layout -> last_layout := Some layout)
      ~a:(config ("same\nA\n" ^ tail))
      ~b:(config ("same\nB\n" ^ tail))
      ()
  in
  flush_frames ();
  let a = Mergeview.a split and b = Mergeview.b split in
  let top = (Editor.line_block_at a 5).top in
  check
    ((Mergeview.layout split).buttons = [ { chunk = 0; top } ])
    "visible chunk publishes a control at A's line block";
  scroll := 2200.;
  Editor.request_measure a;
  Editor.request_measure b;
  flush_frames ();
  check
    ((Editor.viewport b).from > 5)
    (Printf.sprintf
       "B actually measured an offscreen viewport (got %d to %d, y %.1f)"
       (Editor.viewport b).from (Editor.viewport b).to_ (Editor.document_top b));
  check
    ((Mergeview.layout split).buttons = [])
    "a chunk outside B's viewport has no control";
  scroll := 0.;
  Editor.request_measure a;
  Editor.request_measure b;
  ok (Mergeview.reconfigure split ~orientation:B_a ());
  let before_destroy = !last_layout in
  Mergeview.destroy split;
  flush_frames ();
  check
    (Editor.destroyed a && Editor.destroyed b)
    "destroy tears down both panes";
  check
    (!last_layout == before_destroy)
    "queued measurement cannot publish layout after destruction"

let cases =
  [
    ( "Split synchronizes batched edits and reverts logical sides",
      synchronizes_batches_and_reverts_logical_sides );
    ( "Split diff reconfiguration waits until the next edit",
      diff_reconfiguration_is_deferred );
    ( "Split local edits bound diff input and share remote chunks",
      local_edit_limits_diff_work );
    ( "Split viewport controls and frame cleanup follow host measurement",
      viewport_and_frame_lifecycle );
  ]

let () = List.iter (fun (_, run) -> run ()) cases
