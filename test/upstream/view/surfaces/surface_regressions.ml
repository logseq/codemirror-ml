open Codemirror_ml_state
module Target = Codemirror_ml_view__Scroll_target
module Layout = Codemirror_ml_view__Scroll_layout
module Panel = Codemirror_ml_view__Panel
module Layer = Codemirror_ml_view__Layer
module Selection = Codemirror_ml_view__Draw_selection
module Gutter = Codemirror_ml_view__Gutter
module Heightmap = Codemirror_ml_view.Heightmap

let rect left top right bottom : Layout.rect = { left; top; right; bottom }

let snapshots_map_in_utf16_and_restore_exact_offsets () =
  let original =
    Target.snapshot ~anchor:2 ~line_top:40. ~scroll_top:43. ~scroll_left:(-14.)
  in
  let inserted = Utf16.of_code_units [| 0xd800; 0xd83d; 0xde00 |] in
  let changes =
    Change_set.of_spec ~length:3
      (Edit { from = 1; to_ = None; insert = Some (String inserted) })
  in
  let mapped =
    Option.get (State_effect.map original (Change_set.desc changes))
  in
  let target = Option.get (State_effect.get Target.effect_key mapped) in
  assert (Selection_range.head target.range = 5);
  let scrolled = ref None in
  Layout.reveal target
    ~handlers:[ (fun _ -> assert false) ]
    ~coords_at:(fun _ _ -> assert false)
    ~line_top:(fun pos ->
      assert (pos = 5);
      64.)
    ~set_scroll:(fun ~left ~top -> scrolled := Some (left, top))
    ~direction:Rtl ~offset_width:100. ~offset_height:100. ~covered:[] [];
  assert (!scrolled = Some (-14., 67.));
  let state = Editor_state.create ~doc:(String inserted) () in
  let clipped = Target.clip target state in
  assert (clipped.is_snapshot && Selection_range.head clipped.range = 3)

let scaled_ancestors_use_actual_movement_and_release_margins () =
  let inner_delta = ref None in
  let outer_delta = ref None in
  let inner =
    Layout.element ~bounds:(rect 0. 40. 200. 240.) ~offset_width:100.
      ~offset_height:100. ~client_width:100. ~client_height:100. ~scroll_x:true
      ~scroll_y:true ~stop:false ~contains:(( = ) 1) ~scroll_by:(fun delta ->
        inner_delta := Some delta;
        { delta with dx = 30. })
  in
  let outer =
    Layout.viewport ~bounds:(rect 0. 0. 150. 150.) ~scroll_by:(fun delta ->
        outer_delta := Some delta)
  in
  let covered : int Layout.covered =
    { owner = 1; left = Some 20.; right = None; top = Some 60.; bottom = None }
  in
  Layout.scroll_rect_into_view [ inner; outer ] ~covered:[ covered ] ~side:After
    ~direction:Ltr ~x:Start ~y:Center ~x_margin:5. ~y_margin:5.
    (rect 170. 200. 180. 220.);
  assert (!inner_delta = Some { dx = 72.5; dy = 30. });
  assert (!outer_delta = Some { dx = 105.; dy = 15. })

let panels_follow_facet_order_and_retain_constructor_identity () =
  let top context = ref (context, Panel.Top) in
  let first = Panel.define top and second = Panel.define top in
  let bottom = Panel.define (fun context -> ref (context, Panel.Bottom)) in
  let placement instance = snd !instance in
  let state, initial =
    Panel.reconcile ~context:1 ~placement Panel.empty
      [ Some first; None; Some bottom; Some second ]
  in
  assert (List.length initial.added = 3);
  let previous_first = Option.get (Panel.find state first) in
  let previous_second = Option.get (Panel.find state second) in
  let previous_bottom = Option.get (Panel.find state bottom) in
  let _, next =
    Panel.reconcile ~context:2 ~placement state [ Some second; Some first ]
  in
  assert (next.added = []);
  assert (
    List.nth next.top 0 == previous_second
    && List.nth next.top 1 == previous_first);
  assert (next.bottom = [] && List.hd next.removed_bottom == previous_bottom)

let gutters_apply_marker_priority_and_preserve_vertical_gaps () =
  let document = Heightmap.Document.of_line_lengths [ 2; 2; 3 ] in
  let oracle = Heightmap.oracle ~line_height:10. document in
  let heights = Heightmap.create ~oracle ~decorations:[] in
  let blocks =
    List.map
      (fun pos -> Heightmap.line_at heights ~oracle (By_pos pos))
      [ 0; 3; 6 ]
  in
  let local = Gutter.marker ~element_class:"local" ~content:"custom" () in
  let shared = Gutter.marker ~element_class:"shared" () in
  let fallback = Gutter.marker ~element_class:"fallback" () in
  let config : string Gutter.config =
    {
      markers = [ Range_set.singleton (Gutter.at 6 local) ];
      render_empty_elements = false;
      line_marker =
        (fun block _ -> if block.from = 6 then Some fallback else None);
      widget_marker = (fun _ _ -> None);
    }
  in
  match
    Gutter.rows config ~viewport_from:0 ~padding_top:4. ~scale_y:2.
      ~line_classes:[ Range_set.singleton (Gutter.at 6 shared) ]
      ~widget_classes:[] blocks
  with
  | [ row ] ->
      assert (row.block.from = 6 && row.height = 5. && row.above = 12.);
      assert (
        Gutter.row_class row.markers = "cm-gutterElement fallback local shared");
      let format block =
        Gutter.line_number
          ~line_number_at:(fun _ -> 3)
          ~format:string_of_int block
      in
      assert (format row.block row.markers = None);
      assert (format row.block [ shared ] = Some "3")
  | _ -> assert false

let layer_updates_consume_only_the_next_compatible_handle () =
  let updates = ref [] and removals = ref [] and draws = ref [] in
  let equal = String.equal in
  let update ~old ~next handle =
    updates := (old, next, handle) :: !updates;
    old.[0] = next.[0]
  in
  let draw marker ~before =
    draws := (marker, before) :: !draws;
    marker
  in
  let remove handle = removals := handle :: !removals in
  let reconcile = Layer.reconcile ~equal ~update ~draw ~remove in
  let layer = reconcile Layer.empty [ "a0"; "b0"; "c0" ] in
  let layer = reconcile layer [ "x0"; "a1"; "b1" ] in
  assert (Layer.handles layer = [ "x0"; "a0"; "b0" ]);
  assert (!removals = [ "c0" ]);
  assert (List.hd !draws = ("x0", Some "a0"));
  let attempted = !updates in
  let same = reconcile layer [ "x0"; "a1"; "b1" ] in
  assert (same == layer && !updates == attempted)

let selection_layers_split_bidi_runs_and_place_ios_handles () =
  let interval from to_ : Layer.interval = { from; to_ } in
  let line = interval 0 8 in
  let geom : Layer.geometry =
    {
      origin = { x = 4.; y = 3. };
      viewport = line;
      visible_ranges = [ line ];
      direction = Ltr;
      editor_bounds = rect 0. 0. 100. 10.;
      content_bounds = rect 0. 0. 100. 10.;
      line_padding_left = 0.;
      line_padding_right = 0.;
      text_indent = 0.;
      line_wrapping = false;
      default_line_height = 10.;
      coords_at =
        (fun pos side ->
          let x =
            match (pos, side) with
            | 4, Layer.After_block -> 80.
            | 7, Layer.Before_block -> 50.
            | _ -> float_of_int pos *. 10.
          in
          Some (rect x 0. x 10.));
      pos_at_coords = (fun ~x:_ ~y:_ -> assert false);
      block_at =
        (fun _ _ -> { interval = line; top = 0.; bottom = 10.; kind = Text 0 });
      text_at_height = (fun _ -> assert false);
      line_at =
        (fun _ ->
          ( line,
            [
              { interval = interval 0 4; direction = Ltr };
              { interval = interval 4 8; direction = Rtl };
            ] ));
    }
  in
  let state =
    Editor_state.create
      ~extensions:(Selection.extension ~cursor_blink_rate:600 ())
      ()
  in
  let config = Selection.config state in
  let selection = Editor_selection.single ~head:7 1 in
  let desktop = Selection.backgrounds ~ios:false config geom selection in
  assert (
    List.map
      (fun (piece : Layer.rectangle) -> (piece.left, piece.width))
      desktop
    = [ (6., Some 30.); (46., Some 30.) ]);
  let ios = Selection.backgrounds ~ios:true config geom selection in
  assert (
    List.map
      (fun (piece : Layer.rectangle) -> (piece.class_name, piece.width))
      ios
    = [
        ("cm-selectionHandle cm-selectionHandle-start", None);
        ("cm-selectionHandle cm-selectionHandle-end", None);
      ]);
  assert (Selection.cursors ~ios:true config geom selection = []);
  assert (List.length (Selection.cursors ~ios:false config geom selection) = 1)

let run () =
  snapshots_map_in_utf16_and_restore_exact_offsets ();
  scaled_ancestors_use_actual_movement_and_release_margins ();
  panels_follow_facet_order_and_retain_constructor_identity ();
  gutters_apply_marker_priority_and_preserve_vertical_gaps ();
  layer_updates_consume_only_the_next_compatible_handle ();
  selection_layers_split_bidi_runs_and_place_ios_handles ();
  print_endline "View surface regressions (6 cases)"
