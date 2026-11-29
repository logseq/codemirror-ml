(* Supplemental cases for CodeMirror Merge 6.13.0 src/deco.ts, MIT licensed. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Editor = View.Editor_view
module Host = View.View_host
module Decoration = View.Decoration
module Chunk = Codemirror_merge.Chunk
module Diff = Codemirror_merge.Diff
module Merge = Codemirror_merge.Merge
module Deco = Codemirror_merge.Deco
open State

let expect label condition = if not condition then failwith label
let string = Utf16.of_utf8
let text value = Text.of_string (string value)

let ok = function
  | Ok () -> ()
  | Error _ -> failwith "expected a successful view update"

let dispatch view spec = ok (Editor.dispatch_specs view [ spec ])

let send view state_effect =
  dispatch view (Transaction.spec ~effects:[ state_effect ] ())

type harness = {
  host : Host.t;
  scroll : float ref;
  last_render : Host.render option ref;
}

let harness ?(top = 0.) ?(line_height = 14.) ~lines () =
  let scroll = ref 0. and last_render = ref None in
  let host =
    {
      Host.inert with
      read_layout =
        (fun () ->
          Some
            {
              viewport = { left = 0.; top = 0.; right = 300.; bottom = 120. };
              document_origin = { x = 0.; y = top -. !scroll };
              scale = { x = 1.; y = 1. };
              content_width = 300.;
              content_height = float_of_int lines *. line_height;
              editor_size = { x = 300.; y = 120. };
              padding_top = 0.;
              padding_bottom = 0.;
              scroll_offset = !scroll;
              scrolled_to_bottom = false;
              line_height;
              char_width = 7.;
              text_height = line_height;
              wrapping = false;
              direction = Left_to_right;
            });
      render =
        (fun render ->
          last_render := Some render;
          false);
    }
  in
  { host; scroll; last_render }

let create harness doc extensions =
  let view =
    Editor.create ~host:harness.host ~doc:(Change_set.Text doc)
      ~report_exception:(fun context exn ->
        failwith (context ^ ": " ^ Printexc.to_string exn))
      ~extensions:(Extension.group extensions)
      ()
  in
  Editor.measure view;
  view

let config ?sibling ?override_chunk side =
  {
    Merge.side;
    sibling;
    highlight_changes = true;
    mark_gutter = true;
    override_chunk;
  }

let ranges index =
  let cursor = Range_set.iter index in
  let rec collect rev =
    match Range_set.Cursor.current cursor with
    | None -> List.rev rev
    | Some range ->
        Range_set.Cursor.next cursor;
        collect ((range.from, range.to_, Range_value.payload range.value) :: rev)
  in
  collect []

let rendered harness =
  match !(harness.last_render) with
  | Some render ->
      List.concat_map
        (fun deco -> ranges (Decoration.indexed_ranges deco))
        render.decorations
  | None -> failwith "editor did not render"

let class_ranges name harness =
  List.filter_map
    (fun (from, to_, value) ->
      if List.assoc_opt "class" (Decoration.attributes value) = Some name then
        Some (from, to_, Decoration.tag_name value)
      else None)
    (rendered harness)

let widget_ranges extract harness =
  List.filter_map
    (fun (from, to_, value) ->
      Option.map
        (fun value -> (from, to_, value))
        (Option.bind (Decoration.widget_of value) extract))
    (rendered harness)

let gutters view =
  List.map
    (fun (from, _, marker) -> (from, marker.View.Gutter.element_class))
    (ranges (Deco.gutter_markers view))

let marker = "cm-changedLineGutter"

let chunk ?(changes = []) from_a to_a from_b to_b =
  { Chunk.from_a; to_a; from_b; to_b; changes; precise = true }

let character_decorations () =
  let doc = text "aa🙂z\n\nq\nlast" in
  let changes = [ { Diff.from_a = 2; to_a = 8; from_b = 2; to_b = 8 } ] in
  let final_change = [ { Diff.from_a = 0; to_a = 4; from_b = 0; to_b = 4 } ] in
  let chunks =
    [ chunk ~changes 0 9 0 9; chunk ~changes:final_change 9 14 9 14 ]
  in
  List.iter
    (fun (side, line_class, tag) ->
      let host = harness ~lines:4 () in
      let view =
        create host doc
          [
            Facet.of_ Merge.config (config side);
            State_field.init Merge.chunks_field (fun _ -> chunks);
            Deco.decorate_chunks;
          ]
      in
      expect
        "whole changed-line marks use the right semantic tag and EOF sentinel"
        (class_ranges line_class host = [ (0, 9, Some tag); (9, 14, Some tag) ]);
      expect "character marks clip at UTF-16 line bounds"
        (class_ranges "cm-changedText" host
        = [ (2, 5, Some "span"); (7, 8, Some "span"); (9, 13, Some "span") ]);
      expect "including blank lines, every changed line has one gutter marker"
        (gutters view = [ (0, marker); (6, marker); (7, marker); (9, marker) ]);
      ok (Editor.destroy view))
    [ (Merge.A, "cm-deletedLine", "del"); (Merge.B, "cm-insertedLine", "ins") ]

let plugin_invalidation () =
  let doc = text (String.concat "\n" (List.init 500 (fun _ -> "0123456789"))) in
  let early = (Text.line_bounds doc 5).from
  and late = (Text.line_bounds doc 300).from in
  let at pos =
    let changes = [ { Diff.from_a = 2; to_a = 5; from_b = 2; to_b = 5 } ] in
    chunk ~changes pos (pos + 11) pos (pos + 11)
  in
  let host = harness ~lines:500 () in
  let room = Compartment.create () in
  let base = config Merge.B in
  let configure config = Facet.of_ Merge.config config in
  let view =
    create host doc
      [
        Compartment.of_ room (configure base);
        State_field.init Merge.chunks_field (fun _ -> [ at early; at late ]);
        Deco.decorate_chunks;
      ]
  in
  expect "initial viewport includes only early change markers"
    (gutters view = [ (early, marker) ]);
  host.scroll := 299. *. 14.;
  Editor.measure view;
  expect "measured viewport invalidates the chunk markers"
    (gutters view = [ (late, marker) ]);
  let override_chunk _ _ =
    let decoration = Decoration.line ~class_name:"override-chunk" () in
    Some
      {
        Merge.decorations = [ Decoration.range decoration ~from:late ~to_:late ];
        gutter =
          [ View.Gutter.(at late (marker ~element_class:"override-gutter" ())) ];
      }
  in
  send view
    (Compartment.reconfigure room
       (configure { base with override_chunk = Some override_chunk }));
  expect "override replaces the default line marks and gutters"
    (class_ranges "override-chunk" host = [ (late, late, None) ]
    && class_ranges "cm-changedLine" host = []
    && gutters view = [ (late, "override-gutter") ]);
  send view
    (Compartment.reconfigure room
       (configure { base with highlight_changes = false; mark_gutter = false }));
  expect
    "turning off character marks and gutters retains changed line highlighting"
    (class_ranges "cm-changedLine" host = [ (late, late, None) ]
    && class_ranges "cm-changedText" host = []
    && gutters view = []);
  send view (State_effect.of_ Merge.set_chunks []);
  expect "a chunk-only transaction removes stale line marks"
    (class_ranges "cm-changedLine" host = []);
  ok (Editor.destroy view)

let collapse_lifecycle () =
  let tail = "keep1\nkeep2\nkeep3\nkeep4\nkeep5" in
  let doc_a = text ("a\n" ^ tail) and doc_b = text ("b\nb\n" ^ tail) in
  let chunks = Chunk.build doc_a doc_b in
  let make host doc merge_config =
    create host doc
      [
        State_field.init Merge.chunks_field (fun _ -> chunks);
        Facet.of_ Merge.config merge_config;
        Deco.collapse_unchanged { margin = 1; min_size = 3 };
      ]
  in
  let host_a = harness ~lines:6 () and host_b = harness ~lines:7 () in
  let a_ref = ref None and b_ref = ref None in
  let a = make host_a doc_a (config ~sibling:(fun () -> !b_ref) Merge.A) in
  let b = make host_b doc_b (config ~sibling:(fun () -> !a_ref) Merge.B) in
  a_ref := Some a;
  b_ref := Some b;
  expect "sibling lookup always returns A then B"
    (match Deco.merge_view_siblings b with
    | Some (first, second) -> first == a && second == b
    | None -> false);
  let folds = widget_ranges Deco.collapsed_lines in
  let end_a = Text.length doc_a and end_b = Text.length doc_b in
  expect "collapse leaves the configured margin at asymmetric chunk ends"
    (folds host_a = [ (8, end_a, 4) ] && folds host_b = [ (10, end_b, 4) ]);
  send a (State_effect.of_ Deco.uncollapse_unchanged 9);
  expect "expansion effects match an exact fold start"
    (folds host_a = [ (8, end_a, 4) ]);
  Deco.expand_unchanged b 10;
  expect "user expansion expands the corresponding range on both sides"
    (folds host_a = [] && folds host_b = []);
  ok (Editor.destroy a);
  ok (Editor.destroy b);
  let a = make host_a doc_a (config Merge.A) in
  let changes =
    Change_set.Edit
      { from = 0; to_ = Some 1; insert = Some (String (string "aaa")) }
  in
  let desc = Change_set.desc (Change_set.of_spec ~length:end_a changes) in
  let mapped =
    State_effect.map (State_effect.of_ Deco.uncollapse_unchanged 8) desc
  in
  expect "expansion positions map through UTF-16 document changes"
    (Option.bind mapped (State_effect.get Deco.uncollapse_unchanged) = Some 10);
  dispatch a (Transaction.spec ~changes ());
  expect "ordinary edits map untouched collapses"
    (folds host_a = [ (10, end_a + 2, 4) ]);
  send a
    (State_effect.of_ Merge.set_chunks
       [ chunk (end_a + 2) (end_a + 2) end_b end_b ]);
  expect "a changed chunk touching an inclusive fold boundary clears it"
    (folds host_a = []);
  ok (Editor.destroy a)

let spacer_alignment () =
  let first = text "old\nsame\nend" and second = text "new\nextra\nsame\nend" in
  let host_a = harness ~lines:3 () and host_b = harness ~lines:4 ~top:4. () in
  let a = create host_a first [ Deco.spacers ]
  and b = create host_b second [ Deco.spacers ] in
  let chunks = [ chunk 0 4 0 10 ] in
  Deco.update_spacers a b chunks;
  let a_spacers = widget_ranges Deco.spacer_height host_a in
  expect "top and unchanged-region spacers use measured relative geometry"
    (a_spacers = [ (0, 0, 4.); (4, 4, 14.); (12, 12, 0.) ]
    && widget_ranges Deco.spacer_height host_b = []);
  let a_state = Editor.state a and b_state = Editor.state b in
  Deco.update_spacers a b chunks;
  expect
    "a second alignment removes previous spacer contributions without \
     dispatching"
    (Editor.state a == a_state && Editor.state b == b_state);
  ok (Editor.destroy a);
  ok (Editor.destroy b);
  let doc = text (String.concat "\n" (List.init 300 (fun _ -> "0123456789"))) in
  let host_a = harness ~lines:300 ~line_height:12. () in
  let host_b = harness ~lines:300 () in
  host_a.scroll := 2200.;
  host_b.scroll := 2200.;
  let a = create host_a doc [ Deco.spacers ]
  and b = create host_b doc [ Deco.spacers ] in
  let sync = max (Editor.viewport a).from (Editor.viewport b).from in
  let diff =
    (Editor.line_block_at b sync).top -. (Editor.line_block_at a sync).top
  in
  expect "viewport starts inside a long gap with distinct estimated heights"
    (sync > 0 && diff > 1.);
  Deco.update_spacers a b [];
  expect "long unchanged ranges also align at the later relative viewport start"
    (List.exists
       (fun (from, to_, height) ->
         from = sync && to_ = sync && Float.equal diff height)
       (widget_ranges Deco.spacer_height host_a));
  ok (Editor.destroy a);
  ok (Editor.destroy b)

let cases =
  [
    ("Decorations mark changed UTF-16 text and lines", character_decorations);
    ( "Decorations invalidate on viewport, chunk and config changes",
      plugin_invalidation );
    ( "Unchanged folds expand across siblings and map across edits",
      collapse_lifecycle );
    ( "Measured spacers align both panes and retain equal widgets",
      spacer_alignment );
  ]

let () = List.iter (fun (_, run) -> run ()) cases
