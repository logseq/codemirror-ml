(* Ported from CodeMirror view 6.44.2 src/decoration.ts and state 6.7.6
   src/rangeset.ts. Both Copyright (C) 2018-2021 by Marijn Haverbeke
   <marijn@haverbeke.berlin> and others and released under the MIT license. *)

module Widget = struct
  type payload = ..

  type t = {
    identity : unit ref;
    estimated_height : float;
    line_breaks : int;
    payload : payload option;
    equal_payload : payload -> bool;
  }

  let make ?(estimated_height = -1.) ?(line_breaks = 0) payload equal_payload =
    { identity = ref (); estimated_height; line_breaks; payload; equal_payload }

  let create ?estimated_height ?line_breaks () =
    make ?estimated_height ?line_breaks None (fun _ -> false)

  let estimated_height t = t.estimated_height
  let line_breaks t = t.line_breaks

  let equal a b =
    a.identity == b.identity
    ||
    match b.payload with
    | Some payload -> a.equal_payload payload
    | None -> false

  module Make
      (Content : sig
        type t

        val equal : t -> t -> bool
      end)
      () =
  struct
    type payload += Content of Content.t

    let create ?estimated_height ?line_breaks content =
      make ?estimated_height ?line_breaks (Some (Content content)) (function
        | Content other -> Content.equal content other
        | _ -> false)

    let content t =
      match t.payload with Some (Content content) -> Some content | _ -> None
  end
end

module String_map = Map.Make (String)

type kind = Mark | Line | Widget | Replace
type bidi_isolate = Ltr | Rtl | Auto
type map_mode = Track_del | Track_before | Track_after
type block_type = Widget_before | Widget_after | Widget_range

type mark = {
  tag_name : string;
  attrs : string String_map.t;
  bidi_isolate : bidi_isolate option;
}

type line = { class_name : string option; attrs : string String_map.t }
type point = { block : bool; widget : Widget.t option; is_replace : bool }
type spec = Mark_spec of mark | Line_spec of line | Point_spec of point
type t = { start_side : int; end_side : int; spec : spec }
type range = { from : int; to_ : int; value : t }

module Side = struct
  let non_inc_end = -600_000_000
  let gap_start = -500_000_000
  let block_before = -400_000_000
  let block_inc_start = -300_000_000
  let line = -200_000_000
  let inline_before = -100_000_000
  let inline_inc_start = -1
  let inline_inc_end = 1
  let inline_after = 100_000_000
  let block_inc_end = 200_000_000
  let block_after = 300_000_000
  let gap_end = 400_000_000
  let non_inc_start = 500_000_000
end

let inclusivity ~default inclusive start end_ =
  let fallback = Option.value inclusive ~default in
  (Option.value start ~default:fallback, Option.value end_ ~default:fallback)

let attributes_map attributes =
  List.fold_left
    (fun attrs (name, value) -> String_map.add name value attrs)
    String_map.empty attributes

let add_class ~combine attrs = function
  | Some name when name <> "" ->
      let value =
        match String_map.find_opt "class" attrs with
        | Some existing -> combine name existing
        | None -> name
      in
      String_map.add "class" value attrs
  | _ -> attrs

let mark ?class_name ?(attributes = []) ?(tag_name = "span") ?bidi_isolate
    ?inclusive ?inclusive_start ?inclusive_end () =
  let start, end_ =
    inclusivity ~default:false inclusive inclusive_start inclusive_end
  in
  let start_side =
    if start then Side.inline_inc_start else Side.non_inc_start
  in
  let end_side = if end_ then Side.inline_inc_end else Side.non_inc_end in
  let tag_name = if tag_name = "" then "span" else tag_name in
  let attrs =
    add_class
      ~combine:(fun name existing -> name ^ " " ^ existing)
      (attributes_map attributes)
      class_name
  in
  { start_side; end_side; spec = Mark_spec { tag_name; attrs; bidi_isolate } }

let line ?class_name ?(attributes = []) () =
  let attrs = attributes_map attributes in
  {
    start_side = Side.line;
    end_side = Side.line;
    spec = Line_spec { class_name; attrs };
  }

let point_decoration ~start_side ~end_side ~block ~widget ~is_replace =
  { start_side; end_side; spec = Point_spec { block; widget; is_replace } }

let widget ?(side = 0) ?(block = false) ?(inline_order = false) widget =
  let side = max (-10_000) (min 10_000 side) in
  let offset =
    match (block && not inline_order, side > 0) with
    | true, true -> Side.block_after
    | true, false -> Side.block_before
    | false, true -> Side.inline_after
    | false, false -> Side.inline_before
  in
  let side = side + offset in
  point_decoration ~start_side:side ~end_side:side ~block ~widget:(Some widget)
    ~is_replace:false

let replace ?inclusive ?inclusive_start ?inclusive_end ?(block = false) ?widget
    () =
  let start, end_ =
    inclusivity ~default:block inclusive inclusive_start inclusive_end
  in
  let start_side =
    (if not start then Side.non_inc_start
     else if block then Side.block_inc_start
     else Side.inline_inc_start)
    - 1
  in
  let end_side =
    (if not end_ then Side.non_inc_end
     else if block then Side.block_inc_end
     else Side.inline_inc_end)
    + 1
  in
  point_decoration ~start_side ~end_side ~block ~widget ~is_replace:true

let block_gap ?widget () =
  point_decoration ~start_side:Side.gap_start ~end_side:Side.gap_end ~block:true
    ~widget ~is_replace:true

let kind t =
  match t.spec with
  | Mark_spec _ -> Mark
  | Line_spec _ -> Line
  | Point_spec { is_replace = true; _ } -> Replace
  | Point_spec _ -> Widget

let start_side t = t.start_side
let end_side t = t.end_side

let map_mode t =
  match t.spec with
  | Line_spec _ -> Track_before
  | Point_spec { block = true; _ } ->
      if t.start_side <= 0 then Track_before else Track_after
  | _ -> Track_del

let is_block t =
  match t.spec with Point_spec { block; _ } -> block | _ -> false

let block_type t =
  if not (is_block t) then None
  else if t.start_side <> t.end_side then Some Widget_range
  else if t.start_side <= 0 then Some Widget_before
  else Some Widget_after

let is_point t = match t.spec with Mark_spec _ -> false | _ -> true

let widget_of t =
  match t.spec with Point_spec { widget; _ } -> widget | _ -> None

let height_relevant t =
  is_block t
  ||
  match widget_of t with
  | Some widget ->
      Widget.estimated_height widget >= 5. || Widget.line_breaks widget > 0
  | None -> false

let attributes t =
  match t.spec with
  | Mark_spec { attrs; _ } -> String_map.bindings attrs
  | Line_spec { attrs; class_name } ->
      add_class
        ~combine:(fun name existing -> existing ^ " " ^ name)
        attrs class_name
      |> String_map.bindings
  | Point_spec _ -> []

let tag_name t =
  match t.spec with Mark_spec { tag_name; _ } -> Some tag_name | _ -> None

let bidi_isolate t =
  match t.spec with Mark_spec { bidi_isolate; _ } -> bidi_isolate | _ -> None

let equal a b =
  a == b
  ||
  match (a.spec, b.spec) with
  | Mark_spec a, Mark_spec b ->
      String.equal a.tag_name b.tag_name
      && String_map.equal String.equal a.attrs b.attrs
  | Line_spec a, Line_spec b ->
      Option.equal String.equal a.class_name b.class_name
      && String_map.equal String.equal a.attrs b.attrs
  | Point_spec point_a, Point_spec point_b ->
      point_a.block = point_b.block
      && a.start_side = b.start_side
      && a.end_side = b.end_side
      && Option.equal Widget.equal point_a.widget point_b.widget
  | _ -> false

let check_offsets context ~from ~to_ =
  if from < 0 || from > to_ then invalid_arg (context ^ ": invalid offsets")

let range value ~from ~to_ =
  check_offsets "Decoration.range" ~from ~to_;
  (match kind value with
  | Mark when from = to_ ->
      invalid_arg "Decoration.range: mark decorations must be nonempty"
  | (Line | Widget) when from <> to_ ->
      invalid_arg "Decoration.range: line and widget decorations must be empty"
  | Replace when from = to_ && value.start_side > 0 && value.end_side <= 0 ->
      invalid_arg "Decoration.range: empty replacement excludes both endpoints"
  | _ -> ());
  { from; to_; value }

let range_from t = t.from
let range_to t = t.to_
let range_value t = t.value

let compare_position pos_a side_a pos_b side_b =
  let order = Int.compare pos_a pos_b in
  if order = 0 then Int.compare side_a side_b else order

let compare_start a b =
  compare_position a.from a.value.start_side b.from b.value.start_side

let compare_end a b =
  compare_position a.to_ a.value.end_side b.to_ b.value.end_side

type chunk = { ranges : range array; has_points : bool; end_pos : int }
type layer = { chunks : chunk array; contains_points : bool }
type set = layer list

let none = []
let chunk_size = 250

let make_layer ranges =
  let ranges = Array.of_list ranges in
  let length = Array.length ranges in
  let chunks =
    Array.init
      (((length - 1) / chunk_size) + 1)
      (fun index ->
        let start = index * chunk_size in
        let count = min chunk_size (length - start) in
        let ranges = Array.sub ranges start count in
        let has_points =
          Array.exists (fun range -> is_point range.value) ranges
        in
        { ranges; has_points; end_pos = ranges.(count - 1).to_ })
  in
  {
    chunks;
    contains_points = Array.exists (fun chunk -> chunk.has_points) chunks;
  }

let set ranges =
  (* Greedily pack ranges into nonoverlapping layers in construction order.
     Even marks affect packing, so filter them during cursor iteration. *)
  let rec pack_layers layers = function
    | [] -> List.rev layers
    | first :: rest ->
        let _, placed, remaining =
          List.fold_left
            (fun (previous, placed, remaining) range ->
              if
                compare_position range.from range.value.start_side previous.to_
                  previous.value.end_side
                >= 0
              then (range, range :: placed, remaining)
              else (previous, placed, range :: remaining))
            (first, [ first ], []) rest
        in
        let layer = make_layer (List.rev placed) in
        pack_layers (layer :: layers) (List.rev remaining)
  in
  pack_layers [] (List.stable_sort compare_start ranges)

type layer_cursor = {
  chunks : chunk array;
  rank : int;
  mutable chunk_index : int;
  mutable range_index : int;
  mutable current : range option;
}

let end_before range pos side =
  compare_position range.to_ range.value.end_side pos side < 0

let rec find_end ranges pos side low high =
  if low = high then low
  else
    let mid = low + ((high - low) / 2) in
    if end_before ranges.(mid) pos side then
      find_end ranges pos side (mid + 1) high
    else find_end ranges pos side low mid

let next_chunk cursor =
  cursor.chunk_index <- cursor.chunk_index + 1;
  cursor.range_index <- 0

let rec next_point cursor =
  if cursor.chunk_index = Array.length cursor.chunks then cursor.current <- None
  else
    let chunk = cursor.chunks.(cursor.chunk_index) in
    if (not chunk.has_points) || cursor.range_index = Array.length chunk.ranges
    then (
      next_chunk cursor;
      next_point cursor)
    else
      let range = chunk.ranges.(cursor.range_index) in
      cursor.range_index <- cursor.range_index + 1;
      if cursor.range_index = Array.length chunk.ranges then next_chunk cursor;
      if is_point range.value then cursor.current <- Some range
      else next_point cursor

let seek_layer cursor pos side =
  while
    cursor.chunk_index < Array.length cursor.chunks
    &&
    let chunk = cursor.chunks.(cursor.chunk_index) in
    chunk.end_pos < pos || not chunk.has_points
  do
    next_chunk cursor
  done;
  (if cursor.chunk_index < Array.length cursor.chunks then
     let ranges = cursor.chunks.(cursor.chunk_index).ranges in
     let index = find_end ranges pos side 0 (Array.length ranges) in
     cursor.range_index <- max cursor.range_index index);
  next_point cursor

let forward_layer cursor pos side =
  match cursor.current with
  | Some range when end_before range pos side -> seek_layer cursor pos side
  | _ -> ()

let compare_cursor a b =
  match (a.current, b.current) with
  | Some range_a, Some range_b ->
      let start = compare_start range_a range_b in
      if start <> 0 then start
      else
        let rank = Int.compare a.rank b.rank in
        if rank = 0 then compare_end range_a range_b else rank
  | Some _, None -> -1
  | None, Some _ -> 1
  | None, None -> Int.compare a.rank b.rank

let rec sift_down heap index =
  let left = (2 * index) + 1 in
  let right = left + 1 in
  let length = Array.length heap in
  if left < length then
    (* The source cursor selects the right child on ties. *)
    let child =
      if right < length && compare_cursor heap.(left) heap.(right) >= 0 then
        right
      else left
    in
    let parent = heap.(index) in
    if compare_cursor parent heap.(child) >= 0 then (
      heap.(index) <- heap.(child);
      heap.(child) <- parent;
      sift_down heap child)

let heapify heap =
  for index = (Array.length heap / 2) - 1 downto 0 do
    sift_down heap index
  done

type cursor =
  | Empty
  | Single of layer_cursor
  | Merged of { heap : layer_cursor array; mutable current : range option }

let current_point = function
  | Empty -> None
  | Single cursor -> cursor.current
  | Merged cursor -> cursor.current

let advance = function
  | Empty -> ()
  | Single cursor -> next_point cursor
  | Merged cursor ->
      let top = cursor.heap.(0) in
      cursor.current <- top.current;
      next_point top;
      sift_down cursor.heap 0

let start_cursor sets from =
  let layers =
    List.mapi
      (fun rank layers ->
        List.filter_map
          (fun layer ->
            if layer.contains_points then (
              let cursor =
                {
                  chunks = layer.chunks;
                  rank;
                  chunk_index = 0;
                  range_index = 0;
                  current = None;
                }
              in
              seek_layer cursor from min_int;
              Some cursor)
            else None)
          layers)
      sets
    |> List.concat
  in
  match layers with
  | [] -> Empty
  | [ cursor ] -> Single cursor
  | _ ->
      let heap = Array.of_list layers in
      heapify heap;
      let cursor = Merged { heap; current = None } in
      advance cursor;
      cursor

let forward cursor pos side =
  match cursor with
  | Empty -> ()
  | Single cursor -> forward_layer cursor pos side
  | Merged merged -> (
      Array.iter (fun layer -> forward_layer layer pos side) merged.heap;
      heapify merged.heap;
      match merged.current with
      | Some range when end_before range pos side -> advance cursor
      | _ -> ())

let iter_height_spans sets ~from ~to_ ~span ~point =
  check_offsets "Decoration.iter_height_spans" ~from ~to_;
  let cursor = start_cursor sets from in
  let rec emit pos after_point =
    match current_point cursor with
    | None -> if pos < to_ then span ~from:pos ~to_
    | Some next when next.from > pos ->
        let stop = min next.from to_ in
        if pos < stop then span ~from:pos ~to_:stop;
        if next.from <= to_ then emit stop false
    | Some next when after_point && next.to_ = pos && next.from < next.to_ ->
        (* A nonempty point ending where the previous point ended is covered. *)
        advance cursor;
        emit pos after_point
    | Some next ->
        point ~from:pos ~to_:(min next.to_ to_) next.value;
        if next.to_ <= to_ then (
          advance cursor;
          forward cursor next.to_ next.value.end_side;
          emit next.to_ true)
  in
  emit from false
