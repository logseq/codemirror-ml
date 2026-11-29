(* Adapted from @codemirror/view src/viewstate.ts (6.44.2).
   Copyright Marijn Haverbeke and others, MIT. See LICENSE. *)

open Codemirror_ml_state
module Scaler = View_state_scaler
module Line_gaps = View_state_line_gaps

type viewport = { from : int; to_ : int }

type pixel_viewport = {
  left : float;
  right : float;
  top : float;
  bottom : float;
}

type direction = Ltr | Rtl

type metrics = {
  line_height : float;
  char_width : float;
  text_height : float;
  line_length : float;
  line_wrapping : bool;
}

let default_metrics =
  {
    line_height = 14.;
    char_width = 7.;
    text_height = 14.;
    line_length = 30.;
    line_wrapping = false;
  }

type geometry = {
  pixel_viewport : pixel_viewport;
  content_width : float;
  content_height : float;
  editor_width : float;
  editor_height : float;
  padding_top : float;
  padding_bottom : float;
  scale_x : float;
  scale_y : float;
  scroll_offset : float;
  scrolled_to_bottom : bool;
  editor_in_window : bool;
  direction : direction;
}

let initial_geometry =
  {
    pixel_viewport = { left = 0.; right = 0.; top = 0.; bottom = 0. };
    content_width = 0.;
    content_height = 0.;
    editor_width = 0.;
    editor_height = 0.;
    padding_top = 0.;
    padding_bottom = 0.;
    scale_x = 1.;
    scale_y = 1.;
    scroll_offset = 0.;
    scrolled_to_bottom = false;
    editor_in_window = true;
    direction = Ltr;
  }

type scroll_alignment = Nearest | Start | End | Center
type scroll_target = { range : Selection_range.t; y : scroll_alignment }

type scroll_anchor =
  | At_position of { pos : int; top : float }
  | At_end of float

type scroll_adjustment = Scroll_by of float | Scroll_to_bottom

type flags = {
  height_changed : bool;
  geometry_changed : bool;
  viewport_changed : bool;
  viewport_moved : bool;
}

type block_info = {
  from : int;
  length : int;
  top : float;
  height : float;
  content : block_content;
}

and block_content =
  | Text of int
  | Widget_before of Decoration.Widget.t option
  | Widget_after of Decoration.Widget.t option
  | Widget_range of Decoration.Widget.t option
  | Composite of block_info list

let block_end (block : block_info) = block.from + block.length
let block_bottom (block : block_info) = block.top +. block.height

type line_gap = Line_gaps.t = {
  from : int;
  to_ : int;
  size : float;
  display_size : float;
  vertical : bool;
}

let line_gap_widget = Line_gaps.widget

type t = {
  state : Editor_state.t;
  doc : Heightmap.Document.t;
  decorations : Decoration.set list;
  metrics : metrics;
  geometry : geometry;
  oracle : Heightmap.oracle;
  heights : Heightmap.t;
  viewport : viewport;
  lines : Heightmap.block_info array;
  windows : viewport list;
  visible : viewport list;
  in_view : bool;
  scaler : Scaler.t;
  gaps : line_gap list;
  gap_decorations : Decoration.set;
  scroll_target : scroll_target option;
  anchor : (scroll_anchor * float) option;
}

module Source = struct
  type t = Text.t

  let length = Text.length

  let of_bounds ({ from; to_; number } : Text.line_bounds) :
      Heightmap.Document.line =
    { from; to_; number }

  let line doc number = of_bounds (Text.line_bounds doc number)
  let line_at doc pos = of_bounds (Text.line_bounds_at doc pos)
end

let viewport t = t.viewport
let render_windows t = t.windows
let visible_ranges t = t.visible
let line_gaps t = t.gaps
let line_gap_decorations t = t.gap_decorations
let metrics t = t.metrics
let geometry t = t.geometry
let in_view t = t.in_view
let scroll_target t = t.scroll_target
let scroll_anchor t = Option.map fst t.anchor

let clear_scroll_anchor t =
  if Option.is_none t.anchor then t else { t with anchor = None }

let clear_scroll_target t =
  if Option.is_none t.scroll_target then t
  else { t with scroll_target = None; anchor = None }

let document_height t = Scaler.to_pixels t.scaler (Heightmap.height t.heights)

let content_height t =
  document_height t +. t.geometry.padding_top +. t.geometry.padding_bottom

let valid_positive fallback value =
  if Float.is_finite value && value > 0. then value else fallback

let clean_metrics previous next =
  {
    line_height = valid_positive previous.line_height next.line_height;
    char_width = valid_positive previous.char_width next.char_width;
    text_height = valid_positive previous.text_height next.text_height;
    line_length = valid_positive previous.line_length next.line_length;
    line_wrapping = next.line_wrapping;
  }

let oracle doc metrics =
  Heightmap.oracle ~line_wrapping:metrics.line_wrapping
    ~line_height:metrics.line_height ~line_length:metrics.line_length doc

let rec scale_block scaler (block : Heightmap.block_info) : block_info =
  let top = Scaler.to_pixels scaler block.top in
  let bottom = Scaler.to_pixels scaler (Heightmap.block_bottom block) in
  let content =
    match block.content with
    | Text breaks -> Text breaks
    | Widget_before widget -> Widget_before widget
    | Widget_after widget -> Widget_after widget
    | Widget_range widget -> Widget_range widget
    | Composite blocks -> Composite (List.map (scale_block scaler) blocks)
  in
  {
    from = block.from;
    length = block.length;
    top;
    height = bottom -. top;
    content;
  }

let viewport_line_blocks t =
  Array.to_list t.lines |> List.map (scale_block t.scaler)

let find_viewport_line lines ~before ~contains =
  let rec search low high =
    if low >= high then
      if low < Array.length lines && contains lines.(low) then Some lines.(low)
      else None
    else
      let mid = low + ((high - low) / 2) in
      if before lines.(mid) then search (mid + 1) high else search low mid
  in
  search 0 (Array.length lines)

let query_pos t pos = Heightmap.line_at t.heights ~oracle:t.oracle (By_pos pos)

let query_height t y =
  Heightmap.line_at t.heights ~oracle:t.oracle (By_height y)

let line_block_at t pos =
  let block =
    match
      find_viewport_line t.lines
        ~before:(fun b -> Heightmap.block_end b < pos)
        ~contains:(fun (b : Heightmap.block_info) -> b.from <= pos)
    with
    | Some block -> block
    | None -> query_pos t pos
  in
  scale_block t.scaler block

let scroll_adjustment t =
  if Option.is_some t.scroll_target || t.geometry.editor_height <= 0. then None
  else
    let needs_adjustment previous_scale before after =
      let delta = (after /. t.geometry.scale_y) -. (before /. previous_scale) in
      if abs_float delta > 1. then Some delta else None
    in
    match t.anchor with
    | Some (At_position { pos; top }, previous_scale) ->
        needs_adjustment previous_scale top (line_block_at t pos).top
        |> Option.map (fun delta -> Scroll_by delta)
    | Some (At_end height, previous_scale) ->
        needs_adjustment previous_scale height (document_height t)
        |> Option.map (fun _ -> Scroll_to_bottom)
    | None -> None

let line_block_at_height t pixels =
  let y = Scaler.of_pixels t.scaler pixels in
  let block =
    match
      find_viewport_line t.lines
        ~before:(fun b -> Heightmap.block_bottom b < y)
        ~contains:(fun (b : Heightmap.block_info) -> b.top <= y)
    with
    | Some block -> block
    | None -> query_height t y
  in
  scale_block t.scaler block

let element_at_height t pixels =
  Heightmap.block_at t.heights ~oracle:t.oracle
    (Scaler.of_pixels t.scaler pixels)
  |> scale_block t.scaler

let selection t = Editor_selection.main (Editor_state.selection t.state)
let scroll_head target = Selection_range.head target.range
let contains (range : viewport) pos = range.from <= pos && pos <= range.to_

let line_range (line : Heightmap.block_info) : viewport =
  { from = line.from; to_ = Heightmap.block_end line }

let visible_y t =
  let pixels = t.geometry.pixel_viewport in
  (Scaler.of_pixels t.scaler pixels.top, Scaler.of_pixels t.scaler pixels.bottom)

let margin = 1_000.
let clamp ~low ~high value = max low (min high value)

let viewport_for t bias target =
  let margin_top = 0.5 -. clamp ~low:(-0.5) ~high:0.5 (bias /. margin /. 2.) in
  let viewport_at top bottom : viewport =
    {
      from = (query_height t top).from;
      to_ = Heightmap.block_end (query_height t bottom);
    }
  in
  let top, bottom = visible_y t in
  let viewport =
    viewport_at
      (top -. (margin_top *. margin))
      (bottom +. ((1. -. margin_top) *. margin))
  in
  match target with
  | Some target when not (contains viewport (scroll_head target)) ->
      let pixels = t.geometry.pixel_viewport in
      let height = min t.geometry.editor_height (pixels.bottom -. pixels.top) in
      let head = scroll_head target in
      let line = query_pos t head in
      let edge = Heightmap.block_bottom line in
      let top =
        match target.y with
        | Center -> (line.top +. edge -. height) /. 2.
        | Start -> line.top
        | Nearest when head < viewport.from -> line.top
        | Nearest | End -> edge -. height
      in
      viewport_at (top -. (margin /. 2.)) (top +. height +. (margin /. 2.))
  | _ -> viewport

let appropriate t (viewport : viewport) bias =
  if not t.in_view then true
  else
    let top = (query_pos t viewport.from).top in
    let bottom = Heightmap.block_bottom (query_pos t viewport.to_) in
    let visible_top, visible_bottom = visible_y t in
    let cover bias = max 10. (min bias (margin /. 4.)) in
    (viewport.from = 0 || top <= visible_top -. cover (-.bias))
    && (viewport.to_ = Heightmap.Document.length t.doc
       || bottom >= visible_bottom +. cover bias)
    && top > visible_top -. (2. *. margin)
    && bottom < visible_bottom +. (2. *. margin)

let cached_lines t =
  let lines = ref [] in
  Heightmap.iter_lines t.heights ~oracle:t.oracle ~from:t.viewport.from
    ~to_:t.viewport.to_ (fun block -> lines := block :: !lines);
  Array.of_list (List.rev !lines)

let refresh_windows t =
  let add windows pos =
    if List.exists (fun range -> contains range pos) windows then windows
    else line_range (query_pos t pos) :: windows
  in
  let main = selection t in
  let windows =
    add
      (add [ t.viewport ] (Selection_range.anchor main))
      (Selection_range.head main)
    |> List.sort (fun (a : viewport) (b : viewport) ->
        Int.compare a.from b.from)
  in
  let scaler =
    let height = Heightmap.height t.heights in
    if height <= Scaler.max_height then Scaler.identity
    else
      let layout (range : viewport) =
        let top = (query_pos t range.from).top in
        let bottom = Heightmap.block_bottom (query_pos t range.to_) in
        (range.from, range.to_, top, bottom)
      in
      Scaler.create ~height (List.map layout windows)
  in
  ({ t with windows; scaler }, not (Scaler.equal t.scaler scaler))

let visible_spans t =
  let decorations =
    if t.gaps = [] then t.decorations else t.decorations @ [ t.gap_decorations ]
  in
  View_state_decoration.visible_spans decorations ~from:t.viewport.from
    ~to_:t.viewport.to_
  |> List.map (fun (from, to_) -> ({ from; to_ } : viewport))

let viewport_flags changes old_ranges new_ranges =
  let mapped (before : viewport) (after : viewport) =
    Option.fold changes ~none:false ~some:(fun changes ->
        Change_desc.map_pos changes ~assoc:(-1) before.from = after.from
        && Change_desc.map_pos changes ~assoc:1 before.to_ = after.to_)
  in
  let rec compare changed old_ranges new_ranges =
    match (old_ranges, new_ranges) with
    | [], [] -> (changed, false)
    | before :: old_rest, after :: new_rest when before = after ->
        compare changed old_rest new_rest
    | before :: old_rest, after :: new_rest when mapped before after ->
        compare true old_rest new_rest
    | _ -> (true, true)
  in
  compare false old_ranges new_ranges

let finish_visible previous next ?changes () =
  if
    previous.viewport = next.viewport
    && previous.gap_decorations == next.gap_decorations
    && List.equal ( == ) previous.decorations next.decorations
  then (next, false, false)
  else
    let visible = visible_spans next in
    let viewport_changed, viewport_moved =
      viewport_flags changes previous.visible visible
    in
    ({ next with visible }, viewport_changed, viewport_moved)

let refresh_line_gaps t ~previous ~current ?visual_line_start ?(initial = false)
    () =
  let gaps =
    if
      (not initial) && current = [] && t.viewport.to_ - t.viewport.from <= 4_000
    then []
    else
      let pixels = t.geometry.pixel_viewport in
      let visible_top, visible_bottom = visible_y t in
      let visual_line_start pos =
        match visual_line_start with
        | Some snap
          when List.exists (fun range -> contains range pos) previous.visible ->
            snap pos
        | _ -> None
      in
      Line_gaps.ensure
        {
          decorations = t.decorations;
          selection = selection t;
          scroll_head = Option.map scroll_head t.scroll_target;
          left = pixels.left;
          right = pixels.right;
          visible_top;
          visible_bottom;
          wrapping = t.metrics.line_wrapping;
          left_to_right = t.geometry.direction = Ltr;
          line_height = t.metrics.line_height;
          line_length = t.metrics.line_length;
          char_width = t.metrics.char_width;
          visual_line_start;
        }
        ~current (Array.to_list t.lines)
  in
  if
    gaps = previous.gaps
    && (gaps = []
       || t.geometry.scale_x = previous.geometry.scale_x
          && t.geometry.scale_y = previous.geometry.scale_y)
  then
    { t with gaps = previous.gaps; gap_decorations = previous.gap_decorations }
  else
    let gap_decorations =
      Line_gaps.decorations ~scale_x:t.geometry.scale_x
        ~scale_y:t.geometry.scale_y gaps
    in
    { t with gaps; gap_decorations }

let create ?(metrics = default_metrics) state ~decorations =
  let metrics = clean_metrics default_metrics metrics in
  let doc =
    Heightmap.Document.of_source (module Source) (Editor_state.doc state)
  in
  let oracle = oracle doc metrics in
  let heights = Heightmap.create ~oracle ~decorations in
  let initial =
    {
      state;
      doc;
      decorations;
      metrics;
      geometry = initial_geometry;
      oracle;
      heights;
      viewport = { from = 0; to_ = 0 };
      lines = [||];
      windows = [];
      visible = [];
      in_view = true;
      scaler = Scaler.identity;
      gaps = [];
      gap_decorations = Decoration.none;
      scroll_target = None;
      anchor = None;
    }
  in
  let compute t =
    refresh_windows { t with viewport = viewport_for t 0. None }
  in
  let t, changed = compute initial in
  let t = if changed then fst (compute t) else t in
  let t = { t with lines = cached_lines t } in
  let t = refresh_line_gaps t ~previous:initial ~current:[] ~initial:true () in
  { t with visible = visible_spans t }

let compute_anchor t ~offset ~at_bottom =
  if at_bottom then At_end (document_height t)
  else
    let offset = offset *. t.geometry.scale_y in
    let block =
      line_block_at_height t (offset +. 12. -. t.geometry.padding_top)
    in
    let block =
      if block.from >= t.viewport.from || Array.length t.lines = 0 then block
      else
        let first = scale_block t.scaler t.lines.(0) in
        if first.top -. offset > 200. then block else first
    in
    At_position { pos = block.from; top = block.top }

let mapped_viewport t (viewport : viewport) changes : viewport =
  let from = Change_desc.map_pos changes ~assoc:(-1) viewport.from in
  let to_ = Change_desc.map_pos changes ~assoc:1 viewport.to_ in
  {
    from = (query_pos t from).from;
    to_ = Heightmap.block_end (query_pos t to_);
  }

let outside viewport = function
  | Some target -> not (contains viewport (scroll_head target))
  | None -> false

let update previous ~state ~changes ~decorations ?scroll_target () =
  let text = Editor_state.doc state in
  let length = Text.length text in
  if
    Change_set.length changes <> Heightmap.Document.length previous.doc
    || Change_set.new_length changes <> length
  then invalid_arg "View_state.update: changes do not match document lengths";
  let unchanged = Change_set.is_empty changes in
  let changes = Change_set.desc changes in
  let doc =
    if unchanged then previous.doc
    else Heightmap.Document.of_source (module Source) text
  in
  let oracle =
    if unchanged then previous.oracle else oracle doc previous.metrics
  in
  let height_changes =
    View_state_decoration.height_changes ~old_sets:previous.decorations
      ~new_sets:decorations changes
  in
  let heights, local_height_changed =
    match height_changes with
    | [] -> (previous.heights, false)
    | changes ->
        Heightmap.apply_changes_with_flag previous.heights ~old_doc:previous.doc
          ~oracle ~decorations changes
  in
  let scroll_anchor =
    let geometry = previous.geometry in
    match
      compute_anchor previous ~offset:geometry.scroll_offset
        ~at_bottom:geometry.scrolled_to_bottom
    with
    | At_position { pos; top } ->
        At_position { pos = Change_desc.map_pos changes ~assoc:(-1) pos; top }
    | At_end _ as anchor -> anchor
  in
  let scroll_target =
    match scroll_target with
    | Some target when Selection_range.to_ target.range > length ->
        Some { target with range = Selection_range.cursor length }
    | Some _ as target -> target
    | None when unchanged -> previous.scroll_target
    | None ->
        Option.map
          (fun target ->
            { target with range = Selection_range.map target.range changes })
          previous.scroll_target
  in
  let next =
    {
      previous with
      state;
      doc;
      decorations;
      oracle;
      heights;
      scroll_target;
      anchor = Some (scroll_anchor, previous.geometry.scale_y);
    }
  in
  let viewport =
    if height_changes = [] then previous.viewport
    else mapped_viewport next previous.viewport changes
  in
  let viewport =
    if outside viewport scroll_target || not (appropriate next viewport 0.) then
      viewport_for next 0. scroll_target
    else viewport
  in
  let next, scaler_changed = refresh_windows { next with viewport } in
  let height_changed =
    scaler_changed || local_height_changed
    || Heightmap.height heights <> Heightmap.height previous.heights
  in
  let next =
    if height_changes <> [] || height_changed || viewport <> previous.viewport
    then { next with lines = cached_lines next }
    else next
  in
  let current = Line_gaps.map previous.gaps changes in
  let next = refresh_line_gaps next ~previous ~current () in
  let next, viewport_changed, viewport_moved =
    finish_visible previous next ~changes ()
  in
  ( next,
    {
      height_changed;
      geometry_changed = false;
      viewport_changed;
      viewport_moved;
    } )

let measure previous ~geometry ?metrics ?line_heights ?visual_line_start
    ?(force = false) () =
  let old = previous.geometry in
  let changed_scale old next =
    next > 0.005 && abs_float (next -. old) > 0.005
  in
  let scale_x = valid_positive old.scale_x geometry.scale_x in
  let scale_y = valid_positive old.scale_y geometry.scale_y in
  let geometry =
    if changed_scale old.scale_x scale_x || changed_scale old.scale_y scale_y
    then { geometry with scale_x; scale_y }
    else { geometry with scale_x = old.scale_x; scale_y = old.scale_y }
  in
  let pixels = geometry.pixel_viewport in
  let in_view = pixels.bottom > pixels.top && pixels.right > pixels.left in
  let next = { previous with geometry; in_view } in
  if
    not
      (in_view || geometry.editor_in_window
      || Option.is_some previous.scroll_target)
  then
    ( {
        next with
        geometry =
          {
            geometry with
            content_width = old.content_width;
            editor_height = old.editor_height;
          };
      },
      {
        height_changed = false;
        geometry_changed = false;
        viewport_changed = false;
        viewport_moved = false;
      } )
  else
    let new_metrics =
      match metrics with
      | Some metrics -> clean_metrics previous.metrics metrics
      | None -> previous.metrics
    in
    let refresh =
      force
      || new_metrics.line_wrapping <> previous.metrics.line_wrapping
      || abs_float (new_metrics.line_height -. previous.metrics.line_height)
         > 0.3
      || new_metrics.line_wrapping
         && new_metrics.line_length <> previous.metrics.line_length
    in
    let padding_changed =
      geometry.padding_top <> old.padding_top
      || geometry.padding_bottom <> old.padding_bottom
    in
    let geometry_changed =
      padding_changed
      || new_metrics <> previous.metrics
      || geometry.scale_x <> old.scale_x
      || geometry.scale_y <> old.scale_y
      || geometry.editor_width <> old.editor_width
      || geometry.editor_height <> old.editor_height
      || geometry.content_width <> old.content_width
    in
    let oracle =
      if new_metrics = previous.metrics then previous.oracle
      else oracle previous.doc new_metrics
    in
    let heights =
      if refresh then Heightmap.create ~oracle ~decorations:previous.decorations
      else previous.heights
    in
    let heights, measured_height_changed =
      match line_heights with
      | None -> (heights, false)
      | Some measure ->
          let gaps =
            if not new_metrics.line_wrapping then []
            else List.map (fun gap -> (gap.from, gap.to_)) previous.gaps
          in
          List.fold_left
            (fun (heights, changed) (window : viewport) ->
              let samples = measure window in
              let heights, measured =
                Heightmap.measure heights ~oracle ~gaps ~from:window.from
                  samples
              in
              (heights, changed || measured))
            (heights, false) previous.windows
    in
    let anchor =
      if
        abs_float (geometry.scroll_offset -. old.scroll_offset) <= 1.
        && old.scrolled_to_bottom = geometry.scrolled_to_bottom
      then previous.anchor
      else None
    in
    let anchor =
      match anchor with
      | Some _ as anchor -> anchor
      | None ->
          let anchor =
            compute_anchor previous ~offset:geometry.scroll_offset
              ~at_bottom:geometry.scrolled_to_bottom
          in
          Some (anchor, old.scale_y)
    in
    let next = { next with metrics = new_metrics; oracle; heights; anchor } in
    let next, scaler_changed =
      if heights == previous.heights then (next, false)
      else refresh_windows next
    in
    let top_shift = pixels.top -. old.pixel_viewport.top in
    let bottom_shift = pixels.bottom -. old.pixel_viewport.bottom in
    let bias =
      if top_shift > 0. && bottom_shift > 0. then max top_shift bottom_shift
      else if top_shift < 0. && bottom_shift < 0. then
        min top_shift bottom_shift
      else 0.
    in
    let next, viewport_scaler_changed =
      if
        appropriate next next.viewport bias
        && not (outside next.viewport next.scroll_target)
      then (next, false)
      else
        refresh_windows
          { next with viewport = viewport_for next bias next.scroll_target }
    in
    let height_changed =
      padding_changed || scaler_changed || viewport_scaler_changed
      || measured_height_changed
      || Heightmap.height heights <> Heightmap.height previous.heights
    in
    let next =
      if heights != previous.heights || next.viewport <> previous.viewport then
        { next with lines = cached_lines next }
      else next
    in
    let current = if refresh then [] else previous.gaps in
    let next =
      refresh_line_gaps next ~previous ~current ?visual_line_start ()
    in
    let next, viewport_changed, viewport_moved =
      finish_visible previous next ()
    in
    ( next,
      { height_changed; geometry_changed; viewport_changed; viewport_moved } )
