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
    accepts_payload : payload -> bool;
    attributes : View_attributes.t option;
    text : Codemirror_ml_state.Utf16.t option;
  }

  let make ?(estimated_height = -1.) ?(line_breaks = 0) ?attributes ?text
      payload equal_payload accepts_payload =
    {
      identity = ref ();
      estimated_height;
      line_breaks;
      payload;
      equal_payload;
      accepts_payload;
      attributes;
      text;
    }

  let create ?estimated_height ?line_breaks () =
    make ?estimated_height ?line_breaks None (fun _ -> false) (fun _ -> false)

  let estimated_height t = t.estimated_height
  let line_breaks t = t.line_breaks
  let attributes t = t.attributes
  let text t = t.text

  let same_family a b =
    a.identity == b.identity
    ||
    match b.payload with
    | Some payload -> a.accepts_payload payload
    | None -> false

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

    let create ?estimated_height ?line_breaks ?attributes ?text content =
      let attributes =
        match (attributes, text) with
        | None, Some _ -> Some []
        | _ -> attributes
      in
      make ?estimated_height ?line_breaks ?attributes ?text (Some (Content content))
        (function Content other -> Content.equal content other | _ -> false)
        (function Content _ -> true | _ -> false)

    let content t =
      match t.payload with Some (Content content) -> Some content | _ -> None
  end

  module Text_widget =
    Make
      (struct
        type t = Codemirror_ml_state.Utf16.t * View_attributes.t

        let equal (text, attrs) (other_text, other_attrs) =
          Codemirror_ml_state.Utf16.equal text other_text && attrs = other_attrs
      end)
      ()

  let text_widget ~attributes text =
    Text_widget.create ~attributes ~text (text, attributes)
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

type chunk = { ranges : range array; end_pos : int }
type layer = chunk array

module State = Codemirror_ml_state
module Range_set = State.Range_set

type set = { render : t Range_set.t; height : layer list Lazy.t }

let none = { render = Range_set.empty; height = lazy [] }
let indexed_ranges set = set.render
let chunk_size = 250

type layer_builder = {
  mutable last : range;
  mutable size : int;
  mutable reversed : range list;
}

let make_layer builder =
  let rec skip_marks count ranges =
    if count = 0 then Some ranges
    else
      match ranges with
      | range :: rest when not (is_point range.value) ->
          skip_marks (count - 1) rest
      | _ -> None
  in
  let rec fill array index = function
    | range :: rest when index >= 0 ->
        array.(index) <- range;
        fill array (index - 1) rest
    | rest -> rest
  in
  let rec collect size ranges chunks =
    match ranges with
    | [] -> Array.of_list chunks
    | last :: _ -> (
        let count = ((size - 1) mod chunk_size) + 1 in
        (* Keep the original chunk boundaries and marks within point chunks
           because their entries affect the upstream endpoint binary search. *)
        match skip_marks count ranges with
        | Some rest -> collect (size - count) rest chunks
        | None ->
            let entries = Array.make count last in
            let rest = fill entries (count - 1) ranges in
            let chunk = { ranges = entries; end_pos = last.to_ } in
            collect (size - count) rest (chunk :: chunks))
  in
  collect builder.size builder.reversed []

let ends_before_start ending starting =
  compare_position ending.to_ ending.value.end_side starting.from
    starting.value.start_side
  <= 0

let earliest_layer a b =
  match (a, b) with
  | Some a_layer, Some b_layer ->
      if compare_end a_layer.last b_layer.last <= 0 then a else b
  | None, _ -> b
  | _, None -> a

let refresh_layer tree index =
  let left = 2 * index in
  tree.(index) <- earliest_layer tree.(left) tree.(left + 1)

let rec refresh_layers tree index =
  if index > 0 then (
    refresh_layer tree index;
    refresh_layers tree (index / 2))

let grow_layers tree =
  let old_capacity = Array.length tree / 2 in
  let capacity = 2 * old_capacity in
  let grown = Array.make (2 * capacity) None in
  Array.blit tree old_capacity grown capacity old_capacity;
  for index = capacity - 1 downto 1 do
    refresh_layer grown index
  done;
  grown

let rec find_layer tree range index =
  let left = 2 * index in
  if left >= Array.length tree then index
  else
    match tree.(left) with
    | Some builder when ends_before_start builder.last range ->
        find_layer tree range left
    | _ -> find_layer tree range (left + 1)

let make_height_set ranges =
  (* Each subtree stores its earliest end. Descending left first finds the
     lowest available layer without rescanning the overlapping layers. *)
  let tree = ref [| None; None |] in
  let size = ref 0 in
  let add range =
    let index =
      match !tree.(1) with
      | Some builder when ends_before_start builder.last range ->
          let index = find_layer !tree range 1 in
          (match !tree.(index) with
          | Some builder ->
              builder.last <- range;
              builder.size <- builder.size + 1;
              builder.reversed <- range :: builder.reversed
          | None -> assert false);
          index
      | _ ->
          if !size = Array.length !tree / 2 then tree := grow_layers !tree;
          let index = (Array.length !tree / 2) + !size in
          incr size;
          !tree.(index) <- Some { last = range; size = 1; reversed = [ range ] };
          index
    in
    refresh_layers !tree (index / 2)
  in
  List.iter add ranges;
  let layers = ref [] in
  let capacity = Array.length !tree / 2 in
  for index = capacity + !size - 1 downto capacity do
    match !tree.(index) with
    | Some builder ->
        let layer = make_layer builder in
        if Array.length layer > 0 then layers := layer :: !layers
    | None -> assert false
  done;
  !layers

let render_kind = State.Range_value.create_kind ~equal

let render_value value =
  let map_mode : State.Change_desc.map_mode =
    match map_mode value with
    | Track_del -> Track_del
    | Track_before -> Track_before
    | Track_after -> Track_after
  in
  State.Range_value.create ~kind:render_kind ~start_side:(start_side value)
    ~end_side:(end_side value) ~map_mode ~point:(is_point value) value

let with_render render =
  if Range_set.is_empty render then none
  else
    let height =
      lazy
        (let cursor = Range_set.iter render in
         let rec collect rev =
           match Range_set.Cursor.current cursor with
           | None -> make_height_set (List.rev rev)
           | Some { State.Range.from; to_; value } ->
               Range_set.Cursor.next cursor;
               collect
                 ({ from; to_; value = State.Range_value.payload value } :: rev)
         in
         collect [])
    in
    { render; height }

let set ranges =
  let rec sorted = function
    | first :: (second :: _ as rest) ->
        compare_start first second <= 0 && sorted rest
    | _ -> true
  in
  let ranges =
    if sorted ranges then ranges else List.stable_sort compare_start ranges
  in
  let builder = Range_set.Builder.create () in
  List.iter
    (fun range ->
      Range_set.Builder.add builder ~from:range.from ~to_:range.to_
        (render_value range.value))
    ranges;
  let render = Range_set.Builder.finish builder in
  if ranges = [] then none
  else
    let height = make_height_set ranges in
    { render; height = Lazy.from_val height }

let map set changes =
  if State.Change_desc.is_empty changes then set
  else with_render (Range_set.map set.render changes)

let replace_within set ~from ~to_ ranges =
  check_offsets "Decoration.replace_within" ~from ~to_;
  let add =
    List.map
      (fun (range : range) ->
        State.Range.create ~from:range.from ~to_:range.to_
          (render_value range.value))
      ranges
  in
  let render =
    Range_set.update ~add ~filter_from:from ~filter_to:to_
      ~filter:(fun start stop _ -> start < from || stop > to_)
      set.render
  in
  if render == set.render then set else with_render render

let filter ?filter_from ?filter_to keep set =
  let render =
    Range_set.update ?filter_from ?filter_to
      ~filter:(fun from to_ value ->
        keep from to_ (State.Range_value.payload value))
      set.render
  in
  if render == set.render then set else with_render render

let join = function
  | [] -> none
  | [ set ] -> set
  | sets -> with_render (Range_set.join (List.map (fun set -> set.render) sets))

let iter_render_spans sets ~from ~to_ ~span ~point =
  check_offsets "Decoration.iter_render_spans" ~from ~to_;
  let active values = List.map State.Range_value.payload values in
  Range_set.spans
    (List.map (fun set -> set.render) sets)
    ~from ~to_
    {
      span =
        (fun from to_ marks open_start ->
          span ~from ~to_ ~marks:(active marks) ~open_start);
      point =
        (fun from to_ value marks open_start rank ->
          point ~from ~to_
            (State.Range_value.payload value)
            ~marks:(active marks) ~open_start ~rank);
    }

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
    if cursor.range_index = Array.length chunk.ranges then (
      next_chunk cursor;
      next_point cursor)
    else
      let range = chunk.ranges.(cursor.range_index) in
      cursor.range_index <- cursor.range_index + 1;
      if cursor.range_index = Array.length chunk.ranges then next_chunk cursor;
      if is_point range.value then cursor.current <- Some range
      else next_point cursor

let rec find_chunk chunks pos low high =
  if low = high then low
  else
    let mid = low + ((high - low) / 2) in
    if chunks.(mid).end_pos < pos then find_chunk chunks pos (mid + 1) high
    else find_chunk chunks pos low mid

let seek_layer cursor pos side =
  let chunks = cursor.chunks in
  let length = Array.length chunks in
  let current = cursor.chunk_index in
  if current < length && chunks.(current).end_pos < pos then (
    cursor.chunk_index <- find_chunk chunks pos (current + 1) length;
    cursor.range_index <- 0);
  (if cursor.chunk_index < length then
     let ranges = chunks.(cursor.chunk_index).ranges in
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

type merged_cursor = {
  heap : layer_cursor array;
  earliest_end : range option array;
  has_ties : bool array;
  mutable current : range option;
}

let earlier_end a b =
  match (a, b) with
  | Some a_range, Some b_range ->
      if compare_end a_range b_range <= 0 then a else b
  | None, _ -> b
  | _, None -> a

let tied_subtree merged (parent : layer_cursor) child =
  merged.has_ties.(child)
  || Option.is_some parent.current
     && compare_cursor parent merged.heap.(child) = 0

let refresh_heap merged index =
  let heap = merged.heap in
  let parent = heap.(index) in
  let left = (2 * index) + 1 in
  let right = left + 1 in
  let length = Array.length heap in
  let earliest = parent.current in
  let earliest =
    if left < length then earlier_end earliest merged.earliest_end.(left)
    else earliest
  in
  merged.earliest_end.(index) <-
    (if right < length then earlier_end earliest merged.earliest_end.(right)
     else earliest);
  merged.has_ties.(index) <-
    (left < length && tied_subtree merged parent left)
    || (right < length && tied_subtree merged parent right)

let rec sift_down merged ~keys_changed index =
  let heap = merged.heap in
  let left = (2 * index) + 1 in
  let right = left + 1 in
  let length = Array.length heap in
  (if left < length then
     (* The source cursor selects the right child on ties. *)
     let child =
       if right < length && compare_cursor heap.(left) heap.(right) >= 0 then
         right
       else left
     in
     let parent = heap.(index) in
     if
       Option.is_some heap.(child).current
       && compare_cursor parent heap.(child) >= 0
     then (
       heap.(index) <- heap.(child);
       heap.(child) <- parent;
       sift_down merged ~keys_changed child));
  if keys_changed then refresh_heap merged index

let rec rotate_ties merged index =
  if merged.has_ties.(index) then (
    let left = (2 * index) + 1 in
    let right = left + 1 in
    let length = Array.length merged.heap in
    if left < length then rotate_ties merged left;
    if right < length then rotate_ties merged right;
    (* Swapping equal keys does not change any cached endpoint or tie. *)
    sift_down merged ~keys_changed:false index)

let rec forward_heap merged index pos side =
  let expires =
    match merged.earliest_end.(index) with
    | Some range -> end_before range pos side
    | None -> false
  in
  (* A valid heap with unchanged keys only sifts on live ties. Preserve
     those swaps by visiting affected subtrees in bottom-up heapify order. *)
  if expires then (
    let left = (2 * index) + 1 in
    let right = left + 1 in
    let length = Array.length merged.heap in
    if left < length then forward_heap merged left pos side;
    if right < length then forward_heap merged right pos side;
    forward_layer merged.heap.(index) pos side;
    sift_down merged ~keys_changed:true index)
  else rotate_ties merged index

type cursor = Empty | Single of layer_cursor | Merged of merged_cursor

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
      sift_down cursor ~keys_changed:true 0

let start_cursor sets from =
  let rec collect rank reversed = function
    | [] -> List.rev reversed
    | layers :: rest ->
        let reversed =
          List.fold_left
            (fun acc chunks ->
              let cursor =
                {
                  chunks;
                  rank;
                  chunk_index = 0;
                  range_index = 0;
                  current = None;
                }
              in
              seek_layer cursor from min_int;
              cursor :: acc)
            reversed layers
        in
        collect (rank + 1) reversed rest
  in
  match collect 0 [] sets with
  | [] -> Empty
  | [ cursor ] -> Single cursor
  | layers ->
      let heap = Array.of_list layers in
      let merged =
        {
          heap;
          earliest_end =
            Array.map (fun (layer : layer_cursor) -> layer.current) heap;
          has_ties = Array.make (Array.length heap) false;
          current = None;
        }
      in
      for index = (Array.length heap / 2) - 1 downto 0 do
        sift_down merged ~keys_changed:true index
      done;
      let cursor = Merged merged in
      advance cursor;
      cursor

let forward cursor pos side =
  match cursor with
  | Empty -> ()
  | Single cursor -> forward_layer cursor pos side
  | Merged merged -> (
      forward_heap merged 0 pos side;
      match merged.current with
      | Some range when end_before range pos side -> advance cursor
      | _ -> ())

let iter_height_spans sets ~from ~to_ ~span ~point =
  check_offsets "Decoration.iter_height_spans" ~from ~to_;
  let cursor =
    start_cursor (List.map (fun set -> Lazy.force set.height) sets) from
  in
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
