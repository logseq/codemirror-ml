(* Adapted from CodeMirror State 6.7.6 (src/rangeset.ts), MIT licensed.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. *)

open Range

let chunk_size = 250
let far = 1_000_000_000

let compare_position a a_side b b_side =
  if a = b then Int.compare a_side b_side else Int.compare a b

let start_side range = Range_value.start_side range.value
let end_side range = Range_value.end_side range.value

let compare_start a b =
  compare_position a.from (start_side a) b.from (start_side b)

let compare_end a b = compare_position a.to_ (end_side a) b.to_ (end_side b)

module Chunk_id = struct
  type t = int ref

  let next = Atomic.make 0
  let create () = ref (Atomic.fetch_and_add next 1)
  let hash id = !id
  let equal a b = a == b
end

module Chunk_table = Hashtbl.Make (Chunk_id)

type 'a chunk = {
  id : Chunk_id.t;
  entries : 'a Range.t array;
  extent : int;
  max_point : int;
}

type 'a placed_chunk = { offset : int; chunk : 'a chunk }

type 'a t = Empty | Layer of 'a layer
and 'a layer = { chunks : 'a placed_chunk array; next : 'a t; max_point : int }

let make_chunk entries max_point =
  let entries = Array.of_list entries in
  let extent = entries.(Array.length entries - 1).to_ in
  let id = Chunk_id.create () in
  { id; entries; extent; max_point }

let empty = Empty
let is_empty = function Empty -> true | Layer _ -> false
let chunk_end placed = placed.offset + placed.chunk.extent

let first_chunk_ending_at chunks ~start pos =
  let rec search lo hi =
    if lo = hi then lo
    else
      let mid = lo + ((hi - lo) / 2) in
      if chunk_end chunks.(mid) < pos then search (mid + 1) hi
      else search lo mid
  in
  if start = Array.length chunks || chunk_end chunks.(start) >= pos then start
  else search (start + 1) (Array.length chunks)

let length set =
  let rec loop acc = function
    | Empty -> acc
    | Layer layer ->
        loop
          (max acc (chunk_end layer.chunks.(Array.length layer.chunks - 1)))
          layer.next
  in
  loop 0 set

let size set =
  let rec loop acc = function
    | Empty -> acc
    | Layer layer ->
        let acc =
          Array.fold_left
            (fun acc placed -> acc + Array.length placed.chunk.entries)
            acc layer.chunks
        in
        loop acc layer.next
  in
  loop 0 set

let translate offset range =
  { range with from = range.from + offset; to_ = range.to_ + offset }

let find_index entries ~by_end ~pos ~side ~start =
  let rec search lo hi =
    if lo = hi then lo
    else
      let mid = lo + ((hi - lo) / 2) in
      let range = entries.(mid) in
      let order =
        if by_end then compare_position range.to_ (end_side range) pos side
        else compare_position range.from (start_side range) pos side
      in
      if order < 0 then search (mid + 1) hi else search lo mid
  in
  search start (Array.length entries)

type 'a builder = {
  mutable placed : 'a placed_chunk list;
  mutable pending : 'a Range.t list;
  mutable pending_count : int;
  mutable chunk_start : int;
  mutable chunk_max_point : int;
  mutable set_max_point : int;
  mutable last : 'a Range.t option;
  mutable overflow : 'a builder option;
}

let make_builder () =
  {
    placed = [];
    pending = [];
    pending_count = 0;
    chunk_start = -1;
    chunk_max_point = -1;
    set_max_point = -1;
    last = None;
    overflow = None;
  }

let record_chunk builder placed =
  builder.placed <- placed :: builder.placed;
  builder.set_max_point <- max builder.set_max_point placed.chunk.max_point

let flush_chunk builder =
  if builder.pending_count <> 0 then (
    let chunk = make_chunk (List.rev builder.pending) builder.chunk_max_point in
    record_chunk builder { offset = builder.chunk_start; chunk };
    builder.pending <- [];
    builder.pending_count <- 0;
    builder.chunk_start <- -1;
    builder.chunk_max_point <- -1)

let fits builder range =
  match builder.last with
  | None -> Int.compare range.from (-far)
  | Some last ->
      compare_position range.from (start_side range) last.to_ (end_side last)

let add_inner builder range =
  let order = fits builder range in
  if order < 0 then false
  else (
    if builder.pending_count = chunk_size then flush_chunk builder;
    if builder.chunk_start < 0 then builder.chunk_start <- range.from;
    builder.pending <- translate (-builder.chunk_start) range :: builder.pending;
    builder.pending_count <- builder.pending_count + 1;
    builder.last <- Some range;
    if Range_value.point range.value then
      builder.chunk_max_point <-
        max builder.chunk_max_point (range.to_ - range.from);
    true)

let rec add_spill builder range =
  if not (add_inner builder range) then
    let next =
      match builder.overflow with
      | Some next -> next
      | None ->
          let next = make_builder () in
          builder.overflow <- Some next;
          next
    in
    add_spill next range

let add_chunk builder placed =
  let entries = placed.chunk.entries in
  if fits builder (translate placed.offset entries.(0)) < 0 then false
  else (
    flush_chunk builder;
    record_chunk builder placed;
    builder.last <-
      Some (translate placed.offset entries.(Array.length entries - 1));
    true)

let rec finish_inner builder next =
  flush_chunk builder;
  match builder.placed with
  | [] -> next
  | placed ->
      let next =
        match builder.overflow with
        | None -> next
        | Some overflow -> finish_inner overflow next
      in
      Layer
        {
          chunks = Array.of_list (List.rev placed);
          next;
          max_point = builder.set_max_point;
        }

module Layer_order = Map.Make (Int)
module Layer_end = Map.Make (struct
  type t = int * int * int
  let compare = compare
end)

module Builder = struct
  type 'a set = 'a t
  type 'a t = {
    mutable layers : 'a builder list;
    mutable count : int;
    mutable free : 'a builder Layer_order.t;
    mutable occupied : 'a builder Layer_end.t;
    mutable previous : 'a Range.t option;
    mutable finished : bool;
  }

  let create () =
    { layers = []; count = 0; free = Layer_order.empty;
      occupied = Layer_end.empty; previous = None; finished = false }

  let check builder =
    if builder.finished then invalid_arg "Range_set.Builder: already finished"

  (* For sorted input a layer is available as soon as its previous end is
     reached. Select the lowest available layer, as in the upstream linear
     scan, but visit each occupied entry only once before it becomes free. *)
  let rec release builder range =
    match Layer_end.min_binding_opt builder.occupied with
    | Some ((to_, side, index) as key, layer)
      when compare_position range.from (start_side range) to_ side >= 0 ->
        builder.occupied <- Layer_end.remove key builder.occupied;
        builder.free <- Layer_order.add index layer builder.free;
        release builder range
    | _ -> ()

  let add_range builder range =
    check builder;
    (match builder.previous with
    | Some previous when compare_start range previous < 0 ->
        invalid_arg "Ranges must be added sorted by `from` position and `startSide`"
    | _ -> ());
    if range.from < -far then invalid_arg "Range start is out of bounds";
    release builder range;
    let index, layer =
      match Layer_order.min_binding_opt builder.free with
      | Some (index, layer) ->
          builder.free <- Layer_order.remove index builder.free;
          index, layer
      | None ->
          let index = builder.count in
          let layer = make_builder () in
          builder.layers <- layer :: builder.layers;
          builder.count <- index + 1;
          index, layer
    in
    if not (add_inner layer range) then failwith "Range set layer is occupied";
    builder.occupied <- Layer_end.add (range.to_, end_side range, index) layer builder.occupied;
    builder.previous <- Some range

  let add builder ~from ~to_ value =
    add_range builder { from; to_; value }

  let finish builder =
    check builder;
    builder.finished <- true;
    let set = List.fold_left (fun set layer -> finish_inner layer set) Empty builder.layers in
    builder.layers <- [];
    builder.free <- Layer_order.empty;
    builder.occupied <- Layer_end.empty;
    builder.previous <- None;
    set
end

let rec in_order = function
  | a :: (b :: _ as tail) -> compare_start a b <= 0 && in_order tail
  | _ -> true

let of_ranges ?(sort = false) ranges =
  let ranges =
    if sort && not (in_order ranges) then List.stable_sort compare_start ranges
    else ranges
  in
  let builder = Builder.create () in
  List.iter (Builder.add_range builder) ranges;
  Builder.finish builder

let singleton range = of_ranges [ range ]

let rec update ?(add = []) ?(sort = false) ?filter ?(filter_from = 0) ?filter_to
    set =
  if add = [] && Option.is_none filter then set
  else
    let add = if sort then List.stable_sort compare_start add else add in
    match set with
    | Empty -> of_ranges add
    | Layer layer ->
        let filter_to =
          match filter_to with Some to_ -> to_ | None -> length set
        in
        let builder = make_builder () in
        let spill = ref [] in
        let append range =
          if not (add_inner builder range) then
            spill := range :: !spill
        in
        let rec merge chunk_index range_index add =
          if chunk_index = Array.length layer.chunks then List.iter append add
          else
            let placed = layer.chunks.(chunk_index) in
            let entries = placed.chunk.entries in
            let range = translate placed.offset entries.(range_index) in
            match add with
            | added :: rest when compare_start range added >= 0 ->
                append added;
                merge chunk_index range_index rest
            | _
              when range_index = 0
                   && Array.length entries > 1
                   && (match add with
                     | [] -> true
                     | added :: _ -> chunk_end placed < added.from)
                   && (Option.is_none filter
                      || filter_from > chunk_end placed
                      || filter_to < placed.offset)
                   && add_chunk builder placed ->
                merge (chunk_index + 1) 0 add
            | _ ->
                (match filter with
                | Some keep
                  when filter_from <= range.to_ && filter_to >= range.from ->
                    if keep range.from range.to_ range.value then append range
                | _ -> append range);
                if range_index + 1 = Array.length entries then
                  merge (chunk_index + 1) 0 add
                else merge chunk_index (range_index + 1) add
        in
        let rec start chunk_index =
          if chunk_index = Array.length layer.chunks then List.iter append add
          else
            let placed = layer.chunks.(chunk_index) in
            let entries = placed.chunk.entries in
            let index =
              find_index entries ~by_end:true ~pos:(-placed.offset) ~side:(-far)
                ~start:0
            in
            if index = Array.length entries then start (chunk_index + 1)
            else merge chunk_index index add
        in
        start 0;
        finish_inner builder
          (update ~add:(List.rev !spill) ?filter ~filter_from ~filter_to
             layer.next)

let mapped_range changes range =
  let from_side = start_side range and to_side = end_side range in
  let map = Change_desc.map_pos changes in
  if range.from = range.to_ then
    let mode = Range_value.map_mode range.value in
    match
      Change_desc.map_pos_tracked changes ~assoc:from_side ~mode range.from
    with
    | None -> None
    | Some from ->
        let to_ =
          if from_side = to_side then from else map ~assoc:to_side range.to_
        in
        if compare_position to_ to_side from from_side < 0 then None
        else Some { range with from; to_ }
  else
    let from = map ~assoc:from_side range.from in
    let to_ = map ~assoc:to_side range.to_ in
    if
      compare_position to_ to_side from from_side < 0
      || (from = to_ && from_side > 0 && to_side <= 0)
    then None
    else Some { range with from; to_ }

let map_chunk changes placed ~base_pos ~base_side ~spill =
  (* The first surviving position establishes the origin even if its entry
     spills. Keep entries absolute until the chunk is assembled. *)
  let origin = ref None in
  let accepted = ref [] in
  let last_pos = ref base_pos and last_side = ref base_side in
  let max_point = ref (-1) in
  let rec place_point point = function
    | prev :: _ as ranges
      when compare_position point.from (start_side point) prev.to_
             (end_side prev)
           >= 0 ->
        Some (point :: ranges)
    | prev :: rest
      when compare_position point.from (end_side point) prev.from
             (start_side prev)
           <= 0 ->
        Option.map (fun rest -> prev :: rest) (place_point point rest)
    | _ -> None
  in
  Array.iter
    (fun relative ->
      match mapped_range changes (translate placed.offset relative) with
      | None -> ()
      | Some mapped ->
          if Option.is_none !origin then origin := Some mapped.from;
          if Range_value.point mapped.value then
            max_point := max !max_point (mapped.to_ - mapped.from);
          if
            compare_position mapped.from (start_side mapped) !last_pos
              !last_side
            >= 0
          then (
            accepted := mapped :: !accepted;
            last_pos := mapped.to_;
            last_side := end_side mapped)
          else if mapped.from = mapped.to_ then
            match place_point mapped !accepted with
            | None -> spill mapped
            | Some ranges -> accepted := ranges
          else spill mapped)
    placed.chunk.entries;
  match (!origin, !accepted) with
  | Some offset, (_ :: _ as accepted) ->
      let entries = List.rev_map (translate (-offset)) accepted in
      Some { offset; chunk = make_chunk entries !max_point }
  | _ -> None

let map set changes =
  let rec map_layers = function
    | Empty -> Empty
    | Layer layer -> (
        let placed = ref [] and max_point = ref (-1) in
        let spilled = make_builder () in
        let keep chunk =
          placed := chunk :: !placed;
          max_point := max !max_point chunk.chunk.max_point
        in
        Array.iter
          (fun current ->
            match
              Change_desc.touches_range changes ~from:current.offset
                ~to_:(chunk_end current) ()
            with
            | Change_desc.Covered -> ()
            | Change_desc.Untouched ->
                let offset = Change_desc.map_pos changes current.offset in
                keep
                  (if offset = current.offset then current
                   else { current with offset })
            | Change_desc.Touched ->
                let base_pos, base_side =
                  match !placed with
                  | [] -> (-1, -1)
                  | prev :: _ ->
                      let entries = prev.chunk.entries in
                      ( chunk_end prev,
                        end_side entries.(Array.length entries - 1) )
                in
                Option.iter keep
                  (map_chunk changes current ~base_pos ~base_side
                     ~spill:(add_spill spilled)))
          layer.chunks;
        let next = finish_inner spilled (map_layers layer.next) in
        match !placed with
        | [] -> next
        | placed ->
            Layer
              {
                chunks = Array.of_list (List.rev placed);
                next;
                max_point = !max_point;
              })
  in
  if Change_desc.is_empty changes then set else map_layers set

let between set ~from ~to_ visit =
  let rec scan_layer = function
    | Empty -> true
    | Layer layer ->
        let rec scan_chunks i =
          if i = Array.length layer.chunks then scan_layer layer.next
          else
            let placed = layer.chunks.(i) in
            if to_ < placed.offset then scan_layer layer.next
            else
              let entries = placed.chunk.entries in
              let start =
                find_index entries ~by_end:true ~pos:(from - placed.offset)
                  ~side:(-far) ~start:0
              in
              let stop =
                find_index entries ~by_end:false ~pos:(to_ - placed.offset)
                  ~side:far ~start
              in
              let rec scan_entries at =
                if at = stop then scan_chunks (i + 1)
                else
                  let range = entries.(at) in
                  visit
                    (range.from + placed.offset)
                    (range.to_ + placed.offset)
                    range.value
                  && scan_entries (at + 1)
              in
              scan_entries start
        in
        scan_chunks (first_chunk_ending_at layer.chunks ~start:0 from)
  in
  ignore (scan_layer set)

let max_point = function Empty -> -1 | Layer layer -> layer.max_point

let join sets =
  let rec prepend_layers result = function
    | Empty -> result
    | Layer layer ->
        let joined =
          Layer
            {
              layer with
              next = result;
              max_point = max layer.max_point (max_point result);
            }
        in
        prepend_layers joined layer.next
  in
  match List.rev sets with
  | [] -> Empty
  | last :: rest -> List.fold_left prepend_layers last rest

type 'a layer_cursor = {
  layer : 'a layer;
  rank : int;
  skip : Chunk_id.t -> bool;
  on_chunk_access : Chunk_id.t -> unit;
  min_point_size : int;
  mutable chunk_index : int;
  mutable entry_index : int;
  mutable current : 'a Range.t option;
}

let read_entries cursor placed =
  cursor.on_chunk_access placed.chunk.id;
  placed.chunk.entries

let skip_chunk cursor placed =
  placed.chunk.max_point < cursor.min_point_size || cursor.skip placed.chunk.id

let advance_chunk cursor =
  cursor.chunk_index <- cursor.chunk_index + 1;
  cursor.entry_index <- 0

let rec layer_next cursor =
  if cursor.chunk_index = Array.length cursor.layer.chunks then
    cursor.current <- None
  else
    let placed = cursor.layer.chunks.(cursor.chunk_index) in
    if skip_chunk cursor placed then (
      advance_chunk cursor;
      layer_next cursor)
    else
      let entries = read_entries cursor placed in
      if cursor.entry_index = Array.length entries then (
        advance_chunk cursor;
        layer_next cursor)
      else
        let range = entries.(cursor.entry_index) in
        cursor.entry_index <- cursor.entry_index + 1;
        if
          cursor.min_point_size < 0
          || Range_value.point range.value
             && range.to_ - range.from >= cursor.min_point_size
        then cursor.current <- Some (translate placed.offset range)
        else layer_next cursor

let rec layer_seek_unshared cursor pos side =
  if cursor.chunk_index = Array.length cursor.layer.chunks then
    layer_next cursor
  else
    let placed = cursor.layer.chunks.(cursor.chunk_index) in
    if skip_chunk cursor placed then (
      advance_chunk cursor;
      layer_seek_unshared cursor pos side)
    else
      let entries = read_entries cursor placed in
      let index =
        find_index entries ~by_end:true ~pos:(pos - placed.offset) ~side
          ~start:0
      in
      cursor.entry_index <- max cursor.entry_index index;
      layer_next cursor

let layer_seek cursor pos side =
  let chunk_index =
    first_chunk_ending_at cursor.layer.chunks ~start:cursor.chunk_index pos
  in
  if chunk_index <> cursor.chunk_index then (
    cursor.chunk_index <- chunk_index;
    cursor.entry_index <- 0);
  layer_seek_unshared cursor pos side

let ends_before range pos side =
  compare_position range.to_ (end_side range) pos side < 0

let layer_forward cursor pos side =
  match cursor.current with
  | Some range when ends_before range pos side -> layer_seek cursor pos side
  | _ -> ()

let compare_layers a b =
  match (a.current, b.current) with
  | None, None -> Int.compare a.rank b.rank
  | None, Some _ -> 1
  | Some _, None -> -1
  | Some x, Some y ->
      let order = compare_start x y in
      if order <> 0 then order
      else if a.rank <> b.rank then Int.compare a.rank b.rank
      else compare_end x y

let rec heap_bubble heap index =
  let left = (2 * index) + 1 in
  let count = Array.length heap in
  if left < count then
    let right = left + 1 in
    let child =
      if right < count && compare_layers heap.(left) heap.(right) >= 0 then
        right
      else left
    in
    let current = heap.(index) in
    if compare_layers current heap.(child) >= 0 then (
      heap.(index) <- heap.(child);
      heap.(child) <- current;
      heap_bubble heap child)

type 'a cursor = {
  layers : 'a layer_cursor array;
  mutable item : ('a Range.t * int) option;
}

let make_cursor sets ~min_point_size ~skip ~on_chunk_access =
  let rec collect acc rank = function
    | Empty -> acc
    | Layer layer ->
        let acc =
          if layer.max_point < min_point_size then acc
          else
            {
              layer;
              rank;
              skip;
              on_chunk_access;
              min_point_size;
              chunk_index = 0;
              entry_index = 0;
              current = None;
            }
            :: acc
        in
        collect acc rank layer.next
  in
  let acc =
    List.mapi (fun rank set -> (rank, set)) sets
    |> List.fold_left (fun acc (rank, set) -> collect acc rank set) []
  in
  { layers = Array.of_list (List.rev acc); item = None }

let reheap cursor =
  for i = Array.length cursor.layers / 2 downto 0 do
    heap_bubble cursor.layers i
  done

let cursor_next cursor =
  if Array.length cursor.layers <> 0 then (
    let top = cursor.layers.(0) in
    cursor.item <- Option.map (fun range -> (range, top.rank)) top.current;
    if Option.is_some top.current then layer_next top;
    heap_bubble cursor.layers 0)

let cursor_goto cursor pos side =
  Array.iter
    (fun layer ->
      layer.chunk_index <- 0;
      layer.entry_index <- 0;
      layer_seek layer pos side)
    cursor.layers;
  reheap cursor;
  cursor_next cursor

let cursor_forward cursor pos side =
  Array.iter (fun layer -> layer_forward layer pos side) cursor.layers;
  reheap cursor;
  match cursor.item with
  | Some (range, _) when ends_before range pos side -> cursor_next cursor
  | _ -> ()

module Cursor = struct
  type 'a t = 'a cursor

  let current cursor = Option.map fst cursor.item
  let rank cursor = Option.map snd cursor.item
  let next = cursor_next
  let goto cursor pos = cursor_goto cursor pos (-far)
end

let skip_none _ = false

let iter_sets ?(from = 0) sets =
  let cursor =
    make_cursor sets ~min_point_size:(-1) ~skip:skip_none
      ~on_chunk_access:ignore
  in
  Cursor.goto cursor from;
  cursor

let iter ?from set = iter_sets ?from [ set ]

type 'a comparator = {
  compare_range :
    int -> int -> 'a Range_value.t list -> 'a Range_value.t list -> unit;
  compare_point :
    int -> int -> 'a Range_value.t option -> 'a Range_value.t option -> unit;
  bound_change : (int -> unit) option;
}

type 'a span_iterator = {
  span : int -> int -> 'a Range_value.t list -> int -> unit;
  point :
    int ->
    int ->
    'a Range_value.t ->
    'a Range_value.t list ->
    int ->
    int ->
    unit;
}

type 'a active = { range : 'a Range.t; rank : int }

type 'a sweep = {
  cursor : 'a cursor;
  (* Keep the transient sweep order in a growable array. Only callbacks
     materialize immutable lists of active values. *)
  mutable active : 'a active option array;
  mutable active_count : int;
  mutable active_values : 'a Range_value.t list option;
  mutable earliest_end : int;
  mutable point : 'a active option;
  mutable to_ : int;
  mutable side : int;
  mutable open_start : int;
}

let make_sweep cursor =
  {
    cursor;
    active = Array.make 8 None;
    active_count = 0;
    active_values = None;
    earliest_end = -1;
    point = None;
    to_ = -far;
    side = 0;
    open_start = -1;
  }

let active_at sweep i = Option.get sweep.active.(i)

let add_active sweep added =
  let count = sweep.active_count in
  let rec search lo hi =
    if lo = hi then lo
    else
      let mid = lo + ((hi - lo) / 2) in
      let current = active_at sweep mid in
      if
        current.rank < added.rank
        || (current.rank = added.rank && current.range.to_ < added.range.to_)
      then search (mid + 1) hi
      else search lo mid
  in
  let index = search 0 count in
  if count = Array.length sweep.active then (
    let grown = Array.make (count * 2) None in
    Array.blit sweep.active 0 grown 0 count;
    sweep.active <- grown);
  Array.blit sweep.active index sweep.active (index + 1) (count - index);
  sweep.active.(index) <- Some added;
  sweep.active_count <- count + 1;
  sweep.active_values <- None;
  let earliest = sweep.earliest_end in
  if earliest < 0 then sweep.earliest_end <- index
  else
    let previous = if index <= earliest then earliest + 1 else earliest in
    let order = compare_end added.range (active_at sweep previous).range in
    sweep.earliest_end <-
      (if order < 0 || (order = 0 && index < previous) then index else previous)

let remove_earliest_active sweep =
  let index = sweep.earliest_end in
  let count = sweep.active_count - 1 in
  Array.blit sweep.active (index + 1) sweep.active index (count - index);
  sweep.active.(count) <- None;
  sweep.active_count <- count;
  sweep.active_values <- None;
  let earliest = ref (-1) in
  for i = 0 to count - 1 do
    if
      !earliest < 0
      || compare_end (active_at sweep i).range (active_at sweep !earliest).range
         < 0
    then earliest := i
  done;
  sweep.earliest_end <- !earliest

let earliest_range sweep =
  if sweep.earliest_end < 0 then None else sweep.active.(sweep.earliest_end)

let sweep_forward sweep pos side =
  let rec trim () =
    match earliest_range sweep with
    | Some current when ends_before current.range pos side ->
        remove_earliest_active sweep;
        trim ()
    | _ -> ()
  in
  trim ();
  cursor_forward sweep.cursor pos side

let count_open sweep predicate =
  let rec count i =
    if i >= 0 && predicate (active_at sweep i).range then count (i - 1)
    else sweep.active_count - i - 1
  in
  count (sweep.active_count - 1)

let sweep_next sweep =
  let from = sweep.to_ in
  let was_point = Option.is_some sweep.point in
  sweep.point <- None;
  let rec step () =
    let next_start, next_side =
      match sweep.cursor.item with
      | None -> (far, 0)
      | Some (range, _) -> (range.from, start_side range)
    in
    match earliest_range sweep with
    | Some current when ends_before current.range next_start next_side ->
        if current.range.to_ > from then (
          sweep.to_ <- current.range.to_;
          sweep.side <- end_side current.range)
        else (
          remove_earliest_active sweep;
          step ())
    | _ -> (
        match sweep.cursor.item with
        | None ->
            sweep.to_ <- far;
            sweep.side <- far
        | Some (range, _) when range.from > from ->
            sweep.to_ <- range.from;
            sweep.side <- start_side range
        | Some (range, rank) when not (Range_value.point range.value) ->
            add_active sweep { range; rank };
            cursor_next sweep.cursor;
            step ()
        | Some (range, _)
          when was_point && range.to_ = from && range.from < range.to_ ->
            (* The previous point reached the same end and hides this one. *)
            cursor_next sweep.cursor;
            step ()
        | Some (range, rank) ->
            sweep.point <- Some { range; rank };
            sweep.to_ <- range.to_;
            sweep.side <- end_side range;
            cursor_next sweep.cursor;
            sweep_forward sweep sweep.to_ sweep.side)
  in
  step ();
  if sweep.open_start < 0 then
    sweep.open_start <- count_open sweep (fun range -> range.from < from)

let sweep_goto sweep pos =
  cursor_goto sweep.cursor pos (-far);
  Array.fill sweep.active 0 sweep.active_count None;
  sweep.active_count <- 0;
  sweep.active_values <- None;
  sweep.earliest_end <- -1;
  sweep.to_ <- pos;
  sweep.side <- -far;
  sweep.open_start <- -1;
  sweep_next sweep

let active_values sweep =
  match sweep.active_values with
  | Some values -> values
  | None ->
      let rec collect i acc =
        if i < 0 then acc
        else collect (i - 1) ((active_at sweep i).range.value :: acc)
      in
      let values = collect (sweep.active_count - 1) [] in
      sweep.active_values <- Some values;
      values

let active_for_point sweep point =
  let rec collect i acc =
    if i < 0 then acc
    else
      let active = active_at sweep i in
      if active.rank < point.rank then acc
      else
        let acc =
          if compare_end active.range point.range >= 0 then
            active.range.value :: acc
          else acc
        in
        collect (i - 1) acc
  in
  collect (sweep.active_count - 1) []

let open_end sweep to_ = count_open sweep (fun range -> range.to_ > to_)

let same_active equal_value a b =
  let count = a.active_count in
  let rec loop i =
    i = count
    || equal_value (active_at a i).range.value (active_at b i).range.value
       && loop (i + 1)
  in
  count = b.active_count && loop 0

let spans ?(min_point_size = -1) sets ~from ~to_ (iterator : _ span_iterator) =
  let sweep =
    make_sweep
      (make_cursor sets ~min_point_size ~skip:skip_none ~on_chunk_access:ignore)
  in
  sweep_goto sweep from;
  let rec scan pos open_ranges =
    let cur_to = min sweep.to_ to_ in
    let open_ranges =
      match sweep.point with
      | Some point ->
          let active = active_for_point sweep point in
          let count = List.length active in
          let open_count =
            if point.range.from < from then count + 1
            else if start_side point.range < 0 then count
            else min count open_ranges
          in
          iterator.point pos cur_to point.range.value active open_count
            point.rank;
          min (open_end sweep cur_to) count
      | None when cur_to > pos ->
          iterator.span pos cur_to (active_values sweep) open_ranges;
          open_end sweep cur_to
      | None -> open_ranges
    in
    if sweep.to_ > to_ then
      open_ranges + if Option.is_some sweep.point then 1 else 0
    else
      let pos = sweep.to_ in
      sweep_next sweep;
      scan pos open_ranges
  in
  scan from sweep.open_start

let for_each_top_chunk sets f =
  List.iter
    (function Empty -> () | Layer layer -> Array.iter f layer.chunks)
    sets

let shared_chunks ?text_diff a b =
  let in_a = Chunk_table.create 16 and shared = Chunk_table.create 16 in
  for_each_top_chunk a (fun placed ->
      if placed.chunk.max_point <= 0 then
        Chunk_table.replace in_a placed.chunk.id placed.offset);
  for_each_top_chunk b (fun placed ->
      match Chunk_table.find_opt in_a placed.chunk.id with
      | None -> ()
      | Some offset ->
          let matches =
            match text_diff with
            | None -> offset = placed.offset
            | Some diff ->
                Change_desc.map_pos diff offset = placed.offset
                && Change_desc.touches_range diff ~from:offset
                     ~to_:(offset + placed.chunk.extent)
                     ()
                   = Change_desc.Untouched
          in
          if matches then Chunk_table.replace shared placed.chunk.id ());
  Chunk_table.mem shared

let rec same_values equal_value a b =
  match (a, b) with
  | [], [] -> true
  | a :: more_a, b :: more_b ->
      equal_value a b && same_values equal_value more_a more_b
  | _ -> false

let compare_in_gap ~equal_value a start_a b start_b length comparator =
  sweep_goto a start_a;
  sweep_goto b start_b;
  let end_b = start_b + length in
  let offset = start_b - start_a in
  let rec scan pos bound_changed =
    let end_a = a.to_ + offset in
    let order = compare_position end_a a.side b.to_ b.side in
    let endpoint = min end_a b.to_ in
    let clip_end = min endpoint end_b in
    let bound_changed =
      match (a.point, b.point) with
      | None, None ->
          if bound_changed then
            Option.iter (fun f -> f pos) comparator.bound_change;
          if clip_end > pos && not (same_active equal_value a b) then
            comparator.compare_range pos clip_end (active_values a)
              (active_values b);
          Option.is_some comparator.bound_change
          && clip_end < end_b
          && (end_a <> b.to_ || open_end a endpoint <> open_end b endpoint)
      | point_a, point_b ->
          let same_cover =
            match (point_a, point_b) with
            | Some x, Some y ->
                equal_value x.range.value y.range.value
                && same_values equal_value (active_for_point a x)
                     (active_for_point b y)
            | _ -> false
          in
          (if not same_cover then
             let value point =
               Option.map (fun point -> point.range.value) point
             in
             comparator.compare_point pos clip_end (value point_a)
               (value point_b)
           else if end_a <> b.to_ && endpoint < end_b then
             (* Adjacent equal replacements can cover the same text while
                producing distinct rendered points. Report their boundary. *)
             Option.iter (fun f -> f endpoint) comparator.bound_change);
          false
    in
    if endpoint <= end_b then (
      if order <= 0 then sweep_next a;
      if order >= 0 then sweep_next b;
      scan endpoint bound_changed)
  in
  scan start_b false

let compare_observing ~on_chunk_access ?(min_point_size = -1)
    ?(equal_value = Range_value.equal) ~old_sets ~new_sets ~text_diff comparator
    =
  let relevant set =
    max_point set > 0
    || ((not (is_empty set)) && max_point set >= min_point_size)
  in
  let a = List.filter relevant old_sets and b = List.filter relevant new_sets in
  let skip = shared_chunks ~text_diff a b in
  let create sets =
    make_sweep (make_cursor sets ~skip ~min_point_size ~on_chunk_access)
  in
  let old_sweep = create a and new_sweep = create b in
  Change_desc.iter_gaps text_diff (fun from_a from_b length ->
      compare_in_gap ~equal_value old_sweep from_a new_sweep from_b length
        comparator);
  if Change_desc.is_empty text_diff && Change_desc.length text_diff = 0 then
    compare_in_gap ~equal_value old_sweep 0 new_sweep 0 0 comparator

let compare ?min_point_size ?equal_value ~old_sets ~new_sets ~text_diff
    comparator =
  compare_observing ~on_chunk_access:ignore ?min_point_size ?equal_value
    ~old_sets ~new_sets ~text_diff comparator

let equal ?(from = 0) ?(to_ = far - 1) old_sets new_sets =
  let distinct other set =
    (not (is_empty set)) && not (List.exists (( == ) set) other)
  in
  let a = List.filter (distinct new_sets) old_sets in
  let b = List.filter (distinct old_sets) new_sets in
  if List.length a <> List.length b then false
  else if a = [] then true
  else
    let skip = shared_chunks a b in
    let create sets =
      let sweep =
        make_sweep
          (make_cursor sets ~skip ~min_point_size:0 ~on_chunk_access:ignore)
      in
      sweep_goto sweep from;
      sweep
    in
    let a = create a and b = create b in
    let rec scan () =
      let same_point =
        match (a.point, b.point) with
        | None, _ -> true
        | Some a, Some b -> Range_value.equal a.range.value b.range.value
        | Some _, None -> false
      in
      if
        a.to_ <> b.to_
        || (not (same_active Range_value.equal a b))
        || not same_point
      then false
      else if a.to_ > to_ then true
      else (
        sweep_next a;
        sweep_next b;
        scan ())
    in
    scan ()

module For_testing = struct
  type chunk_id = Chunk_id.t

  let same_chunk = Chunk_id.equal

  let top_chunks = function
    | Empty -> []
    | Layer layer ->
        Array.to_list (Array.map (fun placed -> placed.chunk.id) layer.chunks)

  let next_layer = function Empty -> Empty | Layer layer -> layer.next

  let compare ~on_chunk_access ?min_point_size ~old_sets ~new_sets ~text_diff
      comparator =
    compare_observing ~on_chunk_access ?min_point_size ~old_sets ~new_sets
      ~text_diff comparator
end
