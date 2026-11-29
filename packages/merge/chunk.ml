(* Ported from @codemirror/merge src/chunk.ts at d206cc871bf9.
   Copyright (C) 2018-2022 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   Released under the MIT license. *)

type t = {
  changes : Diff.change list;
  from_a : int;
  to_a : int;
  from_b : int;
  to_b : int;
  precise : bool;
}

let end_a chunk = max chunk.from_a (chunk.to_a - 1)
let end_b chunk = max chunk.from_b (chunk.to_b - 1)

type changed_range = {
  from_old : int;
  to_old : int;
  from_new : int;
  to_new : int;
}

type change_desc = {
  old_length : int;
  iter_changed_ranges : (changed_range -> unit) -> unit;
}

let change_desc ~old_length ~iter_changed_ranges =
  { old_length; iter_changed_ranges }

module type Text = sig
  type t

  val length : t -> int
  val line_at : t -> int -> int * int
  val slice : t -> from:int -> to_:int -> Utf16.t
end

type side = A | B
type boundary = Start | End

type update_range = {
  start_a : int;
  end_a : int;
  start_b : int;
  end_b : int;
  delta_a : int;
  delta_b : int;
}

let offset chunk offset_a offset_b =
  if offset_a = 0 && offset_b = 0 then chunk
  else
    {
      chunk with
      from_a = chunk.from_a + offset_a;
      to_a = chunk.to_a + offset_a;
      from_b = chunk.from_b + offset_b;
      to_b = chunk.to_b + offset_b;
    }

let update_margin = 1000

(* Separate re-diff windows can yield chunks that cover the same line.
   Follow CodeMirror's midpoint search to choose the same chunk on overlap. *)
let find_position chunks side boundary pos =
  let rec search low high =
    if low = high then
      let last_a, last_b =
        if low = 0 then (0, 0)
        else
          let previous = chunks.(low - 1) in
          (previous.to_a, previous.to_b)
      in
      let delta = pos - match side with A -> last_a | B -> last_b in
      (last_a + delta, last_b + delta)
    else
      let mid = low + ((high - low) / 2) in
      let chunk = chunks.(mid) in
      let from, to_ =
        match side with
        | A -> (chunk.from_a, chunk.to_a)
        | B -> (chunk.from_b, chunk.to_b)
      in
      if pos < from then search low mid
      else if pos >= to_ then search (mid + 1) high
      else
        match boundary with
        | Start -> (chunk.from_a, chunk.from_b)
        | End -> (chunk.to_a, chunk.to_b)
  in
  search 0 (Array.length chunks)

let find_update_ranges chunks changes side other_length =
  (* Empty edits and full-window updates need no position lookup. *)
  let index = lazy (Array.of_list chunks) in
  let find boundary pos = find_position (Lazy.force index) side boundary pos in
  let old_length = changes.old_length in
  let length_a, length_b =
    match side with
    | A -> (old_length, other_length)
    | B -> (other_length, old_length)
  in
  let ranges = ref [] in
  changes.iter_changed_ranges (fun change ->
      let start_a, start_b =
        if change.from_old > update_margin then
          find Start (change.from_old - update_margin)
        else (0, 0)
      in
      let end_a, end_b =
        if change.to_old < old_length - update_margin then
          find End (change.to_old + update_margin)
        else (length_a, length_b)
      in
      let delta =
        change.to_new - change.from_new - (change.to_old - change.from_old)
      in
      let delta_a, delta_b =
        match side with A -> (delta, 0) | B -> (0, delta)
      in
      let range = { start_a; end_a; start_b; end_b; delta_a; delta_b } in
      ranges :=
        match !ranges with
        | last :: rest when last.end_a >= start_a ->
            {
              range with
              start_a = last.start_a;
              start_b = last.start_b;
              delta_a = last.delta_a + delta_a;
              delta_b = last.delta_b + delta_b;
            }
            :: rest
        | rest -> range :: rest);
  List.rev !ranges

module Make (Text : Text) = struct
  let slice doc ~from ~to_ =
    let length = Text.length doc in
    let from = max 0 (min length from) in
    Text.slice doc ~from ~to_:(max from (min length to_))

  let from_line a b from_a from_b =
    let start_a, end_a = Text.line_at a from_a in
    let start_b, end_b = Text.line_at b from_b in
    if
      from_a = end_a && from_b = end_b
      && from_a < Text.length a
      && from_b < Text.length b
    then (from_a + 1, from_b + 1)
    else (start_a, start_b)

  let to_line a b to_a to_b =
    let start_a, end_a = Text.line_at a to_a in
    let start_b, end_b = Text.line_at b to_b in
    if to_a = start_a && to_b = start_b then (to_a, to_b)
    else (end_a + 1, end_b + 1)

  let to_chunks a b offset_a offset_b (result : Diff.result) =
    let change_start (change : Diff.change) =
      from_line a b (change.from_a + offset_a) (change.from_b + offset_b)
    in
    let change_end (change : Diff.change) =
      to_line a b (change.to_a + offset_a) (change.to_b + offset_b)
    in
    let rec extend from_a from_b to_a to_b changes_rev = function
      | next :: rest ->
          let next_a, next_b = change_start next in
          if next_a > to_a + 1 && next_b > to_b + 1 then
            (to_a, to_b, changes_rev, next :: rest)
          else
            let new_to_a, new_to_b = change_end next in
            let relative =
              Diff.offset ~offset_b:(offset_b - from_b) next (offset_a - from_a)
            in
            extend from_a from_b new_to_a new_to_b (relative :: changes_rev)
              rest
      | [] -> (to_a, to_b, changes_rev, [])
    in
    let rec collect chunks_rev = function
      | [] -> List.rev chunks_rev
      | first :: rest ->
          let from_a, from_b = change_start first in
          let to_a, to_b = change_end first in
          let relative =
            Diff.offset ~offset_b:(offset_b - from_b) first (offset_a - from_a)
          in
          let to_a, to_b, changes_rev, rest =
            extend from_a from_b to_a to_b [ relative ] rest
          in
          let chunk =
            {
              changes = List.rev changes_rev;
              from_a;
              to_a = max from_a to_a;
              from_b;
              to_b = max from_b to_b;
              precise = result.precise;
            }
          in
          collect (chunk :: chunks_rev) rest
    in
    collect [] result.changes

  let build ?config a b =
    let result =
      Diff.presentable_diff ?config
        (Text.slice a ~from:0 ~to_:(Text.length a))
        (Text.slice b ~from:0 ~to_:(Text.length b))
    in
    to_chunks a b 0 0 result

  let update_chunks ?config chunks ranges a b =
    let rec copy_before offset_a offset_b from_a from_b acc = function
      | chunk :: rest
        when chunk.to_a + offset_a <= from_a && chunk.to_b + offset_b <= from_b
        ->
          copy_before offset_a offset_b from_a from_b
            (offset chunk offset_a offset_b :: acc)
            rest
      | remaining -> (acc, remaining)
    in
    let rec skip_through offset_a offset_b to_a to_b = function
      | chunk :: rest
        when chunk.from_a + offset_a <= to_a || chunk.from_b + offset_b <= to_b
        ->
          skip_through offset_a offset_b to_a to_b rest
      | remaining -> remaining
    in
    let rec update offset_a offset_b acc chunks = function
      | [] when offset_a = 0 && offset_b = 0 -> List.rev_append acc chunks
      | [] ->
          List.rev
            (List.fold_left
               (fun acc chunk -> offset chunk offset_a offset_b :: acc)
               acc chunks)
      | range :: rest ->
          let from_a = range.start_a + offset_a in
          let from_b = range.start_b + offset_b in
          let acc, chunks =
            copy_before offset_a offset_b from_a from_b acc chunks
          in
          let offset_a = offset_a + range.delta_a in
          let offset_b = offset_b + range.delta_b in
          let to_a = range.end_a + offset_a in
          let to_b = range.end_b + offset_b in
          let result =
            Diff.presentable_diff ?config
              (slice a ~from:from_a ~to_:to_a)
              (slice b ~from:from_b ~to_:to_b)
          in
          let acc = List.rev_append (to_chunks a b from_a from_b result) acc in
          let chunks = skip_through offset_a offset_b to_a to_b chunks in
          update offset_a offset_b acc chunks rest
    in
    match ranges with [] -> chunks | _ -> update 0 0 [] chunks ranges

  let update_a ?config chunks ~a ~b ~changes =
    let ranges = find_update_ranges chunks changes A (Text.length b) in
    update_chunks ?config chunks ranges a b

  let update_b ?config chunks ~a ~b ~changes =
    let ranges = find_update_ranges chunks changes B (Text.length a) in
    update_chunks ?config chunks ranges a b
end

module State = Codemirror_ml_state

module State_chunks = Make (struct
  type t = State.Text.t

  let length = State.Text.length
  let line_at doc pos =
    let bounds = State.Text.line_bounds_at doc pos in
    (bounds.from, bounds.to_)
  let slice doc ~from ~to_ = State.Text.slice_string doc ~from ~to_ ()
end)

let state_changes changes =
  change_desc ~old_length:(State.Change_desc.length changes)
    ~iter_changed_ranges:(fun visit ->
      State.Change_desc.iter_changed_ranges changes
        (fun from_old to_old from_new to_new ->
          visit { from_old; to_old; from_new; to_new }))

let build = State_chunks.build

let update_a ?config chunks ~a ~b ~changes =
  State_chunks.update_a ?config chunks ~a ~b ~changes:(state_changes changes)

let update_b ?config chunks ~a ~b ~changes =
  State_chunks.update_b ?config chunks ~a ~b ~changes:(state_changes changes)
