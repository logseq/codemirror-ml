(* Ported from @lezer/markdown 1.8.2, src/markdown.ts (MIT). *)
open Lezer_common

type t =
  | Syntax of { id : int; from : int; to_ : int; children : t list }
  | Reused of Tree.t * int

let make ?(children = []) id from to_ = Syntax { id; from; to_; children }
let of_tree tree from = Reused (tree, from)
let is_tree = function Reused _ -> true | Syntax _ -> false

let type_id = function
  | Syntax e -> e.id
  | Reused (tree, _) -> Node_type.id (Tree.node_type tree)

let from = function Syntax e -> e.from | Reused (_, from) -> from

let to_ = function
  | Syntax e -> e.to_
  | Reused (tree, from) -> from + Tree.length tree

let children = function Syntax e -> e.children | Reused _ -> []

let to_tree node_set = function
  | Reused (tree, _) -> tree
  | Syntax { id; from; to_; children = [] } ->
      Tree.make (Node_set.get node_set id) [||] ~length:(to_ - from)
  | Syntax e ->
      let size = ref 0 and buffer = ref [] in
      let reused_count = ref 0 and reused = ref [] in
      let push id from to_ length =
        buffer := length :: (to_ - e.from) :: (from - e.from) :: id :: !buffer;
        size := !size + 4
      in
      let rec write = function
        | Reused (tree, from) ->
            push !reused_count from (from + Tree.length tree) (-1);
            incr reused_count;
            reused := tree :: !reused
        | Syntax child ->
            let start = !size in
            List.iter write child.children;
            push child.id child.from child.to_ (!size - start + 4)
      in
      List.iter write e.children;
      Tree_build.build ~node_set ~top_id:e.id ~length:(e.to_ - e.from)
        ~reused:(Array.of_list (List.rev !reused))
        (Flat (Array.of_list (List.rev !buffer)))

let rec inject_marks elements marks =
  let rec merge result elements = function
    | [] -> List.rev_append result elements
    | mark :: rest -> (
        match elements with
        | elt :: tail when to_ elt < to_ mark ->
            merge (elt :: result) tail (mark :: rest)
        | elt :: tail when from elt < from mark ->
            let elt =
              match elt with
              | Syntax e ->
                  Syntax { e with children = inject_marks e.children [ mark ] }
              | Reused _ -> elt
            in
            merge result (elt :: tail) rest
        | _ -> merge (mark :: result) elements rest)
  in
  match (marks, elements) with
  | [], _ -> elements
  | _, [] -> marks
  | _ -> merge [] elements marks
