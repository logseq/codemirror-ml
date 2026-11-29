(* Adapted from @codemirror/view src/heightmap.ts (6.44.2).
   Copyright Marijn Haverbeke and others, MIT. See LICENSE. *)

module Document = struct
  type line = { from : int; to_ : int; number : int }

  module type Source = sig
    type t

    val length : t -> int
    val line_at : t -> int -> line
    val line : t -> int -> line
  end

  type t = { length : int; line_at : int -> line; line : int -> line }

  let length doc = doc.length

  let of_source (type a) (module Source : Source with type t = a) doc =
    {
      length = Source.length doc;
      line_at = Source.line_at doc;
      line = Source.line doc;
    }

  let of_line_lengths lengths =
    let lines = Array.of_list lengths in
    if Array.length lines = 0 then
      invalid_arg "Heightmap.Document.of_line_lengths";
    let offset = ref 0 in
    let lines =
      Array.mapi
        (fun index length ->
          if length < 0 || length >= max_int - !offset then
            invalid_arg "Heightmap.Document.of_line_lengths";
          let from = !offset in
          let to_ = from + length in
          offset := to_ + 1;
          { from; to_; number = index + 1 })
        lines
    in
    let length = !offset - 1 in
    let line_at pos =
      let rec search lo hi =
        if lo = hi then lines.(lo)
        else
          let mid = lo + ((hi - lo) / 2) in
          if pos <= lines.(mid).to_ then search lo mid else search (mid + 1) hi
      in
      search 0 (Array.length lines - 1)
    in
    { length; line_at; line = (fun number -> lines.(number - 1)) }
end

type oracle = {
  doc : Document.t;
  line_wrapping : bool;
  line_height : float;
  line_length : float;
}

let oracle ?(line_wrapping = false) ?(line_height = 14.) ?(line_length = 30.)
    doc =
  if
    (not (Float.is_finite line_height && Float.is_finite line_length))
    || line_height <= 0. || line_length <= 0.
  then invalid_arg "Heightmap.oracle";
  { doc; line_wrapping; line_height; line_length }

let line_height oracle = oracle.line_height

let height_for_line oracle length =
  let lines =
    if oracle.line_wrapping then
      1.
      +. max 0.
           (ceil
              ((float length -. oracle.line_length)
              /. max 1. (oracle.line_length -. 5.)))
    else 1.
  in
  lines *. oracle.line_height

let height_for_gap oracle from to_ =
  let lines =
    float
      ((oracle.doc.line_at to_).number - (oracle.doc.line_at from).number + 1)
  in
  let extra =
    if oracle.line_wrapping then
      max 0.
        (ceil
           ((float (to_ - from) -. (lines *. oracle.line_length *. 0.5))
           /. oracle.line_length))
    else 0.
  in
  (lines +. extra) *. oracle.line_height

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

let rec map_block_heights map block =
  let top = map block.top in
  let height = map (block.top +. block.height) -. top in
  let content =
    match block.content with
    | Composite blocks -> Composite (List.map (map_block_heights map) blocks)
    | content -> content
  in
  { block with top; height; content }

let block_end (block : block_info) = block.from + block.length
let block_bottom (block : block_info) = block.top +. block.height

let join_blocks (left : block_info) (right : block_info) =
  {
    from = left.from;
    length = left.length + right.length;
    top = left.top;
    height = left.height +. right.height;
    content = Composite [ left; right ];
  }

(* Keep groups nested during traversal. Flatten the result once so a line
   containing many adjacent blocks does not repeatedly copy earlier blocks. *)
let flatten_line block =
  let rec collect leaves block =
    match block.content with
    | Composite children -> List.fold_left collect leaves children
    | _ -> block :: leaves
  in
  match block.content with
  | Composite children ->
      {
        block with
        content = Composite (List.rev (List.fold_left collect [] children));
      }
  | _ -> block

type measurement = { height : float; space_before : float }
type changed_range = { from_a : int; to_a : int; from_b : int; to_b : int }
type query = By_pos of int | By_height of float
type text_metrics = { collapsed : int; widget_height : float; breaks : int }

type t = {
  length : int;
  height : float;
  size : int;
  outdated : bool;
  node : node;
}

and node =
  | Gap of { single_line : bool }
  | Line of text_metrics * float
  | Block of Decoration.t * float
  | Branch of t * bool * t

type part = Subtree of t | Break

let length map = map.length
let height map = map.height
let size map = map.size

let rec depth map =
  match map.node with
  | Branch (left, _, right) -> 1 + max (depth left) (depth right)
  | _ -> 1

let plain_text = { collapsed = 0; widget_height = 0.; breaks = 0 }

let leaf ?(outdated = false) length height node =
  { length; height; size = 1; outdated; node }

let empty = leaf ~outdated:true 0 0. (Line (plain_text, 0.))

let gap ?(single_line = false) length =
  leaf ~outdated:true length 0. (Gap { single_line })

let break_length brk = Bool.to_int brk

let branch left brk right =
  {
    length = left.length + break_length brk + right.length;
    height = left.height +. right.height;
    size = left.size + right.size;
    outdated = left.outdated || right.outdated;
    node = Branch (left, brk, right);
  }

let around_break left brk right =
  if brk then left :: Break :: right else left :: right

(* Fresh runs have uniform leaf weights. Build them in linear time without
   repartitioning the input at every level. *)
let of_leaves = function
  | [ Subtree leaf ] -> leaf
  | parts ->
      let count =
        List.fold_left
          (fun count -> function Subtree _ -> count + 1 | Break -> count)
          0 parts
      in
      if count < 2 then invalid_arg "Heightmap.of_leaves";
      let leaves = Array.make count empty and breaks = Array.make count false in
      let rec load index = function
        | [] -> ()
        | Subtree leaf :: rest ->
            leaves.(index) <- leaf;
            load (index + 1) rest
        | Break :: rest ->
            breaks.(index - 1) <- true;
            load index rest
      in
      let rec build from to_ =
        if to_ - from = 1 then leaves.(from)
        else
          let middle = from + ((to_ - from) / 2) in
          branch (build from middle) breaks.(middle - 1) (build middle to_)
      in
      load 0 parts;
      build 0 count

(* Balance by leaf count. Open a retained subtree only if it prevents a
   balanced split, so replacing a range can reuse the other subtrees. *)
let rec of_parts = function
  | [ Subtree tree ] -> tree
  | [] | [ Break ] -> invalid_arg "Heightmap.of_parts"
  | parts ->
      (* Consume whichever side has the smaller weight until the splice is
         balanced. The untouched document remains in retained subtrees. *)
      let rec partition parts lo hi before after before_size after_size =
        if lo = hi then
          match (before, after) with
          | Subtree { node = Branch (left, brk, right); size; _ } :: rest, _
            when before_size > 2 * after_size ->
              reopen left brk right rest after (before_size - size) after_size
          | _, Subtree { node = Branch (left, brk, right); size; _ } :: rest
            when after_size > 2 * before_size ->
              reopen left brk right before rest before_size (after_size - size)
          | _ -> (before, after)
        else if before_size < after_size then
          let part = parts.(lo) in
          let weight =
            match part with Subtree tree -> tree.size | Break -> 0
          in
          partition parts (lo + 1) hi (part :: before) after
            (before_size + weight) after_size
        else
          let part = parts.(hi - 1) in
          let weight =
            match part with Subtree tree -> tree.size | Break -> 0
          in
          partition parts lo (hi - 1) before (part :: after) before_size
            (after_size + weight)
      and reopen left brk right before after before_size after_size =
        let parts =
          Array.of_list (around_break (Subtree left) brk [ Subtree right ])
        in
        partition parts 0 (Array.length parts) before after before_size
          after_size
      in
      let parts = Array.of_list parts in
      let before, after = partition parts 0 (Array.length parts) [] [] 0 0 in
      let before, brk, after =
        match (before, after) with
        | Break :: before, after | before, Break :: after ->
            (before, true, after)
        | _ -> (before, false, after)
      in
      branch (of_parts (List.rev before)) brk (of_parts after)

let balanced left brk right =
  if left.size > 2 * right.size || right.size > 2 * left.size then
    of_parts (around_break (Subtree left) brk [ Subtree right ])
  else branch left brk right

let block_content deco =
  let widget = Decoration.widget_of deco in
  match Decoration.block_type deco with
  | Some Widget_before -> Widget_before widget
  | Some Widget_after -> Widget_after widget
  | Some Widget_range -> Widget_range widget
  | None -> assert false

let main_block map content space_before top offset =
  {
    from = offset;
    length = map.length;
    top = top +. space_before;
    height = map.height -. space_before;
    content;
  }

let space_block top offset height =
  { from = offset; length = 0; top; height; content = Widget_range None }

type gap_metrics = {
  first_line : int;
  last_line : int;
  per_line : float;
  per_char : float;
}

let gap_metrics map oracle offset =
  let first_line = (oracle.doc.line_at offset).number in
  let last_line = (oracle.doc.line_at (offset + map.length)).number in
  let lines = last_line - first_line + 1 in
  if oracle.line_wrapping then
    let total_per_line = min map.height (oracle.line_height *. float lines) in
    let per_char =
      if map.length > lines + 1 then
        (map.height -. total_per_line) /. float (map.length - lines - 1)
      else 0.
    in
    {
      first_line;
      last_line;
      per_line = total_per_line /. float lines;
      per_char;
    }
  else
    {
      first_line;
      last_line;
      per_line = map.height /. float lines;
      per_char = 0.;
    }

let text_block (line : Document.line) top height =
  {
    from = line.from;
    length = line.to_ - line.from;
    top;
    height;
    content = Text 0;
  }

let gap_at_height map oracle y top offset =
  let metrics = gap_metrics map oracle offset in
  if oracle.line_wrapping then
    let guess =
      if y < oracle.line_height || map.height = 0. then offset
      else
        offset
        + int_of_float
            (floor
               ((max 0. (min 1. ((y -. top) /. map.height)) *. float map.length)
               +. 0.5))
    in
    let line = oracle.doc.line_at guess in
    let height =
      metrics.per_line +. (float (line.to_ - line.from) *. metrics.per_char)
    in
    text_block line (max top (y -. (height /. 2.))) height
  else
    let index =
      if metrics.per_line = 0. then metrics.last_line - metrics.first_line
      else
        int_of_float
          (max 0.
             (min
                (float (metrics.last_line - metrics.first_line))
                (floor ((y -. top) /. metrics.per_line))))
    in
    text_block
      (oracle.doc.line (metrics.first_line + index))
      (top +. (metrics.per_line *. float index))
      metrics.per_line

let rec block_at_height map oracle y top offset =
  match map.node with
  | Branch (left, brk, right) ->
      let middle = top +. left.height in
      if y < middle then block_at_height left oracle y top offset
      else
        block_at_height right oracle y middle
          (offset + left.length + break_length brk)
  | Gap _ -> gap_at_height map oracle y top offset
  | Line (text, space) ->
      leaf_at_height map (Text text.breaks) space y top offset
  | Block (deco, space) ->
      leaf_at_height map (block_content deco) space y top offset

and leaf_at_height map content space y top offset =
  if space > 0. && y < top +. space then space_block top offset space
  else main_block map content space top offset

let leaf_line map content space top offset =
  let main = main_block map content space top offset in
  if space > 0. then join_blocks (space_block top offset space) main else main

type internal_query = Position of int | Height of float | Position_only of int

let rec find_line map oracle query top offset =
  match map.node with
  | Branch (left, brk, right) ->
      let right_top = top +. left.height in
      let right_offset = offset + left.length + break_length brk in
      let on_left =
        match query with
        | Position pos | Position_only pos -> pos < right_offset
        | Height y -> y < right_top
      in
      let base =
        if on_left then find_line left oracle query top offset
        else find_line right oracle query right_top right_offset
      in
      if
        brk
        ||
        if on_left then block_end base < right_offset
        else base.from > right_offset
      then base
      else
        let at_boundary =
          match query with
          | Position_only _ -> Position_only right_offset
          | _ -> Position right_offset
        in
        if on_left then
          join_blocks base
            (find_line right oracle at_boundary right_top right_offset)
        else join_blocks (find_line left oracle at_boundary top offset) base
  | Line (text, space) -> leaf_line map (Text text.breaks) space top offset
  | Block (deco, space) -> leaf_line map (block_content deco) space top offset
  | Gap _ -> (
      match query with
      | Height y -> gap_at_height map oracle y top offset
      | Position_only pos -> text_block (oracle.doc.line_at pos) 0. 0.
      | Position pos ->
          let metrics = gap_metrics map oracle offset in
          let line = oracle.doc.line_at pos in
          let above = line.number - metrics.first_line in
          let height =
            metrics.per_line
            +. (float (line.to_ - line.from) *. metrics.per_char)
          in
          let line_top =
            top
            +. (metrics.per_line *. float above)
            +. (metrics.per_char *. float (line.from - offset - above))
          in
          text_block line
            (max top (min line_top (top +. map.height -. height)))
            height)

let block_at map ~oracle y = block_at_height map oracle y 0. 0

let line_at map ~oracle query =
  let query =
    match query with
    | By_pos pos -> Position (max 0 (min map.length pos))
    | By_height y -> Height y
  in
  flatten_line (find_line map oracle query 0. 0)

let iter_lines map ~oracle ~from ~to_ f =
  let rec iter map top offset from to_ =
    match map.node with
    | Branch (left, true, right) ->
        let right_offset = offset + left.length + 1 in
        if from < right_offset then iter left top offset from to_;
        if to_ >= right_offset then
          iter right (top +. left.height) right_offset from to_
    | Branch (left, false, right) ->
        let right_offset = offset + left.length in
        let mid = find_line map oracle (Position right_offset) top offset in
        if from < mid.from then
          iter left top offset from (min to_ (mid.from - 1));
        if block_end mid >= from && mid.from <= to_ then f (flatten_line mid);
        if to_ > block_end mid then
          iter right (top +. left.height) right_offset
            (max from (block_end mid + 1))
            to_
    | Gap _ ->
        let from = max from offset and to_ = min to_ (offset + map.length) in
        if from <= to_ then
          let metrics = gap_metrics map oracle offset in
          let first = oracle.doc.line_at from in
          let above = first.number - metrics.first_line in
          let line_top =
            top
            +. (metrics.per_line *. float above)
            +. (metrics.per_char *. float (from - offset - above))
          in
          let rec loop (line : Document.line) top =
            let height =
              metrics.per_line
              +. (metrics.per_char *. float (line.to_ - line.from))
            in
            f (text_block line top height);
            if line.to_ < to_ then
              loop (oracle.doc.line (line.number + 1)) (top +. height)
          in
          loop first line_top
    | Line _ | Block _ ->
        if from <= offset + map.length && to_ >= offset then
          f (flatten_line (find_line map oracle (Position offset) top offset))
  in
  if from <= to_ then iter map 0. 0 from to_

let estimated_text_height oracle text length =
  max text.widget_height (height_for_line oracle (length - text.collapsed))
  +. (float text.breaks *. oracle.line_height)

let build_parts ?height_changed oracle decorations from to_ =
  let nodes = ref [] and pos = ref from and written_to = ref from in
  let line_end = ref None in
  let push tree = nodes := Subtree tree :: !nodes in
  let plain length = leaf length 0. (Line (plain_text, 0.)) in
  let covered () =
    match !nodes with
    | Subtree { node = Block (deco, _); _ } :: _ -> Decoration.end_side deco > 0
    | _ -> false
  in
  let blank_content from to_ =
    gap ~single_line:((oracle.doc.line_at from).to_ = to_) (to_ - from)
  in
  let ends_with_break () =
    match !nodes with [] | Break :: _ -> true | _ -> false
  in
  let line_break () = nodes := Break :: !nodes in
  let enter_line () =
    if Option.is_none !line_end then (
      let line = oracle.doc.line_at !pos in
      line_end := Some line.to_;
      if !written_to < line.from then (
        if !written_to < line.from - 1 || ends_with_break () then
          push (blank_content !written_to (line.from - 1));
        line_break ());
      if !pos > line.from then push (plain (!pos - line.from));
      written_to := !pos)
  in
  let span ~from:_ ~to_ =
    (match !line_end with
    | None -> ()
    | Some line_end_pos ->
        let stop = min to_ line_end_pos in
        let length = stop - !pos in
        (match !nodes with
        | Subtree ({ node = Line _; _ } as tree) :: rest ->
            nodes := Subtree { tree with length = tree.length + length } :: rest
        | _ -> if length > 0 || not (covered ()) then push (plain length));
        written_to := stop;
        if to_ > stop then (
          line_break ();
          incr written_to;
          line_end := None));
    pos := to_
  in
  let ensure_line () =
    enter_line ();
    match !nodes with
    | Subtree { node = Line _; _ } :: _ -> ()
    | _ -> push (plain 0)
  in
  let point ~from ~to_ deco =
    let length = to_ - from in
    (if length > 0 || Decoration.height_relevant deco then
       let height, breaks =
         match Decoration.widget_of deco with
         | None -> (0., 0)
         | Some widget ->
             let height = Decoration.Widget.estimated_height widget in
             ( (if height < 0. then oracle.line_height else height),
               Decoration.Widget.line_breaks widget )
       in
       if Decoration.is_block deco then (
         enter_line ();
         if Decoration.start_side deco > 0 && not (covered ()) then
           ensure_line ();
         push (leaf length height (Block (deco, 0.)));
         pos := !pos + length;
         written_to := !pos)
       else if length > 0 || breaks > 0 || height >= 5. then (
         ensure_line ();
         (match !nodes with
         | Subtree ({ node = Line (metrics, _); _ } as tree) :: rest ->
             let metrics =
               {
                 collapsed = metrics.collapsed + length;
                 widget_height = max metrics.widget_height height;
                 breaks = metrics.breaks + breaks;
               }
             in
             nodes :=
               Subtree
                 {
                   tree with
                   length = tree.length + length;
                   node = Line (metrics, 0.);
                 }
               :: rest
         | _ -> assert false);
         pos := !pos + length;
         written_to := !pos));
    match !line_end with
    | Some line_end_pos when line_end_pos < !pos ->
        line_end := Some (oracle.doc.line_at !pos).to_
    | _ -> ()
  in
  Decoration.iter_height_spans decorations ~from ~to_ ~span ~point;
  (match !nodes with
  | Subtree { node = Line _; _ } :: _ when Option.is_some !line_end -> ()
  | _ when Option.is_some !line_end && not (covered ()) -> push (plain 0)
  | [] | Break :: _ -> push (blank_content !written_to !pos)
  | _ when !written_to < !pos -> push (blank_content !written_to !pos)
  | _ -> ());
  List.rev_map
    (function
      | Subtree ({ node = Line (metrics, _); _ } as tree) ->
          (* Like CodeMirror's builder, count the height estimate of a fresh
             text block even when another block offsets the change. *)
          Option.iter (fun changed -> changed := true) height_changed;
          Subtree
            {
              tree with
              height = estimated_text_height oracle metrics tree.length;
            }
      | part -> part)
    !nodes

(* Retain everything before or after an old line boundary, keeping the
   separating newline available for the splice. *)
let rec decompose_left map to_ tail =
  match map.node with
  | Gap _ -> Subtree (gap (to_ - 1)) :: Break :: tail
  | Branch (left, brk, right) ->
      if to_ <= left.length then decompose_left left to_ tail
      else
        let boundary = left.length + break_length brk in
        let tail =
          if to_ > boundary then decompose_left right (to_ - boundary) tail
          else tail
        in
        around_break (Subtree left) brk tail
  | _ -> Subtree map :: tail

let rec decompose_right map from tail =
  match map.node with
  | Gap _ -> Break :: Subtree (gap (map.length - from - 1)) :: tail
  | Branch (left, brk, right) ->
      let boundary = left.length + break_length brk in
      if from >= boundary then decompose_right right (from - boundary) tail
      else
        let tail = Subtree right :: tail in
        let tail = if brk then Break :: tail else tail in
        if from < left.length then decompose_right left from tail else tail
  | _ -> Subtree map :: tail

let stitch left right =
  match (List.rev left, right) with
  | ( Break :: Subtree { node = Gap _; length = a; _ } :: rest,
      Subtree { node = Gap _; length = b; _ } :: right )
  | ( Subtree { node = Gap _; length = a; _ } :: rest,
      Break :: Subtree { node = Gap _; length = b; _ } :: right ) ->
      List.rev_append rest (Subtree (gap (a + 1 + b)) :: right)
  | reversed, right -> List.rev_append reversed right

let epsilon = 0.001

let same_node_kind a b =
  match (a.node, b.node) with
  | Gap _, Gap _ | Line _, Line _ | Block _, Block _ | Branch _, Branch _ ->
      true
  | _ -> false

let rec replace ~height_changed map from to_ parts =
  let result = replace_subtree ~height_changed map from to_ parts in
  if
    (not (same_node_kind map result))
    || abs_float (map.height -. result.height) > epsilon
  then height_changed := true;
  result

and replace_subtree ~height_changed map from to_ parts =
  match map.node with
  | (Branch _ | Gap _) when from = 0 && to_ = map.length -> of_leaves parts
  | Branch (left, brk, right) ->
      let boundary = left.length + break_length brk in
      if to_ < boundary then
        balanced (replace ~height_changed left from to_ parts) brk right
      else if from > left.length then
        balanced left brk
          (replace ~height_changed right (from - boundary) (to_ - boundary)
             parts)
      else of_parts (splice map from to_ parts)
  | Gap _ -> of_parts (splice map from to_ parts)
  | Line (_, previous_space) -> (
      match parts with
      | [ Subtree tree ] when abs (map.length - tree.length) < 10 -> (
          match tree.node with
          | Gap { single_line = true } ->
              leaf ~outdated:map.outdated tree.length map.height
                (Line (plain_text, previous_space))
          | Line _ -> { tree with height = map.height }
          | _ -> tree)
      | _ -> of_leaves parts)
  | Block _ -> of_leaves parts

and splice map from to_ parts =
  let left = if from > 0 then decompose_left map from [] else [] in
  let right = if to_ < map.length then decompose_right map to_ [] else [] in
  stitch (stitch left parts) right

type measurement_cursor = {
  first : int;
  mutable remaining : measurement list;
  mutable gaps : (int * int) list;
}

let update_heights map oracle force cursor =
  let changed = ref false in
  let track_height old_height new_height =
    if abs_float (old_height -. new_height) > epsilon then changed := true
  in
  let intersects_gap cursor from to_ =
    let rec discard_expired = function
      | (_, stop) :: rest when stop <= from -> discard_expired rest
      | gaps -> gaps
    in
    (* Measurements are consumed in document order, so an expired gap never
       needs to be tested again. *)
    cursor.gaps <- discard_expired cursor.gaps;
    match cursor.gaps with (start, _) :: _ -> start < to_ | [] -> false
  in
  let rec update map offset =
    let end_pos = offset + map.length in
    let measured =
      match cursor with
      | Some cursor when cursor.first <= end_pos && cursor.remaining <> [] ->
          Some cursor
      | _ -> None
    in
    if not (force || map.outdated || Option.is_some measured) then map
    else
      match map.node with
      | Branch (left, brk, right) ->
          let new_left = update left offset in
          let new_right =
            update right (offset + left.length + break_length brk)
          in
          if left == new_left && right == new_right then map
          else
            let result = balanced new_left brk new_right in
            if Option.is_some measured then
              track_height map.height result.height;
            result
      | Gap _ -> (
          match measured with
          | None -> estimate_gap map offset
          | Some cursor -> materialize_gap offset end_pos cursor)
      | Line (metrics, old_space) ->
          let height, space, in_gap =
            take_measurement map old_space offset measured
          in
          let height, space =
            if force || map.outdated || in_gap then (
              let estimate = estimated_text_height oracle metrics map.length in
              track_height height estimate;
              (estimate, 0.))
            else (height, space)
          in
          if (not map.outdated) && height = map.height && space = old_space then
            map
          else leaf map.length height (Line (metrics, space))
      | Block (deco, old_space) ->
          let height, space, _ =
            take_measurement map old_space offset measured
          in
          if (not map.outdated) && height = map.height && space = old_space then
            map
          else leaf map.length height (Block (deco, space))
  and take_measurement map old_space offset = function
    | Some ({ first; remaining = next :: rest; _ } as cursor)
      when first <= offset ->
        cursor.remaining <- rest;
        track_height map.height next.height;
        let in_gap = intersects_gap cursor offset (offset + map.length) in
        (next.height, next.space_before, in_gap)
    | _ -> (map.height, old_space, false)
  and estimate_gap map offset =
    let height = height_for_gap oracle offset (offset + map.length) in
    track_height map.height height;
    if (not map.outdated) && height = map.height then map
    else { map with height; outdated = false }
  and materialize_gap offset end_pos cursor =
    let start = max offset cursor.first in
    let rec collect pos number nodes =
      match cursor.remaining with
      | next :: rest when pos <= end_pos ->
          let line = oracle.doc.line number in
          if line.from <> pos then
            invalid_arg "Heightmap.measure: expected a line start";
          cursor.remaining <- rest;
          let tree =
            leaf (line.to_ - pos) next.height
              (Line (plain_text, next.space_before))
          in
          let nodes = around_break (Subtree tree) (nodes <> []) nodes in
          collect (line.to_ + 1) (number + 1) nodes
      | _ ->
          let nodes =
            if pos > end_pos then nodes
            else Subtree (estimated_gap pos end_pos) :: Break :: nodes
          in
          (* A measured line replaces part of the gap, so its shape is new
             even if the estimated total height was exact. *)
          changed := true;
          of_leaves (List.rev nodes)
    and estimated_gap from to_ =
      leaf (to_ - from)
        (height_for_gap oracle from to_)
        (Gap { single_line = false })
    in
    let initial =
      if start > offset then [ Subtree (estimated_gap offset (start - 1)) ]
      else []
    in
    collect start (oracle.doc.line_at start).number initial
  in
  let result = update map 0 in
  (result, !changed)

let create ~oracle ~decorations =
  let map =
    of_leaves (build_parts oracle decorations 0 (Document.length oracle.doc))
  in
  fst (update_heights map oracle false None)

let apply_changes_with_flag map ~old_doc ~oracle ~decorations changes =
  let old_oracle = { oracle with doc = old_doc } in
  let old_length = Document.length old_doc
  and new_length = Document.length oracle.doc in
  let rec validate prev_a prev_b = function
    | [] ->
        if old_length - prev_a <> new_length - prev_b then
          invalid_arg "Heightmap.apply_changes"
    | { from_a; to_a; from_b; to_b } :: rest ->
        if
          from_a < prev_a || from_b < prev_b || to_a < from_a || to_b < from_b
          || to_a > old_length || to_b > new_length
          || from_a - prev_a <> from_b - prev_b
        then invalid_arg "Heightmap.apply_changes";
        validate to_a to_b rest
  in
  if map.length <> old_length then
    invalid_arg "Heightmap.apply_changes: old document length";
  validate 0 0 changes;
  let height_changed = ref false in
  let rec apply map = function
    | [] ->
        let result, estimates_changed = update_heights map oracle false None in
        (result, !height_changed || estimates_changed)
    | change :: rest ->
        let find pos = find_line map old_oracle (Position_only pos) 0. 0 in
        let start = find change.from_a in
        let end_pos =
          if block_end start >= change.to_a then block_end start
          else block_end (find change.to_a)
        in
        let rec extend start change = function
          | earlier :: rest when start.from <= earlier.to_a ->
              let start =
                if earlier.from_a < start.from then find earlier.from_a
                else start
              in
              extend start earlier rest
          | rest ->
              (start.from, change.from_b + start.from - change.from_a, rest)
        in
        let new_end = change.to_b + end_pos - change.to_a in
        let old_start, new_start, rest = extend start change rest in
        let parts =
          build_parts ~height_changed oracle decorations new_start new_end
        in
        apply (replace ~height_changed map old_start end_pos parts) rest
  in
  apply map (List.rev changes)

let apply_changes map ~old_doc ~oracle ~decorations changes =
  fst (apply_changes_with_flag map ~old_doc ~oracle ~decorations changes)

let measure map ~oracle ?(force = false) ?(gaps = []) ~from measurements =
  if Document.length oracle.doc <> map.length || from < 0 || from > map.length
  then invalid_arg "Heightmap.measure";
  List.iter
    (fun { height; space_before } ->
      if
        (not (Float.is_finite height && Float.is_finite space_before))
        || space_before < 0. || space_before > height
      then invalid_arg "Heightmap.measure: invalid block height")
    measurements;
  let gaps = List.stable_sort (fun (a, _) (b, _) -> Int.compare a b) gaps in
  update_heights map oracle force
    (Some { first = from; remaining = measurements; gaps })

let to_debug_string map =
  let buffer = Buffer.create 64 in
  let rec write map =
    match map.node with
    | Gap _ -> Printf.bprintf buffer "gap(%d)" map.length
    | Block _ -> Printf.bprintf buffer "block(%d)" map.length
    | Line (text, _) ->
        Printf.bprintf buffer "line(%d" map.length;
        if text.collapsed > 0 then Printf.bprintf buffer "-%d" text.collapsed;
        if text.widget_height > 0. then
          Printf.bprintf buffer ":%g" text.widget_height;
        Buffer.add_char buffer ')'
    | Branch (left, brk, right) ->
        write left;
        Buffer.add_char buffer (if brk then ' ' else '-');
        write right
  in
  write map;
  Buffer.contents buffer
