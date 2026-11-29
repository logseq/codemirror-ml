(* Ported from Lezer common's parse.ts (MIT).
   Copyright (C) 2018 by Marijn Haverbeke and others. *)

type changed_range = { from_a : int; to_a : int; from_b : int; to_b : int }

type t = {
  from : int;
  to_ : int;
  tree : Tree.t;
  offset : int;
  open_start : bool;
  open_end : bool;
}

let create ?(open_start = false) ?(open_end = false) ~from ~to_ ~offset tree =
  { from; to_; tree; offset; open_start; open_end }

let add_tree ?(fragments = []) ?(partial = false) tree =
  let length = Tree.length tree in
  create ~open_end:partial ~from:0 ~to_:length ~offset:0 tree
  :: List.filter (fun fragment -> fragment.to_ > length) fragments

let apply_changes ?(min_gap = 128) fragments changes =
  let rec scan_gap ~pos ~next_pos ~offset ~open_start ~open_end fragments acc =
    match fragments with
    | fragment :: rest when fragment.from < next_pos ->
        let acc =
          if pos >= fragment.from || next_pos <= fragment.to_ || offset <> 0
          then
            let from = max fragment.from pos - offset in
            let to_ = min fragment.to_ next_pos - offset in
            if from >= to_ then acc
            else
              {
                from;
                to_;
                tree = fragment.tree;
                offset = fragment.offset + offset;
                open_start = fragment.open_start || open_start;
                open_end = fragment.open_end || open_end;
              }
              :: acc
          else fragment :: acc
        in
        if fragment.to_ > next_pos then (fragments, acc)
        else scan_gap ~pos ~next_pos ~offset ~open_start ~open_end rest acc
    | _ -> (fragments, acc)
  in
  let rec apply ~pos ~offset ~open_start fragments changes acc =
    let next_pos, open_end =
      match changes with
      | change :: _ -> (change.from_a, true)
      (* This is the final-gap boundary used by upstream. *)
      | [] -> (1_000_000_000, false)
    in
    let fragments, acc =
      if next_pos - pos >= min_gap then
        scan_gap ~pos ~next_pos ~offset ~open_start ~open_end fragments acc
      else (fragments, acc)
    in
    match changes with
    | [] -> List.rev acc
    | change :: rest ->
        apply ~pos:change.to_a
          ~offset:(change.to_a - change.to_b)
          ~open_start:true fragments rest acc
  in
  match changes with
  | [] -> fragments
  | _ -> apply ~pos:0 ~offset:0 ~open_start:false fragments changes []
