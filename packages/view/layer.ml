(* Based on CodeMirror View's layer.ts, MIT licensed. *)
open Codemirror_ml_state

type placement = Above | Below
type order_key = unit ref

let order : (order_key, order_key list) Facet.t = Facet.define_list ()
let order_key () : order_key = ref ()
let register_order key = Facet.of_ order key
let same_order_key (left : order_key) right = left == right

let order_changed before after =
  Editor_state.facet before order != Editor_state.facet after order

let order_index state key =
  let rec find index = function
    | [] -> index
    | head :: tail ->
        if same_order_key head key then index else find (index + 1) tail
  in
  find 0 (Editor_state.facet state order)

let z_index placement ~index =
  (match placement with Above -> 150 | Below -> -1) - index

let needs_measure ~update_requested ~geometry_changed =
  update_requested || geometry_changed

let measure_on_document_update ?(enabled = true) () = enabled

type ('marker, 'handle) drawn = ('marker * 'handle) list

let empty = []
let handles drawn = List.map snd drawn

let reconcile ~equal ~update ~draw ~remove old markers =
  let rec same old markers =
    match (old, markers) with
    | [], [] -> true
    | (before, _) :: old, after :: markers ->
        equal after before && same old markers
    | _ -> false
  in
  let rec sync result old = function
    | [] ->
        List.iter (fun (_, handle) -> remove handle) old;
        List.rev result
    | next :: rest -> (
        match old with
        | (previous, handle) :: tail when update ~old:previous ~next handle ->
            sync ((next, handle) :: result) tail rest
        | _ ->
            let before =
              match old with [] -> None | (_, handle) :: _ -> Some handle
            in
            let handle = draw next ~before in
            sync ((next, handle) :: result) old rest)
  in
  if same old markers then old else sync [] old markers

type rectangle = {
  class_name : string;
  left : float;
  top : float;
  width : float option;
  height : float;
}

let equal_rectangle (left : rectangle) right = left = right
let can_update_rectangle ~old ~next = old.class_name = next.class_name

type origin = { x : float; y : float }

let origin ~direction ~(bounds : Scroll_layout.rect) ~client_width ~scroll_left
    ~scroll_top ~scale_x ~scale_y =
  let left =
    match direction with
    | Scroll_layout.Ltr -> bounds.left
    | Rtl -> bounds.right -. (client_width *. scale_x)
  in
  {
    x = left -. (scroll_left *. scale_x);
    y = bounds.top -. (scroll_top *. scale_y);
  }

type interval = { from : int; to_ : int }
type association = Before | After | Before_block | After_block
type block_kind = Text of int | Widget

type block = {
  interval : interval;
  top : float;
  bottom : float;
  kind : block_kind;
}

type span = { interval : interval; direction : Scroll_layout.direction }

type geometry = {
  origin : origin;
  viewport : interval;
  visible_ranges : interval list;
  direction : Scroll_layout.direction;
  editor_bounds : Scroll_layout.rect;
  content_bounds : Scroll_layout.rect;
  line_padding_left : float;
  line_padding_right : float;
  text_indent : float;
  line_wrapping : bool;
  default_line_height : float;
  coords_at : int -> association -> Scroll_layout.rect option;
  pos_at_coords : x:float -> y:float -> int option;
  block_at : int -> Scroll_layout.side -> block;
  text_at_height : float -> bool;
  line_at : int -> interval * span list;
}

let wrapped_line geometry pos side inside =
  match geometry.coords_at pos side with
  | None -> inside
  | Some coords -> (
      let y = (coords.top +. coords.bottom) /. 2. in
      let left =
        geometry.pos_at_coords ~x:(geometry.editor_bounds.left +. 1.) ~y
      in
      let right =
        geometry.pos_at_coords ~x:(geometry.editor_bounds.right -. 1.) ~y
      in
      match (left, right) with
      | Some left, Some right ->
          {
            from = max inside.from (min left right);
            to_ = min inside.to_ (max left right);
          }
      | _ -> inside)

let visual_line geometry (block : block) pos side =
  match block.kind with
  | Widget -> None
  | Text breaks ->
      Some
        (if geometry.line_wrapping || breaks <> 0 then
           wrapped_line geometry pos side block.interval
         else block.interval)

type measured_line = {
  top : float;
  bottom : float;
  edges : (float * float) list;
}

let measure_line geometry ~left_side ~right_side ~from ~to_ (line : interval) =
  let from_open = Option.is_none from and to_open = Option.is_none to_ in
  let start = Option.value from ~default:line.from
  and stop = Option.value to_ ~default:line.to_ in
  let add_span measured from to_ from_open to_open direction =
    let from_side = if from = line.to_ then Before_block else After_block in
    let to_side = if to_ = line.from then After_block else Before_block in
    let start = geometry.coords_at from from_side in
    let stop = geometry.coords_at to_ to_side in
    match (start, stop) with
    | Some start, Some stop ->
        let ltr = geometry.direction = Scroll_layout.Ltr in
        let left, right =
          match direction with
          | Scroll_layout.Ltr ->
              ( (if ltr && from_open then left_side else start.left),
                if ltr && to_open then right_side else stop.right )
          | Rtl ->
              ( (if (not ltr) && to_open then left_side else stop.left),
                if (not ltr) && from_open then right_side else start.right )
        in
        {
          top = min (min start.top stop.top) measured.top;
          bottom = max (max start.bottom stop.bottom) measured.bottom;
          edges = (left, right) :: measured.edges;
        }
    | _ -> measured
  in
  let rec add_spans measured (doc_line : interval) pos limit = function
    | [] -> measured
    | span :: rest ->
        let from = span.interval.from + doc_line.from in
        let to_ = span.interval.to_ + doc_line.from in
        if from >= limit then measured
        else
          let measured =
            if to_ > pos then
              add_span measured (max from pos) (min to_ limit)
                (from_open && from <= start)
                (to_open && to_ >= stop)
                span.direction
            else measured
          in
          add_spans measured doc_line pos limit rest
  in
  let rec add_lines measured pos limit =
    let doc_line, spans = geometry.line_at pos in
    let measured = add_spans measured doc_line pos limit spans in
    let next = doc_line.to_ + 1 in
    if next < limit then add_lines measured next limit else measured
  in
  let measured =
    List.fold_left
      (fun measured (visible : interval) ->
        if visible.to_ > start && visible.from < stop then
          add_lines measured (max visible.from start) (min visible.to_ stop)
        else measured)
      { top = 1e9; bottom = -1e9; edges = [] }
      geometry.visible_ranges
  in
  if measured.edges = [] then
    add_span measured start stop from_open to_open geometry.direction
  else measured

let rectangles_for_range geometry ~class_name range =
  let piece left top right bottom =
    {
      class_name;
      left = left -. geometry.origin.x;
      top = top -. geometry.origin.y;
      width = Some (max 0. (right -. left));
      height = bottom -. top;
    }
  in
  if Selection_range.is_empty range then
    let side = if Selection_range.assoc range < 0 then Before else After in
    match geometry.coords_at (Selection_range.head range) side with
    | None -> []
    | Some pos ->
        [ { (piece pos.left pos.top pos.right pos.bottom) with width = None } ]
  else
    let from = Selection_range.from range and to_ = Selection_range.to_ range in
    if to_ <= geometry.viewport.from || from >= geometry.viewport.to_ then []
    else
      let visible_from = max from geometry.viewport.from in
      let visible_to = min to_ geometry.viewport.to_ in
      let start_block = geometry.block_at visible_from After in
      let end_block = geometry.block_at visible_to Before in
      let start_line =
        visual_line geometry start_block visible_from After_block
      in
      let end_line = visual_line geometry end_block visible_to Before_block in
      let left_side =
        geometry.content_bounds.left +. geometry.line_padding_left
        +. min 0. geometry.text_indent
      in
      let right_side =
        geometry.content_bounds.right -. geometry.line_padding_right
      in
      let measure = measure_line geometry ~left_side ~right_side in
      let pieces measured tail =
        List.rev_map
          (fun (left, right) -> piece left measured.top right measured.bottom)
          measured.edges
        @ tail
      in
      match (start_line, end_line) with
      | Some first, Some last when first = last ->
          pieces (measure ~from:(Some from) ~to_:(Some to_) first) []
      | _ ->
          let widget_y block_top =
            let y = geometry.content_bounds.top +. block_top in
            { top = y; bottom = y; edges = [] }
          in
          let top =
            match start_line with
            | Some line -> measure ~from:(Some from) ~to_:None line
            | None -> widget_y start_block.bottom
          in
          let bottom =
            match end_line with
            | Some line -> measure ~from:None ~to_:(Some to_) line
            | None -> widget_y end_block.top
          in
          let start = Option.value start_line ~default:start_block.interval in
          let stop = Option.value end_line ~default:end_block.interval in
          let both_text =
            Option.is_some start_line && Option.is_some end_line
          in
          let has_widget_lines =
            match start_block.kind with
            | Text breaks ->
                breaks > 1
                && top.bottom +. (geometry.default_line_height /. 2.)
                   < bottom.top
            | Widget -> false
          in
          if
            (start.to_ < stop.from - if both_text then 1 else 0)
            || has_widget_lines
          then
            let between = piece left_side top.bottom right_side bottom.top in
            pieces top (between :: pieces bottom [])
          else
            let middle = (top.bottom +. bottom.top) /. 2. in
            if top.bottom < bottom.top && geometry.text_at_height middle then
              pieces
                { top with bottom = middle }
                (pieces { bottom with top = middle } [])
            else pieces top (pieces bottom [])
