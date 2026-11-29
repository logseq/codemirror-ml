(* Adapts native scrollports to CodeMirror View's scroll policy (dom.ts). *)
module Layout = Codemirror_ml_view__Scroll_layout
module Target = Codemirror_ml_view__Scroll_target

type result = [ `Unavailable | `Unchanged | `Scrolled ]

let rect (bounds : Geometry.rect) : Layout.rect =
  {
    left = bounds.left;
    right = bounds.right;
    top = bounds.top;
    bottom = bounds.bottom;
  }

let rec contains (surface : ('custom, 'node) Surface.t) root node =
  surface.same root node
  ||
  match surface.parent node with
  | Some parent -> contains surface root parent
  | None -> false

let result moved = if moved then `Scrolled else `Unchanged

let ancestor surface changed (target : 'node Geometry.scroll_target) =
  let bounds = rect target.bounds in
  let width = bounds.right -. bounds.left in
  let height = bounds.bottom -. bounds.top in
  let contains owner =
    match target.element with
    | Some element -> contains surface element owner
    | None -> false
  in
  let scroll_by (delta : Layout.delta) : Layout.delta =
    let moved =
      target.scroll_by
        { x = delta.dx /. target.scale.x; y = delta.dy /. target.scale.y }
    in
    if moved.x <> 0. || moved.y <> 0. then changed := true;
    { dx = moved.x *. target.scale.x; dy = moved.y *. target.scale.y }
  in
  (* Native bounds already exclude scrollbars, and the exact scale is
     known. Convert the callback here so browser scale heuristics never
     round a native transform to the nearest CSS scale. *)
  Layout.element ~bounds ~offset_width:width ~offset_height:height
    ~client_width:width ~client_height:height ~scroll_x:target.scroll_x
    ~scroll_y:target.scroll_y ~stop:target.stop_at_boundary ~contains ~scroll_by

let restore target line_top (scroller : 'node Geometry.scroll_target) =
  if Option.is_none scroller.element then `Unavailable
  else
    let head = Codemirror_ml_state.Selection_range.head target.Target.range in
    match line_top head with
    | None -> `Unavailable
    | Some top ->
        let offset = scroller.offset () in
        let dx =
          if scroller.scroll_x then target.x_margin -. offset.x else 0.
        in
        let dy =
          if scroller.scroll_y then top -. target.y_margin -. offset.y else 0.
        in
        if dx = 0. && dy = 0. then `Unchanged
        else
          let moved = scroller.scroll_by { x = dx; y = dy } in
          result (moved.x <> 0. || moved.y <> 0.)

let apply ?(covered = fun () -> []) (host : ('custom, 'node) Host.t) ~coords_at
    ~line_top (target : Target.t) =
  match host.geometry.viewport () with
  | None -> `Unavailable
  | Some viewport -> (
      match host.geometry.scroll_targets () with
      | [] -> `Unavailable
      | scroller :: _ when target.is_snapshot ->
          restore target line_top scroller
      | scroller :: _ as targets -> (
          let coords_at pos side =
            let affinity =
              match side with
              | Layout.Before -> Geometry.Before
              | After -> After
            in
            Option.map rect (coords_at affinity pos)
          in
          match Layout.range_rect ~coords_at target.range with
          | None -> `Unavailable
          | Some (bounds, side) ->
              let direction =
                match viewport.direction with
                | Geometry.Left_to_right -> Layout.Ltr
                | Right_to_left -> Rtl
              in
              let width =
                (scroller.bounds.right -. scroller.bounds.left)
                /. scroller.scale.x
              in
              let height =
                (scroller.bounds.bottom -. scroller.bounds.top)
                /. scroller.scale.y
              in
              let clamp size margin = max (min margin size) (-.size) in
              let changed = ref false in
              let ancestors =
                List.map (ancestor host.surface changed) targets
              in
              Layout.scroll_rect_into_view ancestors ~covered:(covered ()) ~side
                ~direction ~x:target.x ~y:target.y
                ~x_margin:(clamp width target.x_margin)
                ~y_margin:(clamp height target.y_margin)
                bounds;
              result !changed))
