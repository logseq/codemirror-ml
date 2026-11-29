(* Ported from @lezer/lr 1.4.13, parse.ts. See LICENSE. *)
open Lezer_common

let cut_at tree pos side =
  let mode = Tree.mode ~include_anonymous:true () in
  let cursor = Tree.cursor_at ~mode tree pos in
  let left = side < 0 in
  let child =
    if left then Tree_cursor.child_before else Tree_cursor.child_after
  in
  let sibling =
    if left then Tree_cursor.prev_sibling else Tree_cursor.next_sibling
  in
  let rec descend () = if child cursor pos then descend () else ascend ()
  and ascend () =
    let from = Tree_cursor.from cursor and to_ = Tree_cursor.to_ cursor in
    if
      (if left then to_ < pos else from > pos)
      && not (Node_type.is_error (Tree_cursor.node_type cursor))
    then
      if left then max 0 (min (to_ - 1) (pos - Constants.lookahead_margin))
      else
        min (Tree.length tree)
          (max (from + 1) (pos + Constants.lookahead_margin))
    else if sibling cursor then descend ()
    else if Tree_cursor.parent cursor then ascend ()
    else if left then 0
    else Tree.length tree
  in
  descend ()

type frame = { tree : Tree.t; start : int; mutable index : int }

type t = {
  mutable remaining : Fragment.t list;
  min_repeat : int;
  mutable fragment : Fragment.t option;
  mutable safe_from : int;
  mutable safe_to : int;
  mutable path : frame list;
  mutable next_start : int;
  mutable last_repeat : (int * Tree.t) option;
}

let next_fragment t =
  match t.remaining with
  | [] ->
      t.fragment <- None;
      t.path <- [];
      t.next_start <- max_int
  | fr :: remaining ->
      t.remaining <- remaining;
      t.fragment <- Some fr;
      t.safe_from <-
        (if fr.open_start then
           cut_at fr.tree (fr.from + fr.offset) 1 - fr.offset
         else fr.from);
      t.safe_to <-
        (if fr.open_end then
           cut_at fr.tree (fr.to_ + fr.offset) (-1) - fr.offset
         else fr.to_);
      t.path <- [ { tree = fr.tree; start = -fr.offset; index = 0 } ];
      t.next_start <- t.safe_from

let create fragments ~min_repeat =
  let t =
    {
      remaining = fragments;
      min_repeat;
      fragment = None;
      safe_from = -1;
      safe_to = -1;
      path = [];
      next_start = -1;
      last_repeat = None;
    }
  in
  next_fragment t;
  t

let last_repeat t = t.last_repeat

let node_at t pos =
  let rec scan fr =
    match t.path with
    | [] ->
        next_fragment t;
        None
    | _ when pos < t.safe_from -> None
    | frame :: rest -> (
        if frame.index = Tree.child_count frame.tree then (
          t.path <- rest;
          scan fr)
        else
          let offset, child = Tree.child frame.tree frame.index in
          let start = frame.start + offset in
          if start > pos then (
            t.next_start <- start;
            None)
          else
            match child with
            | Tree.Buffer buffer ->
                frame.index <- frame.index + 1;
                t.next_start <- start + Tree_buffer.length buffer;
                scan fr
            | Tree.Node tree ->
                let stop = start + Tree.length tree in
                let store_repeat =
                  Node_type.id (Tree.node_type tree) >= t.min_repeat
                  &&
                  match t.last_repeat with
                  | None -> start > -1
                  | Some (last, _) -> start > last
                in
                let safe =
                  (start = pos || store_repeat)
                  && start >= t.safe_from && stop <= t.safe_to
                  &&
                  match Tree.prop tree Node_prop.look_ahead with
                  | None | Some 0 -> true
                  | Some lookahead -> stop + lookahead < fr.Fragment.to_
                in
                if safe && store_repeat then t.last_repeat <- Some (start, tree);
                if safe && start = pos then Some tree
                else (
                  frame.index <- frame.index + 1;
                  if stop >= max t.safe_from pos then
                    t.path <- { tree; start; index = 0 } :: t.path;
                  scan fr))
  in
  let rec find () =
    match t.fragment with
    | None -> None
    | Some fr ->
        if t.safe_to <= pos then (
          next_fragment t;
          find ())
        else scan fr
  in
  if pos < t.next_start then None else find ()
