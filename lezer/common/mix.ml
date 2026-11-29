(* Ported from @lezer/common 1.5.7 src/mix.ts.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT license. *)

type overlay_selection = Skip | Include | Range of Range.t

type overlay =
  | Ranges of Range.t list
  | Predicate of (Syntax_node.t -> overlay_selection)

type nested_parse = {
  parser : Parser.t;
  overlay : overlay option;
  bracketed : bool;
}

type mount_target = {
  node : Syntax_node.t;
  packed : bool;
  mutable mounted : Tree.mount option;
}

type inner_parse = {
  parser : Parser_id.t;
  parse : Partial_parse.t;
  overlay : Range.t list option;
  bracketed : bool;
  target : mount_target;
  from : int;
}

type overlay_ranges = Sorted of Range.t array | Unsorted of Range.t list

type reusable_mount = {
  fragment : Fragment.t;
  mount : Tree.mount;
  pos : int;
  overlay_ranges : overlay_ranges option Lazy.t;
}

let index_ranges ranges =
  let rec sorted previous = function
    | [] -> true
    | (r : Range.t) :: tail ->
        previous <= r.from && r.from < r.to_ && sorted r.from tail
  in
  if sorted min_int ranges then Sorted (Array.of_list ranges)
  else Unsorted ranges

let iter_ranges_from ranges from to_ f =
  match ranges with
  | Unsorted ranges -> List.iter f ranges
  | Sorted ranges ->
      let rec seek low high =
        if low = high then low
        else
          let middle = low + ((high - low) / 2) in
          if ranges.(middle).from < from then seek (middle + 1) high
          else seek low middle
      in
      let size = Array.length ranges in
      let rec scan i =
        if i < size && ranges.(i).from < to_ then (
          f ranges.(i);
          scan (i + 1))
      in
      scan (seek 0 size)

(* The lookup index tracks covered positions independently of the order in
   which ranges are appended to the overlay. Indexed intervals are disjoint. *)
module Intervals = Map.Make (Int)

let overlaps intervals from to_ =
  match Intervals.find_last_opt (fun start -> start < to_) intervals with
  | Some (_, finish) -> finish > from
  | None -> false

let add_interval intervals from to_ =
  let from, to_, intervals =
    match Intervals.find_last_opt (fun start -> start <= from) intervals with
    | Some (start, finish) when finish >= from ->
        (start, max finish to_, Intervals.remove start intervals)
    | _ -> (from, to_, intervals)
  in
  let rec merge to_ intervals =
    match Intervals.find_first_opt (fun start -> start >= from) intervals with
    | Some (start, finish) when start <= to_ ->
        merge (max to_ finish) (Intervals.remove start intervals)
    | _ -> Intervals.add from to_ intervals
  in
  merge to_ intervals

type overlay_index = Unindexed | Indexed of int Intervals.t | Irregular

let index_interval index (range : Range.t) =
  match index with
  | Indexed intervals when range.from < range.to_ ->
      Indexed (add_interval intervals range.from range.to_)
  | Indexed _ -> Irregular
  | _ -> index

let stopped_inner : (Node_prop.tree_scope, int) Node_prop.t =
  Node_prop.create_tree ()

let check_ranges ranges =
  if List.exists (fun (r : Range.t) -> r.from >= r.to_) ranges then
    let describe (r : Range.t) =
      Printf.sprintf "{\"from\":%d,\"to\":%d}" r.from r.to_
    in
    invalid_arg
      ("Invalid inner parse ranges given: ["
      ^ String.concat "," (List.map describe ranges)
      ^ "]")

(* Remove the gaps between the outer ranges. The mount still records the
   original overlay, since the holes belong to the outer parse's input. *)
let punch_ranges outer ranges =
  let rec cut found outer ranges =
    match (outer, ranges) with
    | _, [] -> List.rev found
    | ( (before : Range.t) :: ((after : Range.t) :: _ as rest),
        (r : Range.t) :: tail ) ->
        if r.from >= after.from then cut found rest ranges
        else if r.to_ <= before.to_ then cut (r :: found) outer tail
        else
          let found =
            if r.from < before.to_ then { r with to_ = before.to_ } :: found
            else found
          in
          if r.to_ > after.from then
            cut found rest ({ r with from = after.from } :: tail)
          else cut found outer tail
    | _ -> List.rev_append found ranges
  in
  cut [] outer ranges

let shift_ranges offset =
  List.map (fun (r : Range.t) ->
      Range.make ~from:(r.from + offset) ~to_:(r.to_ + offset))

(* Collect the intervals covered by exactly one overlay. These intervals
   cannot be reused, even when the outer tree has a fragment there. *)
let find_cover_changes a b ~from ~to_ =
  let next inside = function
    | [] -> max_int
    | (r : Range.t) :: _ -> if inside then r.to_ else r.from
  in
  let step inside ranges =
    match (inside, ranges) with
    | true, _ :: tail -> (false, tail)
    | _ -> (true, ranges)
  in
  let rec loop acc pos in_a a in_b b =
    let next_a = next in_a a and next_b = next in_b b in
    let next_pos = min next_a next_b in
    let start = max pos from and finish = min next_pos to_ in
    let acc =
      if in_a <> in_b && start < finish then
        Range.make ~from:start ~to_:finish :: acc
      else acc
    in
    if next_pos >= to_ then List.rev acc
    else
      let in_a, a = if next_a = next_pos then step in_a a else (in_a, a) in
      let in_b, b = if next_b = next_pos then step in_b b else (in_b, b) in
      loop acc next_pos in_a a in_b b
  in
  loop [] min_int false a false b

let enter_fragments mounts ranges =
  let add acc ({ fragment; mount; pos; _ } : reusable_mount) =
    let start =
      match mount.overlay with Some (r :: _) -> pos + r.from | _ -> pos
    in
    let finish = start + Tree.length mount.tree in
    let from = max fragment.from start and to_ = min fragment.to_ finish in
    let make ~from ~to_ ~open_start ~open_end =
      Fragment.create ~from ~to_ ~offset:(-start)
        ~open_start:(open_start || fragment.open_start)
        ~open_end:(open_end || fragment.open_end)
        mount.tree
    in
    match mount.overlay with
    | None ->
        make ~from ~to_ ~open_start:(fragment.from >= start)
          ~open_end:(fragment.to_ <= finish)
        :: acc
    | Some overlay ->
        let changes =
          find_cover_changes ranges (shift_ranges pos overlay) ~from ~to_
        in
        let emit acc start finish =
          if start >= finish then acc
          else
            make ~from:start ~to_:finish ~open_start:(fragment.from >= start)
              ~open_end:(fragment.to_ <= finish)
            :: acc
        in
        let rec keep acc from = function
          | [] -> emit acc from to_
          | (change : Range.t) :: tail ->
              keep (emit acc from change.from) change.to_ tail
        in
        keep acc from changes
  in
  List.rev (List.fold_left add [] mounts)

let scan_mode = Tree.mode ~include_anonymous:true ~ignore_mounts:true ()

let structure_mode =
  Tree.mode ~include_anonymous:true ~ignore_mounts:true ~exclude_buffers:true ()

let structure_enter_mode =
  Tree.mode ~include_anonymous:true ~ignore_mounts:true ~ignore_overlays:true
    ~exclude_buffers:true ()

type structure_cursor = {
  cursor : Tree_cursor.t;
  offset : int;
  mutable done_ : bool;
}

let structure_move_to structure from =
  let cursor = structure.cursor and pos = from - structure.offset in
  let rec move () =
    if (not structure.done_) && Tree_cursor.from cursor < pos then
      if
        Tree_cursor.to_ cursor >= pos
        && Tree_cursor.enter ~side:Tree.Right ~mode:structure_enter_mode cursor
             pos
      then move ()
      else if Tree_cursor.to_ cursor <= pos then
        if Tree_cursor.next ~enter:false cursor then move ()
        else structure.done_ <- true
  in
  move ()

let structure_has_node structure cursor =
  let from = Tree_cursor.from cursor in
  structure_move_to structure from;
  (not structure.done_)
  && Tree_cursor.from structure.cursor + structure.offset = from
  &&
  match (Tree_cursor.tree structure.cursor, Tree_cursor.tree cursor) with
  | Some old, Some target ->
      let rec first_child_matches tree =
        tree == target
        || Tree.child_count tree > 0
           &&
           match Tree.child tree 0 with
           | 0, Tree.Node child -> first_child_matches child
           | _ -> false
      in
      first_child_matches old
  | _ -> false

type fragment_position = {
  fragment : Fragment.t;
  end_ : int;
  structure : structure_cursor;
  remaining : Fragment.t list;
}

let fragment_position = function
  | [] -> None
  | (fragment : Fragment.t) :: remaining ->
      let end_ =
        match Tree.prop fragment.tree stopped_inner with
        | None -> fragment.to_
        | Some stop -> min fragment.to_ (stop - fragment.offset)
      in
      let structure =
        {
          cursor = Tree.cursor ~mode:structure_mode fragment.tree;
          offset = -fragment.offset;
          done_ = false;
        }
      in
      Some { fragment; end_; structure; remaining }

type active_overlay = {
  parser : Parser.t;
  predicate : Syntax_node.t -> overlay_selection;
  mounts : reusable_mount list;
  slot : inner_parse option ref;
  start : int;
  bracketed : bool;
  target : mount_target;
  mutable depth : int;
  mutable reversed_ranges : Range.t list;
  mutable covered_ranges : overlay_index;
}

type coverage = {
  ranges : Range.t list;
  mutable remaining : Range.t list;
  mutable previous_from : int;
  mutable depth : int;
}

type cover = Uncovered | Partial | Full

let check_cover covered from to_ =
  let rec skip = function
    | (r : Range.t) :: rest when r.to_ <= from -> skip rest
    | ranges -> ranges
  in
  match covered with
  | [] -> Uncovered
  | c :: _ -> (
      (* Preorder visits candidate start positions from left to right. *)
      let remaining =
        if from < c.previous_from then c.ranges else c.remaining
      in
      c.previous_from <- from;
      c.remaining <- skip remaining;
      match c.remaining with
      | r :: _ when r.from < to_ ->
          if r.from <= from && r.to_ >= to_ then Full else Partial
      | _ -> Uncovered)

type scan = {
  tree : Tree.t;
  cursor : Tree_cursor.t;
  scheduled : inner_parse option ref Queue.t;
  mutable targets : mount_target list;
  mutable fragment : fragment_position option;
  mutable overlays : active_overlay list;
  mutable covered : coverage list;
}

let reused_node scan from to_ =
  let rec seek = function
    | Some fp when from >= fp.end_ -> seek (fragment_position fp.remaining)
    | position -> position
  in
  scan.fragment <- seek scan.fragment;
  match scan.fragment with
  | Some fp when fp.fragment.from <= from && fp.end_ >= to_ ->
      structure_has_node fp.structure scan.cursor
  | _ -> false

let find_mounts scan pos parser =
  match scan.fragment with
  | None -> []
  | Some fp ->
      let cursor = fp.structure.cursor in
      ignore (Tree_cursor.move_to ~side:Tree.Right cursor pos);
      let rec ancestors acc = function
        | None -> List.rev acc
        | Some node ->
            let acc =
              match Syntax_node.tree node with
              | None -> acc
              | Some tree -> (
                  match Tree.prop tree Tree.mounted with
                  | Some mount when Parser_id.equal mount.parser parser ->
                      let overlay_ranges =
                        lazy (Option.map index_ranges mount.overlay)
                      in
                      let rec collect acc = function
                        | (fragment : Fragment.t) :: more
                          when fragment.from < Syntax_node.to_ node ->
                            let acc =
                              if fragment.tree == fp.fragment.tree then
                                {
                                  fragment;
                                  mount;
                                  pos = Syntax_node.from node - fragment.offset;
                                  overlay_ranges;
                                }
                                :: acc
                              else acc
                            in
                            collect acc more
                        | _ -> acc
                      in
                      collect acc (fp.fragment :: fp.remaining)
                  | _ -> acc)
            in
            ancestors acc (Syntax_node.parent node)
      in
      ancestors [] (Some (Tree_cursor.node cursor))

let reuse_overlay_ranges overlay from to_ =
  let first_match =
    List.find_map
      (fun ({ fragment; overlay_ranges; pos; _ } : reusable_mount) ->
        if fragment.from <= from && fragment.to_ >= to_ then
          Option.map (fun ranges -> (pos, ranges)) (Lazy.force overlay_ranges)
        else None)
      overlay.mounts
  in
  Option.iter
    (fun (pos, ranges) ->
      (match overlay.covered_ranges with
      | Unindexed ->
          overlay.covered_ranges <-
            List.fold_left index_interval (Indexed Intervals.empty)
              overlay.reversed_ranges
      | _ -> ());
      let overlaps_existing from to_ =
        match overlay.covered_ranges with
        | Indexed intervals when from < to_ -> overlaps intervals from to_
        | _ ->
            List.exists
              (fun (r : Range.t) -> r.from < to_ && r.to_ > from)
              overlay.reversed_ranges
      in
      iter_ranges_from ranges (from - pos) (to_ - pos) (fun (r : Range.t) ->
          let start = r.from + pos and finish = r.to_ + pos in
          if
            start >= from && finish <= to_
            && not (overlaps_existing start finish)
          then (
            let range = Range.make ~from:start ~to_:finish in
            overlay.reversed_ranges <- range :: overlay.reversed_ranges;
            overlay.covered_ranges <-
              index_interval overlay.covered_ranges range)))
    first_match

let collect_overlay_range overlay node from to_ =
  let range =
    match overlay.predicate node with
    | Skip -> None
    | Include -> Some (Range.make ~from ~to_)
    | Range range -> Some range
  in
  match range with
  | Some r when r.from < r.to_ ->
      overlay.covered_ranges <- index_interval overlay.covered_ranges r;
      overlay.reversed_ranges <-
        (match overlay.reversed_ranges with
        | prev :: rest when prev.to_ = r.from ->
            { prev with to_ = r.to_ } :: rest
        | rest -> r :: rest)
  | _ -> ()

let start_inner input ~parser ~mounts ~overlay ~bracketed ~target ~from ranges =
  let parse, from =
    match ranges with
    | [] ->
        (Parser.start_parse parser (Input.of_text (Input.Text.of_utf8 "")), from)
    | (first : Range.t) :: _ ->
        check_ranges ranges;
        ( Parser.start_parse
            ~fragments:(enter_fragments mounts ranges)
            ~ranges parser input,
          first.from )
  in
  { parser = Parser.id parser; parse; overlay; bracketed; target; from }

let scan_inner (nest : Syntax_node.t -> Input.t -> nested_parse option) input
    outer_ranges stop scan =
  let work = ref 0 in
  let start_cost = 20 in
  let close_overlay overlay =
    let original = List.rev overlay.reversed_ranges in
    let ranges = punch_ranges outer_ranges original in
    if ranges <> [] then (
      work := !work + start_cost;
      overlay.slot :=
        Some
          (start_inner input ~parser:overlay.parser ~mounts:overlay.mounts
             ~overlay:(Some (shift_ranges (-overlay.start) original))
             ~bracketed:overlay.bracketed ~target:overlay.target
             ~from:overlay.start ranges))
  in
  let rec walk () =
    if !work >= 2000 then false
    else (
      incr work;
      let cursor = scan.cursor in
      let from = Tree_cursor.from cursor and to_ = Tree_cursor.to_ cursor in
      let enter =
        if Option.fold ~none:false ~some:(fun stop -> from >= stop) stop then
          false
        else if reused_node scan from to_ then (
          (match scan.overlays with
          | overlay :: _ -> reuse_overlay_ranges overlay from to_
          | [] -> ());
          false)
        else
          match check_cover scan.covered from to_ with
          | Full -> false
          | Partial -> true
          | Uncovered -> (
              let nested =
                if Node_type.is_anonymous (Tree_cursor.node_type cursor) then
                  None
                else nest (Tree_cursor.node cursor) input
              in
              match nested with
              | Some { parser; overlay; bracketed }
                when from < to_ || Option.is_none overlay -> (
                  let target =
                    {
                      node = Tree_cursor.node cursor;
                      packed = Option.is_none (Tree_cursor.tree cursor);
                      mounted = None;
                    }
                  in
                  scan.targets <- target :: scan.targets;
                  let mounts = find_mounts scan from (Parser.id parser) in
                  let schedule_explicit original =
                    let wanted =
                      match original with
                      | Some ranges -> ranges
                      | None ->
                          if from < to_ then [ Range.make ~from ~to_ ] else []
                    in
                    let ranges = punch_ranges outer_ranges wanted in
                    if ranges <> [] then work := !work + start_cost;
                    (if ranges <> [] || Option.is_none original then
                       let overlay =
                         Option.map (shift_ranges (-from)) original
                       in
                       let inner =
                         start_inner input ~parser ~mounts ~overlay ~bracketed
                           ~target ~from ranges
                       in
                       Queue.add (ref (Some inner)) scan.scheduled);
                    match original with
                    | None -> false
                    | Some _ ->
                        if ranges <> [] then
                          scan.covered <-
                            {
                              ranges;
                              remaining = ranges;
                              previous_from = min_int;
                              depth = 0;
                            }
                            :: scan.covered;
                        true
                  in
                  match overlay with
                  | None -> schedule_explicit None
                  | Some (Ranges ranges) -> schedule_explicit (Some ranges)
                  | Some (Predicate predicate) ->
                      (* Reserve the host's place before discovering its descendants. *)
                      let slot = ref None in
                      Queue.add slot scan.scheduled;
                      scan.overlays <-
                        {
                          parser;
                          predicate;
                          mounts;
                          slot;
                          start = from;
                          bracketed;
                          target;
                          depth = 0;
                          reversed_ranges = [];
                          covered_ranges = Unindexed;
                        }
                        :: scan.overlays;
                      true)
              | _ ->
                  (match scan.overlays with
                  | overlay :: _ ->
                      collect_overlay_range overlay (Tree_cursor.node cursor)
                        from to_
                  | [] -> ());
                  true)
      in
      if enter && Tree_cursor.first_child cursor then (
        (match scan.overlays with
        | overlay :: _ -> overlay.depth <- overlay.depth + 1
        | [] -> ());
        (match scan.covered with
        | covered :: _ -> covered.depth <- covered.depth + 1
        | [] -> ());
        walk ())
      else next ())
  and next () =
    if Tree_cursor.next_sibling scan.cursor then walk ()
    else if not (Tree_cursor.parent scan.cursor) then true
    else (
      (match scan.overlays with
      | overlay :: rest ->
          overlay.depth <- overlay.depth - 1;
          if overlay.depth = 0 then (
            close_overlay overlay;
            scan.overlays <- rest)
      | [] -> ());
      (match scan.covered with
      | covered :: rest ->
          covered.depth <- covered.depth - 1;
          if covered.depth = 0 then scan.covered <- rest
      | [] -> ());
      next ())
  in
  walk ()

type phase =
  | Base of Partial_parse.t
  | Scanning of scan
  | Parsing of Tree.t * mount_target list * inner_parse list
  | Finished of Tree.t

let fold_scheduled f init scan =
  Queue.fold
    (fun acc slot -> Option.fold ~none:acc ~some:(f acc) !slot)
    init scan.scheduled

let publish tree targets stop =
  let changes =
    List.fold_left
      (fun changes target ->
        match target.mounted with
        | Some mount ->
            (target.node, fun tree -> Tree.with_prop tree Tree.mounted mount)
            :: changes
        | None when target.packed -> (target.node, Fun.id) :: changes
        | None -> changes)
      [] targets
  in
  let result = Tree.rewrite_nodes tree changes in
  match stop with
  | None -> result
  | Some pos -> Tree.with_prop result stopped_inner pos

let parse_mixed nest base input fragments ranges =
  let phase = ref (Base base) and stop = ref None in
  let rec advance () =
    match !phase with
    | Base parse -> (
        match Partial_parse.advance parse with
        | More -> Partial_parse.More
        | Done tree ->
            let from =
              match ranges with (first : Range.t) :: _ -> first.from | [] -> 0
            in
            let scan =
              {
                tree;
                cursor = Tree.cursor_from ~mode:scan_mode tree ~from;
                scheduled = Queue.create ();
                targets = [];
                fragment = fragment_position fragments;
                overlays = [];
                covered = [];
              }
            in
            phase := Scanning scan;
            advance ())
    | Scanning scan ->
        if not (scan_inner nest input ranges !stop scan) then Partial_parse.More
        else
          let pending =
            List.rev
              (fold_scheduled (fun pending inner -> inner :: pending) [] scan)
          in
          Option.iter
            (fun pos ->
              List.iter
                (fun inner -> Partial_parse.stop_at inner.parse pos)
                pending)
            !stop;
          phase := Parsing (scan.tree, scan.targets, pending);
          advance ()
    | Parsing (tree, targets, inner :: pending) ->
        (match Partial_parse.advance inner.parse with
        | More -> ()
        | Done mounted_tree ->
            inner.target.mounted <-
              Some
                {
                  Tree.tree = mounted_tree;
                  overlay = inner.overlay;
                  parser = inner.parser;
                  bracketed = inner.bracketed;
                };
            phase := Parsing (tree, targets, pending));
        Partial_parse.More
    | Parsing (tree, targets, []) ->
        let result = publish tree targets !stop in
        phase := Finished result;
        Partial_parse.Done result
    | Finished result -> Partial_parse.Done result
  in
  let parsed_pos () =
    let inner_progress pos (inner : inner_parse) =
      if inner.from < pos then min pos (Partial_parse.parsed_pos inner.parse)
      else pos
    in
    match !phase with
    | Base _ -> 0
    | Scanning scan ->
        let pos =
          List.fold_left
            (fun pos overlay -> min pos overlay.start)
            (Tree_cursor.from scan.cursor)
            scan.overlays
        in
        fold_scheduled inner_progress pos scan
    | Parsing (_, _, pending) ->
        List.fold_left inner_progress (Input.length input) pending
    | Finished _ -> Input.length input
  in
  let stop_at pos =
    stop := Some pos;
    let stop_inner inner = Partial_parse.stop_at inner.parse pos in
    match !phase with
    | Base parse -> Partial_parse.stop_at parse pos
    | Scanning scan -> fold_scheduled (fun () -> stop_inner) () scan
    | Parsing (_, _, pending) -> List.iter stop_inner pending
    | Finished _ -> ()
  in
  Partial_parse.create ~advance ~parsed_pos ~stop_at
