module View = Codemirror_ml_view
module State = Codemirror_ml_state
module Mounted = Editor_render.Mounted
module G = Geometry

type 'a node = 'a Fake_host.node
type 'a piece = Text | Widget of 'a node | Gap of 'a node
type 'a cell = { cluster : G.cluster; piece : 'a piece }
type 'a row = {
  range : G.range;
  rect : G.rect;
  cells : 'a cell array;
  logical_order : int array option;
}

type 'a line = {
  tile : 'a node Mounted.t;
  rows : 'a row array;
  height : float;
  width : float;
  spacers : ('a node * G.rect) list;
  mutable placed : (float * 'a row array) option;
}

type 'a t = {
  fake : 'a Fake_host.t;
  shaper : Layout_shaper.t;
  widget_size : 'a -> G.point;
  direction : G.direction;
  mutable wrapping : bool;
  mutable width : float;
  mutable tab_size : int;
  mutable cache : (int, 'a line) Hashtbl.t;
  mutable line_rows : (int, 'a row array) Hashtbl.t;
  mutable rows : 'a row array;
  mutable block_widgets : ('a node * G.rect) list;
  mutable size : G.point;
}

let create fake ~shaper ~widget_size ~direction ~wrapping ~width =
  { fake; shaper; widget_size; direction; wrapping; width; tab_size = 4;
    cache = Hashtbl.create 32; line_rows = Hashtbl.create 32;
    rows = [||]; block_widgets = []; size = { x = width; y = 0. } }

let rect ~left ~top ~width ~height : G.rect =
  { left; top; right = left +. width; bottom = top +. height }

let translate_y y (r : G.rect) =
  { r with top = r.top +. y; bottom = r.bottom +. y }

let translate_x x (r : G.rect) =
  { r with left = r.left +. x; right = r.right +. x }

let union (a : G.rect) (b : G.rect) : G.rect =
  { left = min a.left b.left; top = min a.top b.top;
    right = max a.right b.right; bottom = max a.bottom b.bottom }

let from = Mounted.from
let to_ = Mounted.to_
let line_height t = t.shaper.metrics.line_height
let is_gap = function Gap _ -> true | Text | Widget _ -> false

let logical_order cells =
  let order i j =
    let a = cells.(i).cluster.range and b = cells.(j).cluster.range in
    let by_start = Int.compare a.from b.from in
    if by_start = 0 then Int.compare a.to_ b.to_ else by_start
  in
  let n = Array.length cells in
  let rec sorted i = i >= n || (order (i - 1) i <= 0 && sorted (i + 1)) in
  if sorted 1 then None
  else
    let indices = Array.init n Fun.id in
    Array.stable_sort order indices;
    Some indices

let widget t tile w =
  let node = Mounted.node tile in
  match Option.bind w View.View_state.line_gap_widget with
  | Some (size, true) -> (Gap node, { G.x = 0.; y = size })
  | Some (size, false) -> (Gap node, { G.x = size; y = 0. })
  | None ->
      let hint =
        Option.fold ~none:0. ~some:View.Decoration.Widget.estimated_height w
      in
      let fallback = { G.x = 0.; y = max 0. hint } in
      let size =
        match Option.bind w View.Decoration.Widget.text with
        | Some text ->
            let rows =
              t.shaper.shape ~direction:t.direction ~tab_size:t.tab_size
                ~wrap_width:None ~first_x:0. text
            in
            let width =
              Array.fold_left
                (fun width (row : Layout_shaper.row) -> max width row.advance)
                0. rows
            in
            { G.x = width; y = max fallback.y (line_height t) }
        | None ->
            (match Fake_host.content t.fake node with
            | Surface.Custom payload -> t.widget_size payload
            | Element | Text _ -> fallback)
      in
      if not (Float.is_finite size.x && Float.is_finite size.y
              && size.x >= 0. && size.y >= 0.) then
        invalid_arg "Retained_host: invalid widget size";
      (Widget node, size)

let shape_line t tile =
  let rows = ref [] and cells = ref [] and texts = ref [] and spacers = ref [] in
  let text_start = ref 0 and text_end = ref 0 in
  let row_from = ref (from tile) and x = ref 0. and y = ref 0. in
  let height = ref (line_height t) and widest = ref 0. in
  let wrap_width = if t.wrapping then Some t.width else None in
  let finish to_ =
    let inset =
      match t.direction with
      | G.Right_to_left -> max 0. (t.width -. !x)
      | Left_to_right -> 0.
    in
    let cells_in_order =
      List.rev_map
        (fun cell ->
          if inset = 0. then cell
          else
            let rect = translate_x inset cell.cluster.rect in
            { cell with cluster = { cell.cluster with rect } })
        !cells
      |> Array.of_list
    in
    let range = { G.from = !row_from; to_ } in
    let rect = rect ~left:inset ~top:!y ~width:!x ~height:!height in
    rows :=
      { range; rect; cells = cells_in_order;
        logical_order = logical_order cells_in_order } :: !rows;
    widest := max !widest rect.right;
    y := !y +. !height;
    height := line_height t;
    x := 0.;
    row_from := to_;
    cells := []
  in
  let add ~from ~to_ ~advance ~height direction piece =
    let rect = rect ~left:!x ~top:!y ~width:advance ~height in
    let cluster = { G.range = { from; to_ }; rect; direction } in
    cells := { cluster; piece } :: !cells;
    x := !x +. advance
  in
  let flush () =
    match !texts with
    | [] -> ()
    | texts_rev ->
        texts := [];
        let text = match texts_rev with [ text ] -> text | _ ->
          Codemirror_unicode.Utf16.concat (List.rev texts_rev)
        in
        let shaped =
          t.shaper.shape ~direction:t.direction ~tab_size:t.tab_size
            ~wrap_width ~first_x:!x text
        in
        Array.iteri
          (fun i (row : Layout_shaper.row) ->
            if i > 0 then finish (!text_start + row.from);
            Array.iter
              (fun (cluster : Layout_shaper.cluster) ->
                add ~from:(!text_start + cluster.from)
                  ~to_:(!text_start + cluster.to_) ~advance:cluster.advance
                  ~height:(line_height t) cluster.direction Text)
              row.clusters)
          shaped
  in
  let rec visit child =
    match Mounted.content child with
    | View.Tile.Text text ->
        if !texts <> [] && from child <> !text_end then flush ();
        if !texts = [] then text_start := from child;
        text_end := to_ child;
        texts := text :: !texts
    | Widget { value; _ } ->
        flush ();
        let piece, size = widget t child value in
        (match piece with
        | Gap node when size.y > 0. ->
            if !cells <> [] || !row_from < from child then finish (from child);
            let rect = rect ~left:0. ~top:!y ~width:t.width ~height:size.y in
            spacers := (node, rect) :: !spacers;
            y := !y +. size.y;
            row_from := to_ child
        | Text | Widget _ | Gap _ ->
            if t.wrapping && !x > 0. && !x +. size.x > t.width then
              finish (from child);
            height := max !height size.y;
            let height = if is_gap piece then line_height t else size.y in
            add ~from:(from child) ~to_:(to_ child) ~advance:size.x ~height
              t.direction piece)
    | Mark _ -> List.iter visit (Mounted.children child)
    | Buffer _ | Break | Line _ | Block_wrapper _ | Gap _ -> ()
  in
  List.iter visit (Mounted.children tile);
  flush ();
  finish (to_ tile);
  { tile; rows = Array.of_list (List.rev !rows); height = !y;
    width = !widest; spacers = !spacers; placed = None }

let set_rect t tile r = Fake_host.set_rect t.fake (Mounted.node tile) (Some r)

let update t ~width ~tab_size ~wrapping tiles =
  let old_cache = t.cache in
  let reuse =
    width = t.width && tab_size = t.tab_size && wrapping = t.wrapping
  in
  t.width <- width;
  t.tab_size <- tab_size;
  t.wrapping <- wrapping;
  let next_cache = Hashtbl.create (Hashtbl.length old_cache) in
  let line_rows = Hashtbl.create (Hashtbl.length old_cache) in
  let rows = ref [] and y = ref 0. and widest = ref width in
  let block_widgets = ref [] in
  let place_line tile =
    let id = Fake_host.node_id t.fake (Mounted.node tile) in
    let line =
      match Hashtbl.find_opt old_cache id with
      | Some line when reuse && line.tile == tile -> line
      | _ -> shape_line t tile
    in
    Hashtbl.add next_cache id line;
    let offset = !y in
    let place_cell cell =
      let rect = translate_y offset cell.cluster.rect in
      (match cell.piece with
       | Widget node | Gap node -> Fake_host.set_rect t.fake node (Some rect)
       | Text -> ());
      { cell with cluster = { cell.cluster with rect } }
    in
    let absolute =
      match line.placed with
      | Some (previous, rows) when previous = offset -> rows
      | _ ->
          List.iter
            (fun (node, rect) ->
              Fake_host.set_rect t.fake node (Some (translate_y offset rect)))
            line.spacers;
          let absolute =
            Array.map
              (fun row ->
                { row with rect = translate_y offset row.rect;
                           cells = Array.map place_cell row.cells })
              line.rows
          in
          line.placed <- Some (offset, absolute);
          absolute
    in
    Array.iter (fun row -> rows := row :: !rows) absolute;
    Hashtbl.add line_rows id absolute;
    set_rect t tile (rect ~left:0. ~top:!y ~width:(max width line.width)
                       ~height:line.height);
    y := !y +. line.height;
    widest := max !widest line.width
  in
  let rec place tile =
    match Mounted.content tile with
    | View.Tile.Line _ -> place_line tile
    | Block_wrapper _ ->
        let top = !y in
        List.iter place (Mounted.children tile);
        set_rect t tile (rect ~left:0. ~top ~width ~height:(!y -. top))
    | Widget { value; _ } ->
        let piece, size = widget t tile value in
        let rect = rect ~left:0. ~top:!y ~width:size.x ~height:size.y in
        set_rect t tile rect;
        (match piece with
         | Widget node -> block_widgets := (node, rect) :: !block_widgets
         | Text | Gap _ -> ());
        widest := max !widest size.x;
        y := !y +. size.y
    | Gap _ ->
        let node = Mounted.node tile in
        let height =
          match Fake_host.placement t.fake node with
          | Some r -> max 0. (r.bottom -. r.top)
          | None -> 0.
        in
        set_rect t tile (rect ~left:0. ~top:!y ~width ~height);
        y := !y +. height
    | Mark _ | Text _ | Buffer _ | Break -> ()
  in
  List.iter place tiles;
  t.cache <- next_cache;
  t.rows <- Array.of_list (List.rev !rows);
  t.line_rows <- line_rows;
  t.block_widgets <- List.rev !block_widgets;
  t.size <- { x = !widest; y = !y }

let clear t =
  Hashtbl.clear t.cache;
  Hashtbl.clear t.line_rows;
  t.rows <- [||];
  t.block_widgets <- [];
  t.size <- { x = t.width; y = 0. }

let size t = t.size
let rows t = t.rows
let block_widgets t = t.block_widgets
let line_rows t node = Hashtbl.find_opt t.line_rows (Fake_host.node_id t.fake node)

let lower_index length before =
  let rec loop l r =
    if l >= r then l
    else
      let m = l + ((r - l) / 2) in
      if before m then loop (m + 1) r else loop l m
  in
  loop 0 length

let lower_bound array before =
  lower_index (Array.length array) (fun i -> before array.(i))

let start_edge (cluster : G.cluster) =
  match cluster.direction with
  | G.Left_to_right -> cluster.rect.left
  | Right_to_left -> cluster.rect.right

let end_edge (cluster : G.cluster) =
  match cluster.direction with
  | G.Left_to_right -> cluster.rect.right
  | Right_to_left -> cluster.rect.left

let hit_test t (p : G.point) =
  let i = lower_bound t.rows (fun row -> row.rect.bottom <= p.y) in
  if i = Array.length t.rows || p.y < t.rows.(i).rect.top then None
  else
    let row = t.rows.(i) in
    let n = Array.length row.cells in
    if n = 0 then Some { G.pos = row.range.from; affinity = Neutral }
    else
      let i =
        lower_bound row.cells (fun cell -> cell.cluster.rect.right <= p.x)
        |> min (n - 1)
      in
      let { cluster = c; piece } = row.cells.(i) in
      match piece with
      | Gap _ when p.x >= c.rect.left && p.x < c.rect.right -> None
      | Text | Widget _ | Gap _ ->
          let left = p.x <= c.rect.left +. ((c.rect.right -. c.rect.left) /. 2.) in
          let start = left = (c.direction = Left_to_right) in
          if start then Some { G.pos = c.range.from; affinity = After }
          else Some { G.pos = c.range.to_; affinity = Before }

let pos_rows t pos ~visit =
  let start = lower_bound t.rows (fun row -> row.range.to_ < pos) in
  let rec loop i =
    if i < Array.length t.rows && t.rows.(i).range.from <= pos then (
      visit t.rows.(i);
      loop (i + 1))
  in
  loop start

let pos_cells row pos visit =
  let get i =
    let i = match row.logical_order with Some order -> order.(i) | None -> i in
    row.cells.(i)
  in
  let n = Array.length row.cells in
  let start = lower_index n (fun i -> (get i).cluster.range.to_ < pos) in
  let rec loop i =
    if i < n then
      let cell = get i in
      if cell.cluster.range.from <= pos then (
        visit cell;
        loop (i + 1))
  in
  loop start

let caret t affinity pos =
  let before = ref None and after = ref None and empty = ref None in
  let set slot r x =
    slot := Some { G.left = x; right = x; top = r.G.top; bottom = r.bottom }
  in
  pos_rows t pos ~visit:(fun row ->
      if Array.length row.cells = 0 then set empty row.rect row.rect.left;
      pos_cells row pos
        (fun { cluster = c; piece } ->
          if c.range.from < pos && pos <= c.range.to_
             && (not (is_gap piece) || pos = c.range.to_) then
            set before row.rect (end_edge c);
          if c.range.from <= pos && pos < c.range.to_
             && (not (is_gap piece) || pos = c.range.from) then
            set after row.rect (start_edge c)));
  let use a b = match !a with Some _ as result -> result | None -> !b in
  match (if affinity = G.Before then use before after else use after before) with
  | Some _ as result -> result
  | None -> !empty

let grapheme t pos =
  let result = ref None in
  pos_rows t pos ~visit:(fun row ->
      pos_cells row pos
        (fun { cluster = c; piece } ->
          match piece with
          | Text when c.range.from <= pos && pos < c.range.to_ ->
              result := Some c.rect
          | Text | Widget _ | Gap _ -> ()));
  !result

let range_rects t (range : G.range) =
  let start = lower_bound t.rows (fun row -> row.range.to_ <= range.from) in
  let rev = ref [] in
  let rec loop i =
    if i < Array.length t.rows && t.rows.(i).range.from < range.to_ then (
      let current = ref None in
      let flush () = Option.iter (fun r -> rev := r :: !rev) !current; current := None in
      Array.iter
        (fun { cluster = c; piece } ->
          if not (is_gap piece) && c.range.from < range.to_ && c.range.to_ > range.from
          then (
            let r = c.rect in
            match !current with
            | Some a when a.G.right = r.left -> current := Some (union a r)
            | _ -> flush (); current := Some r)
          else flush ())
        t.rows.(i).cells;
      flush ();
      loop (i + 1))
  in
  loop start;
  List.rev !rev
