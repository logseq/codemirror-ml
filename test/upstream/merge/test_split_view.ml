(* Source-derived cases for @codemirror/merge 6.13.0 (MIT). *)

module S = Codemirror_ml_state
module V = Codemirror_ml_view
module M = Codemirror_merge
module Split = M.Merge_view
module Editor = V.Editor_view
module Host = V.View_host
module State = S.Editor_state
module Tr = S.Transaction

let expect message condition = if not condition then failwith message
let ok = function Ok () -> () | Error _ -> failwith "split editor was busy"
let utf16 = S.Utf16.of_utf8
let text value = S.Change_set.String (utf16 value)

let change ~from ~to_ value =
  Tr.spec
    ~changes:
      (S.Change_set.Edit { from; to_ = Some to_; insert = Some (text value) })
    ()

let editor ?extensions doc = Split.editor_config ~doc:(text doc) ?extensions ()
let doc view = State.slice_doc (Editor.state view) () |> S.Utf16.to_utf8

let chunks side view =
  match M.Merge_state.get_chunks (Editor.state view) with
  | Some (chunks, Some actual) when side = actual -> chunks
  | _ -> failwith "split chunks unavailable"

let expect_shared split =
  let current = Split.chunks split in
  expect "A must share the current chunk list"
    (chunks M.Merge_state.A (Split.a split) == current);
  expect "B must share the current chunk list"
    (chunks M.Merge_state.B (Split.b split) == current)

let batched_edits () =
  let input_lengths = ref [] in
  let diff_config =
    M.Diff.config
      ~override:(fun a b ->
        input_lengths := S.Utf16.length a :: !input_lengths;
        (M.Diff.diff a b).changes)
      ()
  in
  let prefix = String.concat "" (List.init 700 (fun _ -> "prefix line\n"))
  and suffix = String.concat "" (List.init 700 (fun _ -> "suffix line\n")) in
  let make line ending = prefix ^ line ^ suffix ^ ending in
  let second = ref None and reentrant = ref None in
  let while_measuring = ref (fun () -> ()) in
  let host : Split.host =
    {
      a = Host.inert;
      b =
        {
          Host.inert with
          read_layout =
            (fun () ->
              !while_measuring ();
              None);
        };
      request_frame = Host.inert.request_frame;
      geometry = (fun _ -> None);
      set_orientation = ignore;
      render_controls = ignore;
      destroy = (fun () -> ());
    }
  in
  let listener update =
    if V.View_update.doc_changed update then
      Option.iter
        (fun sibling ->
          reentrant :=
            Some (Editor.dispatch_specs sibling [ change ~from:0 ~to_:0 "!" ]))
        !second
  in
  let split =
    Split.create ~host
      ~config:(Split.config ~diff_config ())
      ~a:
        (editor
           ~extensions:(S.Facet.of_ Editor.update_listener listener)
           (make "base\n" "foo"))
      ~b:(editor (make "base\n" "bar"))
      ()
  in
  let a = Split.a split and b = Split.b split in
  expect "both editors must return the ordered sibling pair"
    (match (Split.siblings a, Split.siblings b) with
    | Some (a1, b1), Some (a2, b2) -> a1 == a && b1 == b && a2 == a && b2 == b
    | _ -> false);
  second := Some b;
  input_lengths := [];
  let pos = String.length prefix and start = Editor.state a in
  let first = State.update start [ change ~from:pos ~to_:(pos + 1) "B" ] in
  let second =
    State.update (Tr.state first) [ change ~from:(pos + 1) ~to_:(pos + 2) "A" ]
  in
  let old = Split.chunks split in
  ok (Editor.dispatch_transactions a [ first; second ]);
  expect "composed edits must be visible in A" (doc a = make "BAse\n" "foo");
  expect "reentrant sibling edits must not split the coordinated update"
    (!reentrant = Some (Error Editor.Update_in_progress)
    && doc b = make "base\n" "bar");
  expect "a single bounded diff must cover the two adjacent edits"
    (match !input_lengths with [ length ] -> length < 3000 | _ -> false);
  expect "distant unshifted chunks must survive the edit"
    (List.hd old == List.hd (List.rev (Split.chunks split)));
  expect_shared split;
  expect "stale batches must be rejected before changing either view"
    (Editor.dispatch_transactions a [ first ]
    = Error (Editor.Transaction_start_mismatch 0));
  let current = Split.chunks split in
  let selection = S.Editor_selection.single pos in
  ok (Editor.dispatch_specs a [ Tr.spec ~selection () ]);
  expect "selection-only updates must reuse the chunk list"
    (Split.chunks split == current);
  ok (Editor.dispatch_specs b [ change ~from:pos ~to_:(pos + 2) "BA" ]);
  expect_shared split;
  expect "B updates must remove the chunk that they resolved"
    (List.length (Split.chunks split) = 1);
  let current = Split.chunks split and before_measure = Editor.state a in
  (while_measuring :=
     fun () ->
       reentrant := Some (Editor.dispatch_specs a [ change ~from:0 ~to_:0 "!" ]));
  Editor.measure b;
  expect "a busy sibling must be detected before any state is changed"
    (!reentrant = Some (Error Editor.Update_in_progress)
    && Editor.state a == before_measure
    && Split.chunks split == current);
  expect_shared split;
  Split.destroy split

let revert () =
  let verify ?(extensions = S.Extension.empty) direction a b expected =
    let reverted = ref false in
    let record update =
      if
        List.exists
          (fun tr -> Tr.is_user_event tr "revert")
          (V.View_update.transactions update)
      then reverted := true
    in
    let extensions =
      S.Extension.group
        [ extensions; S.Facet.of_ Editor.update_listener record ]
    in
    let split =
      Split.create
        ~config:(Split.config ~revert_controls:direction ())
        ~a:(editor ~extensions a) ~b:(editor ~extensions b) ()
    in
    expect "only a live chunk index can be reverted"
      ((not (Split.revert_chunk split (-1))) && not (Split.revert_chunk split 1));
    expect "revert must dispatch a document edit"
      (Split.revert_chunk split 0 && !reverted);
    expect "both texts must match after the revert"
      (doc (Split.a split) = expected && doc (Split.b split) = expected);
    expect "the resolved chunk must disappear" (Split.chunks split = []);
    expect_shared split;
    Split.destroy split
  in
  verify Split.A_to_b "head\nadded\ntail" "head\ntail" "head\nadded\ntail";
  verify Split.B_to_a "head\nextra" "head" "head";
  let extensions = S.Facet.of_ State.line_separator (utf16 "\r\n") in
  verify ~extensions Split.B_to_a "head\r\nold\r\ntail" "head\r\nnew\r\ntail"
    "head\r\nnew\r\ntail"

let configure () =
  let split =
    Split.create
      ~a:(editor "before\nold\nafter")
      ~b:(editor "before\nnew\nafter")
      ()
  in
  let start = Split.chunks split and calls = ref 0 in
  let diff_config =
    M.Diff.config
      ~override:(fun a b ->
        incr calls;
        (M.Diff.diff a b).changes)
      ()
  in
  Split.reconfigure ~highlight_changes:false ~gutter:false
    ~diff_config:(Some diff_config) split;
  expect "reconfigure must leave current chunks and not use the new diff yet"
    (Split.chunks split == start && !calls = 0);
  List.iter
    (fun view ->
      match State.facet (Editor.state view) M.Merge_state.config with
      | Some config ->
          expect "change marks and gutter must turn off together"
            ((not config.highlight_changes)
            && (not config.mark_gutter)
            && Option.is_none (M.Merge_deco.gutter view))
      | None -> failwith "split editor settings unavailable")
    [ Split.a split; Split.b split ];
  ok (Editor.dispatch_specs (Split.b split) [ change ~from:7 ~to_:10 "two" ]);
  expect "the first document change must use the configured diff" (!calls = 1);
  Split.reconfigure ~diff_config:None ~gutter:true split;
  expect "the change gutter can be restored independently"
    (Option.is_some (M.Merge_deco.gutter (Split.a split)));
  ok (Editor.dispatch_specs (Split.b split) [ change ~from:7 ~to_:10 "old" ]);
  expect "clearing the diff setting restores the library default"
    (!calls = 1 && Split.chunks split = []);
  Split.destroy split

let managed_frames () =
  let frames = Queue.create () in
  let request_frame f =
    let pending = ref (Some f) in
    Queue.add pending frames;
    fun () -> pending := None
  in
  let run_frame () =
    let current = Queue.create () in
    Queue.transfer frames current;
    Queue.iter (fun pending -> Option.iter (fun f -> f ()) !pending) current
  in
  let read_spacers (render : Host.render) =
    List.concat_map
      (fun set ->
        let ranges = V.Decoration.indexed_ranges set |> S.Range_set.iter in
        let rec loop acc =
          match S.Range_set.Cursor.current ranges with
          | None -> List.rev acc
          | Some range ->
              S.Range_set.Cursor.next ranges;
              let widget =
                S.Range_value.payload range.value |> V.Decoration.widget_of
              in
              let acc =
                match Option.bind widget M.Merge_widget.describe with
                | Some (M.Merge_widget.Element { attributes; _ }, _)
                  when List.assoc_opt "class" attributes = Some "cm-mergeSpacer"
                  ->
                    let h =
                      Option.get widget |> V.Decoration.Widget.estimated_height
                    in
                    (range.from, h) :: acc
                | _ -> acc
              in
              loop acc
        in
        loop [])
      render.decorations
  in
  let make_host time spacers =
    {
      Host.inert with
      now_ms = (fun () -> time);
      render =
        (fun render ->
          spacers := read_spacers render;
          false);
    }
  in
  let controls = ref None and orientation = ref Split.A_b in
  let renders = ref 0 and destroyed = ref false and scroller_top = ref 0. in
  let a_spacers = ref [] and b_spacers = ref [] in
  let host : Split.host =
    {
      a = make_host 17. a_spacers;
      b = make_host 41. b_spacers;
      request_frame;
      geometry =
        (fun _ ->
          Some { document_top = 0.; scroller_offset_top = !scroller_top });
      set_orientation = (fun order -> orientation := order);
      render_controls = (fun next -> controls := next);
      destroy = (fun () -> destroyed := true);
    }
  in
  let custom () =
    incr renders;
    M.Merge_widget.element "button" []
  in
  let config =
    Split.config ~revert_controls:Split.A_to_b ~render_revert_control:custom ()
  in
  let split =
    Split.create ~host ~config
      ~a:(editor "zero\nlong\npart\nend")
      ~b:(editor "zero\nshort\nend")
      ()
  in
  List.iter
    (fun (view, time) ->
      let state = Editor.state view in
      let transaction = S.Editor_state.update state [ Tr.spec () ] in
      expect "each split editor uses its own host clock"
        (Tr.annotation transaction Tr.time = Some time))
    [ (Split.a split, 17.); (Split.b split, 41.) ];
  let get_control () =
    match !controls with
    | Some [ control ] -> control
    | _ -> failwith "expected one visible control"
  in
  expect "the first measurement must be asynchronous" (!controls = Some []);
  run_frame ();
  let start = get_control () in
  expect "the first control follows A's line block"
    (start.index = 0 && (not start.points_left)
    && start.top = (Editor.line_block_at (Split.a split) 5).top);
  expect
    "the shorter changed region must gain a spacer before the next unchanged \
     line"
    (match !b_spacers with [ (11, height) ] -> height > 0. | _ -> false);
  let first_spacers = !b_spacers in
  scroller_top := 20.;
  ok (Editor.dispatch_specs (Split.a split) [ Tr.spec () ]);
  ok (Editor.dispatch_specs (Split.b split) [ Tr.spec () ]);
  expect "subsequent editor updates must share one alignment frame"
    (Queue.length frames = 1);
  run_frame ();
  expect
    "measuring again must consume the old spacer and retain the custom node"
    (!b_spacers = first_spacers && !renders = 1
    && (get_control ()).content == start.content);
  Split.reconfigure ~orientation:Split.B_a split;
  expect "changing orientation immediately moves A and resets the controls"
    (!orientation = Split.B_a && !controls = Some []);
  run_frame ();
  let control = get_control () in
  expect "reversed orientation points back to the destination"
    (control.points_left && !renders = 2);
  expect "the current control must revert the difference"
    (control.activate () && Split.chunks split = []);
  Split.destroy split;
  run_frame ();
  expect "destroy must cancel pending alignment and close both editors"
    (!destroyed
    && Editor.destroyed (Split.a split)
    && Editor.destroyed (Split.b split)
    && not (control.activate ()))

let run () =
  batched_edits ();
  revert ();
  configure ();
  managed_frames ()
