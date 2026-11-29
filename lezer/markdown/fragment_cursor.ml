(* Ported from @lezer/markdown 1.8.2, src/markdown.ts (MIT). *)
open Lezer_common
module Id = Node_ids

type active = {
  fragment : Fragment.t;
  mutable cutoff : int option;
  mutable cursor : Tree_cursor.t option;
}

type t = {
  input : Input.t;
  mutable active : active option;
  mutable pending : Fragment.t list;
}

let next_fragment t =
  match t.pending with
  | [] -> t.active <- None
  | fragment :: rest ->
      t.pending <- rest;
      t.active <- Some { fragment; cutoff = None; cursor = None }

let create fragments input =
  let t = { input; active = None; pending = fragments } in
  next_fragment t;
  t

let whitespace = function 9 | 10 | 13 | 32 -> true | _ -> false

let find_blank_line input from to_ =
  let rec read through in_blank =
    if through <= from then from
    else
      let start = max from (through - 256) in
      let chunk = Input.read input ~from:start ~to_:through in
      let rec scan i in_blank =
        if i < 0 then read start in_blank
        else
          let ch = Input.Text.get chunk i in
          if ch = 10 && in_blank then start + i
          else scan (i - 1) (ch = 10 || (in_blank && (whitespace ch || ch = 62)))
      in
      scan (Input.Text.length chunk - 1) in_blank
  in
  read to_ false

let rec seek_fragment t pos =
  match t.active with
  | Some active when active.fragment.to_ <= pos ->
      next_fragment t;
      seek_fragment t pos
  | active -> active

let fragment_cursor active =
  match active.cursor with
  | Some c -> c
  | None ->
      let mode = Tree.mode ~include_anonymous:true ~ignore_mounts:true () in
      let c = Tree.cursor ~mode active.fragment.tree in
      ignore (Tree_cursor.first_child c);
      active.cursor <- Some c;
      c

let absolute_cutoff t active =
  match active.cutoff with
  | Some limit -> limit
  | None ->
      let frag = active.fragment in
      let limit =
        if frag.open_end then find_blank_line t.input frag.from frag.to_ - 1
        else frag.to_
      in
      active.cutoff <- Some limit;
      limit

let move_to c pos =
  let rec descend () =
    Tree_cursor.from c >= pos || (Tree_cursor.child_after c pos && descend ())
  in
  let rec ascend () =
    if Tree_cursor.to_ c > pos then descend ()
    else Tree_cursor.parent c && ascend ()
  in
  ascend ()

let rec first_hash tree =
  if Node_type.is_anonymous (Tree.node_type tree) && Tree.child_count tree > 0
  then
    match Tree.child tree 0 with
    | _, Tree.Node child -> first_hash child
    | _, Tree.Buffer _ -> Tree.prop tree Node_prop.context_hash
  else Tree.prop tree Node_prop.context_hash

let may_end_after id =
  id <> Id.code_block && id <> Id.list_item && id <> Id.ordered_list
  && id <> Id.bullet_list

let is_block nt = Node_type.matches nt (Name "Block")

let rec can_stop_after_last_child tree =
  let nt = Tree.node_type tree in
  if Node_type.is_anonymous nt then
    let count = Tree.child_count tree in
    count > 0
    &&
    match Tree.child tree (count - 1) with
    | _, Tree.Node last -> can_stop_after_last_child last
    | _, Tree.Buffer _ -> false
  else is_block nt && may_end_after (Node_type.id nt)

let rec advance_sibling c =
  Tree_cursor.next_sibling c
  || Tree_cursor.parent c
     && Node_type.is_anonymous (Tree_cursor.node_type c)
     && advance_sibling c

let take t ~pos ~line_start ~limit ~context_hash ~max_anonymous_size =
  match seek_fragment t pos with
  | None -> None
  | Some active ->
      let frag = active.fragment in
      if frag.from > if pos = 0 then 0 else pos - 1 then None
      else
        let c = fragment_cursor active in
        let limit = min limit (absolute_cutoff t active) in
        if
          (not (move_to c (pos + frag.offset)))
          || frag.from > line_start
          || Option.bind (Tree_cursor.tree c) first_hash <> Some context_hash
        then None
        else
          let rec scan nodes accepted previous =
            let nt = Tree_cursor.node_type c in
            let anonymous = Node_type.is_anonymous nt in
            let from = Tree_cursor.from c - frag.offset in
            let to_ = Tree_cursor.to_ c - frag.offset in
            match Tree_cursor.tree c with
            | Some tree ->
                if
                  to_ > limit
                  || anonymous
                     && (to_ - from > max_anonymous_size
                        || not (can_stop_after_last_child tree))
                then
                  if anonymous && Tree_cursor.first_child c then
                    scan nodes accepted previous
                  else accepted
                else
                  let nodes = (from, tree) :: nodes in
                  let accepted, previous =
                    if anonymous || is_block nt then
                      let id = Node_type.id nt in
                      if anonymous || may_end_after id then
                        let here = (nodes, to_) in
                        (here, here)
                      else if id = Id.list_item then (previous, (nodes, to_))
                      else (previous, previous)
                    else (accepted, previous)
                  in
                  if advance_sibling c then scan nodes accepted previous
                  else accepted
            | None -> accepted
          in
          let empty = ([], line_start) in
          let nodes, stop = scan [] empty empty in
          if stop = line_start then None else Some (List.rev nodes, stop)
