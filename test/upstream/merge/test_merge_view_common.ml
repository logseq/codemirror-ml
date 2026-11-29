(* Source-derived contracts for @codemirror/merge src/merge.ts and src/deco.ts,
   d206cc871bf9f8bdaaa46e1030265da8bce468b5 (MIT). *)

open Codemirror_merge
open Codemirror_ml_state
open Codemirror_ml_view
module Extension = Codemirror_ml_state.Extension

let check description condition = if not condition then failwith description
let string text = Change_set.String (Utf16.of_utf8 text)
let text value = Text.of_string (Utf16.of_utf8 value)

let input ?(compute = Extension.empty) ?(extra = []) chunks =
  Extension.group
    ([
       Facet.of_ Merge_state.config
         {
           side = B;
           sibling = None;
           highlight_changes = true;
           mark_gutter = true;
           override_chunk = None;
         };
       State_field.init Merge_state.chunks (fun _ -> Some chunks);
       compute;
       Merge_deco.decorate_chunks;
     ]
    @ extra)

let chunk_effects () =
  let chunk start : Chunk.t =
    {
      from_a = start;
      to_a = start + 1;
      from_b = start;
      to_b = start + 1;
      changes = [];
      precise = true;
    }
  in
  let compute transform chunks _ =
    List.map
      (fun (current : Chunk.t) -> chunk (transform current.from_b))
      chunks
  in
  let extensions =
    Extension.group
      [
        State_field.extension Merge_state.chunks;
        Facet.of_ Merge_state.compute_chunks (compute (fun start -> start + 1));
        Facet.of_ Merge_state.compute_chunks (compute (fun start -> start * 2));
      ]
  in
  let state =
    Editor_state.create ~doc:(string (String.make 40 '\n')) ~extensions ()
  in
  check "uninitialized comparison" (Merge_state.get_chunks state = None);
  let set start = State_effect.of_ Merge_state.set_chunks [ chunk start ] in
  let next =
    Editor_state.update state [ Transaction.spec ~effects:[ set 2; set 8 ] () ]
    |> Transaction.state
  in
  check "last effect precedes providers in extension order"
    (Merge_state.get_chunks next = Some ([ chunk 18 ], None))

let navigation () =
  let base =
    {
      Chunk.from_a = 0;
      to_a = 4;
      from_b = 0;
      to_b = 4;
      changes = [];
      precise = true;
    }
  in
  let last = { base with from_a = 8; to_a = 11; from_b = 8; to_b = 11 } in
  let make ?extensions at =
    Editor_state.create ~doc:(string "abc\ndef\ngh")
      ~selection:(Editor_selection.single at)
      ?extensions ()
  in
  check "absent chunk field" (Merge_state.get_chunks (make 0) = None);
  check "initialized empty list"
    (Merge_state.get_chunks (make ~extensions:(input []) 0) = Some ([], Some B));
  let extensions = input [ base; last ] in
  let move command from expected anchor =
    let state = make ~extensions from in
    let received = ref None in
    let moved = command state ~dispatch:(fun tr -> received := Some tr) in
    match !received with
    | Some tr when moved -> (
        let next = Transaction.state tr in
        check "selection moved to chunk start"
          (Selection_range.head
             (Editor_selection.main (Editor_state.selection next))
          = expected);
        check "navigation event" (Transaction.is_user_event tr "select.byChunk");
        match
          List.find_map
            (State_effect.get Scroll_target.effect_key)
            (Transaction.effects tr)
        with
        | Some target ->
            check "directional raw-end scroll range"
              (Selection_range.anchor target.range = anchor
              && Selection_range.head target.range = expected)
        | None -> failwith "missing scroll target")
    | _ -> failwith "missing dispatched navigation"
  in
  move Merge_state.go_to_next_chunk 4 8 11;
  move Merge_state.go_to_previous_chunk 0 8 11;
  move Merge_state.go_to_next_chunk 10 0 4;
  let one = make ~extensions:(input [ base ]) 4 in
  check "only chunk under selection does not navigate"
    (not
       (Merge_state.go_to_next_chunk one ~dispatch:(fun _ ->
            failwith "unexpected transaction")))

let fold_ranges state =
  Editor_state.facet state Editor_view.decorations
  |> List.concat_map (function
    | Editor_view.Static set ->
        let ranges = ref [] in
        Range_set.between
          (Decoration.indexed_ranges set)
          ~from:0
          ~to_:(Text.length (Editor_state.doc state))
          (fun from to_ value ->
            if Decoration.kind (Range_value.payload value) = Decoration.Replace
            then ranges := (from, to_) :: !ranges;
            true);
        !ranges
    | Dynamic _ -> [])

let folds () =
  let doc = text "one\ntwo\nthree\nfour\nfive\nsix\nseven\neight" in
  let provider chunks tr =
    if Transaction.doc_changed tr then
      Chunk.update_b chunks ~a:doc ~b:(Transaction.new_doc tr)
        ~changes:(Change_set.desc (Transaction.changes tr))
    else chunks
  in
  let compute = Facet.of_ Merge_state.compute_chunks provider in
  let extra =
    [ Merge_deco.collapse_unchanged (Merge_deco.collapse_config ()) ]
  in
  let extensions = input ~compute ~extra (Chunk.build doc doc) in
  let state = Editor_state.create ~doc:(Change_set.Text doc) ~extensions () in
  check "identical documents fold to a single replacement"
    (fold_ranges state = [ (0, Text.length doc) ]);
  let uncollapse pos =
    let expand = State_effect.of_ Merge_deco.uncollapse_unchanged pos in
    Editor_state.update state [ Transaction.spec ~effects:[ expand ] () ]
    |> Transaction.state
  in
  check "effect at the exact start expands the fold"
    (fold_ranges (uncollapse 0) = []);
  check "effect inside a fold leaves the fold in place"
    (fold_ranges (uncollapse 1) = fold_ranges state);
  let changed =
    Editor_state.update state
      [
        Transaction.spec
          ~changes:
            (Change_set.Edit
               { from = 0; to_ = Some 3; insert = Some (string "changed") })
          ();
      ]
    |> Transaction.state
  in
  check "changed range removes the intersecting fold" (fold_ranges changed = []);
  check "initial state still has its fold" (fold_ranges state <> [])

let decorations () =
  let original = text "a😎a\nlast" and edited = text "a😀b\nlast" in
  let chunks = Chunk.build original edited in
  let rendered = ref [] in
  let host =
    {
      View_host.inert with
      render =
        (fun sample ->
          rendered := sample.View_host.decorations;
          true);
    }
  in
  let view =
    Editor_view.create ~doc:(Change_set.Text edited) ~extensions:(input chunks)
      ~host ()
  in
  let range_class name set from to_ =
    let recorded = ref false in
    Range_set.between (Decoration.indexed_ranges set) ~from ~to_
      (fun start stop range ->
        let value = Range_value.payload range in
        if
          start = from && stop = to_
          && List.mem ("class", name) (Decoration.attributes value)
        then recorded := true;
        not !recorded);
    !recorded
  in
  check "B renders an inserted-line mark"
    (List.exists (fun set -> range_class "cm-insertedLine" set 0 5) !rendered);
  let (chunk : Chunk.t) = List.hd chunks in
  let is_highlighted (change : Diff.change) =
    let from = max 0 (chunk.from_b + change.from_b)
    and to_ = min 4 (chunk.from_b + change.to_b) in
    from >= to_
    || List.exists
         (fun set -> range_class "cm-changedText" set from to_)
         !rendered
  in
  check "UTF-16 changed ranges are clipped per line"
    (chunk.changes <> [] && List.for_all is_highlighted chunk.changes);
  check "the changed-line gutter has one marker"
    (match Merge_deco.gutter view with
    | Some ranges -> Range_set.size ranges = 1
    | None -> false);
  ignore (Editor_view.destroy view);
  let large =
    Text.of_lines (List.init 10_000 (fun _ -> Utf16.of_utf8 "line"))
  in
  let chunks = Chunk.build Text.empty large in
  let view =
    Editor_view.create ~doc:(Change_set.Text large) ~extensions:(input chunks)
      ()
  in
  let viewport = Editor_view.viewport view in
  let first = (Text.line_bounds_at large viewport.from).number in
  let last = (Text.line_bounds_at large viewport.to_).number in
  check "only lines in the viewport get gutter markers inside a large change"
    (match Merge_deco.gutter view with
    | Some ranges ->
        let size = Range_set.size ranges in
        size = last - first + 1 && size < Text.lines large
    | None -> false);
  ignore (Editor_view.destroy view)

let run () =
  chunk_effects ();
  navigation ();
  folds ();
  decorations ();
  print_endline "merge views: 4 shared source-derived contracts passed"
