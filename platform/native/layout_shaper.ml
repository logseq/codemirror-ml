module Bidi = Codemirror_ml_view.Bidi
module Grapheme = Codemirror_unicode.Grapheme
module Utf16 = Codemirror_unicode.Utf16

type cluster = {
  from : int;
  to_ : int;
  advance : float;
  direction : Geometry.direction;
}

type row = { from : int; to_ : int; advance : float; clusters : cluster array }

type t = {
  metrics : Geometry.font_metrics;
  shape :
    direction:Geometry.direction ->
    tab_size:int ->
    wrap_width:float option ->
    first_x:float ->
    Utf16.t ->
    row array;
}

type order = Uniform of Geometry.direction | Mixed of int array

let geometry_direction = function
  | Bidi.Ltr -> Geometry.Left_to_right
  | Bidi.Rtl -> Geometry.Right_to_left

let visual_order direction text length =
  if length > Bidi.max_bidi_line then Uniform Geometry.Left_to_right
  else
    let direction =
      match direction with
      | Geometry.Left_to_right -> Bidi.Ltr
      | Geometry.Right_to_left -> Bidi.Rtl
    in
    let spans = Bidi.compute_order text direction [] in
    match spans with
    | [| span |] -> Uniform (geometry_direction (Bidi.direction_of_span span))
    | _ ->
        (* Bidi emits spans from the paragraph's leading edge. Assign each
           unit its physical rank and encode RTL with a negative rank. *)
        let ranks = Array.make length 0 and next = ref 1 in
        let count = Array.length spans in
        for i = 0 to count - 1 do
          let span = spans.(if direction = Bidi.Ltr then i else count - 1 - i) in
          (match Bidi.direction_of_span span with
          | Bidi.Ltr ->
              for pos = span.from to span.to_ - 1 do
                ranks.(pos) <- !next + pos - span.from
              done
          | Bidi.Rtl ->
              for pos = span.from to span.to_ - 1 do
                ranks.(pos) <- -(!next + span.to_ - 1 - pos)
              done);
          next := !next + span.to_ - span.from
        done;
        Mixed ranks

let cluster_direction order from =
  match order with
  | Uniform direction -> direction
  | Mixed ranks ->
      if ranks.(from) < 0 then Geometry.Right_to_left else Geometry.Left_to_right

let visual_clusters order reversed =
  let clusters = Array.of_list reversed in
  (match order with
  | Uniform Geometry.Right_to_left -> ()
  | Uniform Geometry.Left_to_right ->
      let length = Array.length clusters in
      for i = 0 to (length / 2) - 1 do
        let j = length - 1 - i in
        let cluster = clusters.(i) in
        clusters.(i) <- clusters.(j);
        clusters.(j) <- cluster
      done
  | Mixed ranks ->
      Array.sort
        (fun (a : cluster) (b : cluster) ->
          Int.compare (abs ranks.(a.from)) (abs ranks.(b.from)))
        clusters);
  clusters

let zero_width = function
  | 0x00ad | 0x034f | 0x061c | 0x180e | 0xfeff -> true
  | unit ->
      (unit >= 0x200b && unit <= 0x200f)
      || (unit >= 0x202a && unit <= 0x202e)
      || (unit >= 0x2060 && unit <= 0x2064)
      || (unit >= 0x2066 && unit <= 0x206f)

let rec all_zero_width text from to_ =
  from = to_
  || (zero_width (Utf16.get text from) && all_zero_width text (from + 1) to_)

let monospace ~advance ~line_height =
  if not (Float.is_finite advance && advance > 0.) then
    invalid_arg "Layout_shaper.monospace: invalid advance";
  if not (Float.is_finite line_height && line_height > 0.) then
    invalid_arg "Layout_shaper.monospace: invalid line height";
  let ascent = line_height *. 0.8 in
  let metrics : Geometry.font_metrics =
    {
      text_height = line_height;
      line_height;
      average_char_width = advance;
      ascent;
      descent = line_height -. ascent;
    }
  in
  let shape ~direction ~tab_size ~wrap_width ~first_x text =
    if not (Float.is_finite first_x && first_x >= 0.) then
      invalid_arg "Layout_shaper.monospace: invalid first_x";
    let wrap_width = Option.value wrap_width ~default:infinity in
    if not (wrap_width >= 0.) then
      invalid_arg "Layout_shaper.monospace: invalid wrap width";
    let length = Utf16.length text in
    let order = visual_order direction text length in
    let tab_cells = float_of_int (max 1 tab_size) in
    let first_phase = mod_float first_x (tab_cells *. advance) /. advance in
    let row from to_ used reversed =
      {
        from;
        to_;
        advance = used *. advance;
        clusters = visual_clusters order reversed;
      }
    in
    let rec scan rows reversed row_from inset phase used from =
      if from = length then
        Array.of_list (List.rev (row row_from from used reversed :: rows))
      else
        let to_ = Grapheme.find_cluster_break text from in
        let first = Utf16.get text from in
        let tab = first = 0x09 in
        let cells =
          if tab then tab_cells -. mod_float (phase +. used) tab_cells
          else if zero_width first && all_zero_width text (from + 1) to_ then 0.
          else 1.
        in
        let direction = cluster_direction order from in
        if
          cells > 0. && (inset > 0. || used > 0.)
          && (used +. cells) *. advance > wrap_width -. inset
        then
          let rows = row row_from from used reversed :: rows in
          let cells = if tab then tab_cells else cells in
          let cluster = { from; to_; advance = cells *. advance; direction } in
          scan rows [ cluster ] from 0. 0. cells to_
        else
          let cluster = { from; to_; advance = cells *. advance; direction } in
          scan rows (cluster :: reversed) row_from inset phase (used +. cells) to_
    in
    scan [] [] 0 first_x first_phase 0. 0
  in
  { metrics; shape }
