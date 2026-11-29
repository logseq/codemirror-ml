(* SPDX-License-Identifier: MIT
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others
   Ported from src/lint.ts in CodeMirror lint f71583124fa13052d0ac1c5ead5813448a429353.
   Marker order and mapping follow CodeMirror state 6.7.6 and view 6.44.2. *)

type severity = Hint | Info | Warning | Error

let severity_weight = function Hint -> 1 | Info -> 2 | Warning -> 3 | Error -> 4

let severity_name = function
  | Hint -> "hint"
  | Info -> "info"
  | Warning -> "warning"
  | Error -> "error"

type range = { from : int; to_ : int }
type id = { hash : int }

let equal_id (left : id) (right : id) = left == right
let id_key id = string_of_int id.hash

let serial = Atomic.make 0

module Id_table = Hashtbl.Make (struct
  type t = id
  let equal = equal_id
  let hash id = id.hash
end)

type 'view action = {
  name : string;
  button_class : string option;
  apply : 'view -> range -> unit;
}

type ('view, 'node) diagnostic = {
  id : id;
  original : range;
  severity : severity;
  message : string;
  mark_class : string option;
  source : string option;
  render_message : ('view -> 'node) option;
  actions : 'view action list;
}

type create_error = Invalid_range

let make ~mark_class ~source ~render_message ~actions ~severity ~message original =
  let id = { hash = Atomic.fetch_and_add serial 1 } in
  { id; original; severity; message; mark_class; source; render_message; actions }

let create ?mark_class ?source ?render_message ?(actions = []) ~severity ~message original =
  if original.from < 0 || original.to_ < original.from then Result.Error Invalid_range
  else Ok (make ~mark_class ~source ~render_message ~actions ~severity ~message original)

let create_reported_point ~severity ~message position =
  make ~mark_class:None ~source:None ~render_message:None ~actions:[] ~severity
    ~message { from = position; to_ = position }

type document = { length : int; is_line_break : int -> bool }

type marker_kind =
  | Point
  | Mark of { inclusive_end : bool; classes : string list }

type ('view, 'node) marker = {
  span : range;
  kind : marker_kind;
  strength : severity;
  members : ('view, 'node) diagnostic list;
}

type ('view, 'node) resolved = {
  diagnostic : ('view, 'node) diagnostic;
  current : range;
}

(* Relative order of CodeMirror view's decoration sides. *)
type side = Excluded_end | Before_text_point | Included_end | Excluded_start

let side_rank = function
  | Excluded_end -> 0
  | Before_text_point -> 1
  | Included_end -> 2
  | Excluded_start -> 3

let start_side = function Point -> Before_text_point | Mark _ -> Excluded_start

let end_side = function
  | Point -> Before_text_point
  | Mark { inclusive_end = true; _ } -> Included_end
  | Mark { inclusive_end = false; _ } -> Excluded_end

let compare_boundary left_pos left_side right_pos right_side =
  let order = Int.compare left_pos right_pos in
  if order = 0 then Int.compare (side_rank left_side) (side_rank right_side) else order

let compare_end_start left right =
  compare_boundary left.span.to_ (end_side left.kind) right.span.from (start_side right.kind)

let fits placed marker =
  match placed with [] -> true | last :: _ -> compare_end_start last marker <= 0

(* A layer is a balanced tree of the upstream RangeSet's 250-marker chunks.
   An offset shifts an untouched subtree without rebuilding its markers. *)
type ('view, 'node) tree = Empty | Tree of ('view, 'node) subtree

and ('view, 'node) subtree = {
  offset : int;
  first : int;
  last : int;
  last_side : side;
  count : int;
  contents : ('view, 'node) contents;
}

and ('view, 'node) contents =
  | Chunk of ('view, 'node) marker list
  | Branch of ('view, 'node) tree * ('view, 'node) tree

(* Lookup walks decoration layers. Iteration merges them by position. *)
type ('view, 'node) t = ('view, 'node) tree list

let empty = []

let shift_tree offset = function
  | Empty -> Empty
  | Tree node as tree ->
      if offset = 0 then tree else Tree { node with offset = node.offset + offset }

let join left right =
  match (left, right) with
  | Empty, tree | tree, Empty -> tree
  | Tree a, Tree b ->
      Tree
        { offset = 0; first = a.first + a.offset; last = b.last + b.offset;
          last_side = b.last_side; count = a.count + b.count; contents = Branch (left, right) }

let chunk count first last markers =
  Tree
    { offset = 0; first; last = last.span.to_; last_side = end_side last.kind;
      count; contents = Chunk markers }

let build_tree markers =
  let rec chunks count taken result = function
    | marker :: rest when count < 250 -> chunks (count + 1) (marker :: taken) result rest
    | remaining ->
        (match taken with
        | [] -> Array.of_list (List.rev result)
        | last :: _ ->
            let markers = List.rev taken in
            let leaf = chunk count (List.hd markers).span.from last markers in
            chunks 0 [] (leaf :: result) remaining)
  in
  let leaves = chunks 0 [] [] markers in
  let rec build from to_ =
    if from = to_ then Empty
    else if from + 1 = to_ then leaves.(from)
    else
      let middle = from + ((to_ - from) / 2) in
      join (build from middle) (build middle to_)
  in
  build 0 (Array.length leaves)

let rec build_layers markers =
  let placed, deferred =
    List.fold_left
      (fun (placed, deferred) marker ->
        if fits placed marker then (marker :: placed, deferred) else (placed, marker :: deferred))
      ([], []) markers
  in
  match placed with
  | [] -> []
  | _ -> build_tree (List.rev placed) :: build_layers (List.rev deferred)

let shift_marker offset marker =
  if offset = 0 then marker
  else
    { marker with span = { from = marker.span.from + offset; to_ = marker.span.to_ + offset } }

let between lint ~from ~to_ visit =
  let rec scan offset = function
    | Empty -> true
    | Tree node ->
        let offset = offset + node.offset in
        if node.last + offset < from || node.first + offset > to_ then true
        else
          match node.contents with
          | Chunk markers ->
              List.for_all
                (fun marker ->
                  marker.span.to_ + offset < from || marker.span.from + offset > to_
                  || visit (shift_marker offset marker))
                markers
          | Branch (left, right) -> scan offset left && scan offset right
  in
  ignore (List.for_all (scan 0) lint)

let rec fold_tree visit offset acc = function
  | Empty -> acc
  | Tree node ->
      let offset = offset + node.offset in
      match node.contents with
      | Chunk markers ->
          List.fold_left (fun acc marker -> visit acc (shift_marker offset marker)) acc markers
      | Branch (left, right) -> fold_tree visit offset (fold_tree visit offset acc left) right

let fold_markers visit = List.fold_left (fold_tree visit 0)

type ('view, 'node) cursor = {
  marker : ('view, 'node) marker;
  chunk_offset : int;
  remaining_chunk : ('view, 'node) marker list;
  remaining_tree : (int * ('view, 'node) tree) list;
}

let rec advance offset chunk pending =
  match chunk with
  | marker :: remaining_chunk ->
      Some { marker = shift_marker offset marker; chunk_offset = offset;
             remaining_chunk; remaining_tree = pending }
  | [] ->
      match pending with
      | [] -> None
      | (_, Empty) :: rest -> advance 0 [] rest
      | (parent_offset, Tree node) :: rest ->
          let offset = parent_offset + node.offset in
          match node.contents with
          | Chunk markers -> advance offset markers rest
          | Branch (left, right) -> advance 0 [] ((offset, left) :: (offset, right) :: rest)

let compare_cursors left right =
  match (left, right) with
  | None, None -> 0
  | None, Some _ -> 1
  | Some _, None -> -1
  | Some left, Some right ->
      let left = left.marker and right = right.marker in
      let by_start =
        compare_boundary left.span.from (start_side left.kind) right.span.from (start_side right.kind)
      in
      if by_start <> 0 then by_start
      else compare_boundary left.span.to_ (end_side left.kind) right.span.to_ (end_side right.kind)

(* Follow RangeSet's heap order, including exact ties after points from
   different layers map to the same position. *)
let fold_ordered visit initial lint =
  match lint with
  | [] -> initial
  | [ layer ] -> fold_tree visit 0 initial layer
  | _ ->
      let heap = Array.of_list (List.map (fun layer -> advance 0 [] [ 0, layer ]) lint) in
      let size = Array.length heap in
      let rec bubble index =
        let left = (2 * index) + 1 in
        if left < size then (
          let right = left + 1 in
          let child =
            if right < size && compare_cursors heap.(left) heap.(right) >= 0 then right else left
          in
          if compare_cursors heap.(index) heap.(child) >= 0 then (
            let current = heap.(index) in
            heap.(index) <- heap.(child);
            heap.(child) <- current;
            bubble child))
      in
      for index = size / 2 downto 0 do
        bubble index
      done;
      let rec consume acc =
        match heap.(0) with
        | None -> acc
        | Some cursor ->
            let acc = visit acc cursor.marker in
            heap.(0) <- advance cursor.chunk_offset cursor.remaining_chunk cursor.remaining_tree;
            bubble 0;
            consume acc
      in
      consume initial

let markers lint =
  List.rev (fold_ordered (fun markers marker -> marker :: markers) [] lint)

let diagnostic_count lint =
  List.fold_left (fun count -> function Empty -> count | Tree node -> count + node.count) 0 lint

let compare_report left right =
  let order = Int.compare left.original.from right.original.from in
  if order = 0 then Int.compare left.original.to_ right.original.to_ else order

let strongest left diagnostic =
  if severity_weight diagnostic.severity > severity_weight left then diagnostic.severity else left

let rec only_line_breaks document from to_ =
  from = to_ || (document.is_line_break from && only_line_breaks document (from + 1) to_)

let make_marker document from to_ members =
  let aligned diagnostic =
    diagnostic.original.from = from && (diagnostic.original.to_ = to_ || to_ = document.length)
  in
  let point =
    List.exists aligned members
    && (from = to_ || (to_ - from < 10 && only_line_breaks document from to_))
  in
  let strength = List.fold_left strongest Hint members in
  if point then { span = { from; to_ = from }; kind = Point; strength; members }
  else
    let inclusive_end = List.exists (fun diagnostic -> diagnostic.original.to_ > to_) members in
    let classes =
      List.filter_map
        (fun diagnostic ->
          match diagnostic.mark_class with Some name when name <> "" -> Some name | _ -> None)
        members
    in
    { span = { from; to_ }; kind = Mark { inclusive_end; classes }; strength; members }

let rec take_at from taken = function
  | diagnostic :: rest when diagnostic.original.from = from ->
      take_at from (diagnostic :: taken) rest
  | remaining -> (List.rev taken, remaining)

let replace ?(marker_filter = Fun.id) ~document reports =
  let rec sweep position active remaining result =
    match (active, remaining) with
    | [], [] -> List.rev result
    | [], next :: _ when next.original.from > document.length -> List.rev result
    | _ ->
        let from =
          match (active, remaining) with [], next :: _ -> next.original.from | _ -> position
        in
        let starting, remaining = take_at from [] remaining in
        let members = active @ starting in
        let limit =
          match remaining with
          | next :: _ -> min document.length next.original.from
          | [] -> document.length
        in
        let to_ =
          List.fold_left (fun limit diagnostic -> min limit diagnostic.original.to_) limit members
        in
        let result = make_marker document from to_ members :: result in
        if to_ = document.length then List.rev result
        else
          let active = List.filter (fun diagnostic -> diagnostic.original.to_ > to_) members in
          sweep to_ active remaining result
  in
  build_layers (sweep 0 [] (List.stable_sort compare_report (marker_filter reports)) [])

type association = Before | After
type range_touch = Untouched | Touched | Covered

type position_map = {
  map_pos : association -> int -> int;
  track_deleted : association -> int -> int option;
  touches_range : range -> range_touch;
}

let map_marker changes offset marker =
  let from = marker.span.from + offset in
  let to_ = marker.span.to_ + offset in
  let mapped from to_ =
    if from = marker.span.from && to_ = marker.span.to_ then marker
    else { marker with span = { from; to_ } }
  in
  match marker.kind with
  | Point ->
      Option.map (fun pos -> mapped pos pos) (changes.track_deleted Before from)
  | Mark { inclusive_end; _ } ->
      let from = changes.map_pos After from in
      let to_ = changes.map_pos (if inclusive_end then After else Before) to_ in
      if from < to_ then Some (mapped from to_) else None

(* A mapped point at a mark's start can move ahead of that mark in the
   same layer. A point inside a mark needs a separate layer. *)
let rec reorder_point marker later = function
  | [] -> None
  | previous :: earlier as placed ->
      if compare_end_start previous marker <= 0 then
        Some (List.rev_append later (marker :: placed))
      else if compare_end_start marker previous > 0 then None
      else reorder_point marker (previous :: later) earlier

let map changes lint =
  let map_chunk previous offset deferred markers =
    let fits_here placed marker =
      match (placed, previous) with
      | [], Some (pos, side) ->
          compare_boundary pos side marker.span.from (start_side marker.kind) <= 0
      | _ -> fits placed marker
    in
    let mapped, deferred, count =
      List.fold_left
        (fun (placed, deferred, count) old ->
          match map_marker changes offset old with
          | None -> (placed, deferred, count)
          | Some marker when fits_here placed marker -> (marker :: placed, deferred, count + 1)
          | Some marker ->
              let reordered =
                match marker.kind with
                | Point -> reorder_point marker [] placed
                | Mark _ -> None
              in
              match reordered with
              | Some placed -> (placed, deferred, count + 1)
              | None -> (placed, marker :: deferred, count))
        ([], deferred, 0) markers
    in
    match mapped with
    | [] -> (Empty, deferred)
    | last :: _ ->
        let markers = List.rev mapped in
        (chunk count (List.hd markers).span.from last markers, deferred)
  in
  let rec map_tree previous parent_offset deferred = function
    | Empty -> (Empty, deferred)
    | Tree node as tree ->
        let offset = parent_offset + node.offset in
        let from = node.first + offset in
        let to_ = node.last + offset in
        match changes.touches_range { from; to_ } with
        | Covered -> (Empty, deferred)
        | Untouched ->
            let displacement = changes.map_pos Before from - from in
            (shift_tree (parent_offset + displacement) tree, deferred)
        | Touched ->
            match node.contents with
            | Chunk markers -> map_chunk previous offset deferred markers
            | Branch (left, right) ->
                let left, deferred = map_tree previous offset deferred left in
                let previous =
                  match left with
                  | Empty -> previous
                  | Tree node -> Some (node.last + node.offset, node.last_side)
                in
                let right, deferred = map_tree previous offset deferred right in
                (join left right, deferred)
  in
  let rec map_layers = function
    | [] -> []
    | layer :: rest as before ->
        let mapped, deferred = map_tree None 0 [] layer in
        let mapped_rest = map_layers rest in
        match deferred with
        | [] when mapped == layer && mapped_rest == rest -> before
        | _ ->
            let rest = build_layers (List.rev deferred) @ mapped_rest in
            (match mapped with Empty -> rest | Tree _ -> mapped :: rest)
  in
  map_layers lint

let has_id id members = List.exists (fun diagnostic -> equal_id id diagnostic.id) members

type ('view, 'node) pending_diagnostic = {
  report : ('view, 'node) diagnostic;
  started : int;
  mutable seen : bool;
  mutable next : ('view, 'node) pending_diagnostic option;
}

let iter lint callback =
  (* Keep membership lookup separate from encounter order. An entry lasts
     for one consecutive run of the diagnostic through the marker stream. *)
  let pending = Id_table.create 16 in
  let first = ref None and last = ref None in
  let link previous following =
    match previous with None -> first := following | Some entry -> entry.next <- following
  in
  let see from report =
    match Id_table.find pending report.id with
    | entry -> entry.seen <- true
    | exception Not_found ->
        let entry = { report; started = from; seen = true; next = None } in
        Id_table.add pending report.id entry;
        let following = Some entry in
        link !last following;
        last := following
  in
  let rec finish_missing to_ previous = function
    | None -> last := previous
    | Some entry as current ->
        if entry.seen then (
          entry.seen <- false;
          finish_missing to_ current entry.next)
        else (
          Id_table.remove pending entry.report.id;
          callback { diagnostic = entry.report; current = { from = entry.started; to_ } };
          link previous entry.next;
          finish_missing to_ previous entry.next)
  in
  let visit last_end marker =
    List.iter (see marker.span.from) marker.members;
    finish_missing last_end None !first;
    marker.span.to_
  in
  let last_end = fold_ordered visit 0 lint in
  finish_missing last_end None !first

type ('view, 'node) search =
  | Searching of ('view, 'node) resolved option
  | Found of ('view, 'node) resolved

let find ?id ?(after = 0) lint =
  let rec scan_chunk found offset = function
    | [] -> Searching found
    | marker :: rest ->
        if marker.span.to_ + offset < after then scan_chunk found offset rest
        else if Option.fold ~none:false ~some:(fun id -> not (has_id id marker.members)) id then
          scan_chunk found offset rest
        else
          let marker = shift_marker offset marker in
          match found with
          | None ->
              let diagnostic =
                match id with
                | None -> List.hd marker.members
                | Some id -> List.find (fun diagnostic -> equal_id id diagnostic.id) marker.members
              in
              scan_chunk (Some { diagnostic; current = marker.span }) offset rest
          | Some selected when has_id selected.diagnostic.id marker.members ->
              let current = { selected.current with to_ = marker.span.to_ } in
              scan_chunk (Some { selected with current }) offset rest
          | Some selected -> Found selected
  in
  let rec scan_tree position found = function
    | Empty -> Searching found
    | Tree node ->
        let position = position + node.offset in
        if node.last + position < after then Searching found
        else
          match node.contents with
          | Chunk markers -> scan_chunk found position markers
          | Branch (left, right) ->
              (match scan_tree position found left with
              | Searching found -> scan_tree position found right
              | Found _ as result -> result)
  in
  let rec scan_layers found = function
    | [] -> found
    | layer :: rest ->
        match scan_tree 0 found layer with
        | Searching found -> scan_layers found rest
        | Found found -> Some found
  in
  scan_layers None lint

let resolve_action lint id ~index =
  if index < 0 then None
  else
    match find ~id lint with
    | None -> None
    | Some { diagnostic; current } ->
        Option.map (fun action -> (action, current)) (List.nth_opt diagnostic.actions index)

let next ~selection lint =
  let found = if selection.to_ = max_int then None else find ~after:(selection.to_ + 1) lint in
  match found with
  | Some _ -> found
  | None ->
      (match find lint with
      | Some selected as first
        when selected.current.from <> selection.from || selected.current.to_ <> selection.to_ ->
          first
      | _ -> None)

let previous ~selection lint =
  let later range = function
    | Some earlier when earlier.from >= range.from -> Some earlier
    | _ -> Some range
  in
  let before, last =
    fold_markers
      (fun (before, last) marker ->
        let range = marker.span in
        let before = if range.to_ < selection.to_ then later range before else before in
        (before, later range last))
      (None, None) lint
  in
  match before with
  | Some _ -> before
  | None -> (match last with Some range when range.from <> selection.from -> last | _ -> None)
