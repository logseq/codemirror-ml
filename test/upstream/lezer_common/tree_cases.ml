(* Ported from @lezer/common 1.5.7, test/test-tree.ts.
   Upstream commit 885cff0d1b1623eb4c684ae2dda0e14624cb4543. *)

open Lezer_common
module Cursor = Tree_cursor
module Node = Syntax_node

let check message condition = if not condition then failwith message

let equal_int expected actual =
  if actual <> expected then
    failwith (Printf.sprintf "expected %d, got %d" expected actual)

let equal_string expected actual =
  if actual <> expected then
    failwith (Printf.sprintf "expected %S, got %S" expected actual)

let require_some description = function
  | Some value -> value
  | None -> failwith ("expected " ^ description)

let node_name node = Node_type.name (Node.node_type node)
let cursor_name cursor = Node_type.name (Cursor.node_type cursor)
let parent node = require_some "a parent" (Node.parent node)
let first_child node = require_some "a first child" (Node.first_child node)
let last_child node = require_some "a last child" (Node.last_child node)

let types =
  Array.mapi
    (fun id name ->
      let props =
        match name with
        | "a" | "b" | "c" ->
            [ Node_type.Binding (Node_prop.bind Node_prop.group [ "atom" ]) ]
        | _ -> []
      in
      Node_type.define ~name ~props id)
    [| "T"; "a"; "b"; "c"; "Pa"; "Br" |]

let id name =
  let node_type =
    require_some name
      (Array.find_opt (fun kind -> Node_type.name kind = name) types)
  in
  Node_type.id node_type

let repeat_id = Array.length types

let node_set =
  Node_set.create (Array.append types [| Node_type.define repeat_id |])

type postfix_buffer = { mutable reversed_words : int list; mutable size : int }

let postfix_buffer () = { reversed_words = []; size = 0 }

let append_record buffer id start stop size =
  buffer.reversed_words <- size :: stop :: start :: id :: buffer.reversed_words;
  buffer.size <- buffer.size + 4

let to_words buffer = Array.of_list (List.rev buffer.reversed_words)

let mk spec =
  let starts = Stack.create () and buffer = postfix_buffer () in
  String.iteri
    (fun pos ->
      (* The upstream fixture's regexp consumes exactly one letter at a time. *)
      function
      | ('a' | 'b' | 'c') as letter ->
          append_record buffer (id (String.make 1 letter)) pos (pos + 1) 4
      | '(' | '[' -> Stack.push (buffer.size, pos) starts
      | (')' | ']') as close ->
          let start_off, start = Stack.pop starts in
          let name = if close = ')' then "Pa" else "Br" in
          append_record buffer (id name) start (pos + 1)
            (buffer.size + 4 - start_off)
      | _ -> invalid_arg "unexpected tree fixture character")
    spec;
  Tree_build.build ~node_set ~top_id:0 ~max_buffer_length:10
    ~min_repeat_type:repeat_id
    (Flat (to_words buffer))

let recur_tree =
  lazy
    (let rec build = function
       | 0 -> String.init 20 (fun i -> "abc".[i mod 3])
       | depth ->
           let inner = build (depth - 1) in
           "(" ^ inner ^ ")[" ^ inner ^ "]"
     in
     mk (build 6))

let simple_tree = lazy (mk "aaaa(bbb[ccc][aaa][()])")
let recur () = Lazy.force recur_tree
let simple () = Lazy.force simple_tree

let anon_tree =
  let a = Tree.make (Node_set.get node_set 1) [||] ~length:1 in
  let b = Tree.make (Node_set.get node_set 2) [||] ~length:1 in
  let anonymous =
    Tree.make Node_type.none [| (0, Tree.Node a); (1, Tree.Node b) |] ~length:2
  in
  Tree.make (Node_set.get node_set 0) [| (0, Tree.Node anonymous) |] ~length:2

let can_resolve_at_the_top_level () =
  let node = Tree.resolve ~side:Tree.Left (simple ()) 2 in
  equal_int 1 (Node.from node);
  equal_int 2 (Node.to_ node);
  equal_string "a" (node_name node);
  let enclosing = parent node in
  equal_string "T" (node_name enclosing);
  check "top node has no parent" (Option.is_none (Node.parent enclosing));
  let node = Tree.resolve ~side:Tree.Right (simple ()) 2 in
  equal_int 2 (Node.from node);
  equal_int 3 (Node.to_ node);
  let node = Tree.resolve (simple ()) 2 in
  equal_string "T" (node_name node);
  equal_int 0 (Node.from node);
  equal_int 23 (Node.to_ node)

let can_resolve_deeper () =
  let node = Tree.resolve ~side:Tree.Right (simple ()) 10 in
  equal_string "c" (node_name node);
  equal_int 10 (Node.from node);
  equal_string "Br" (node_name (parent node));
  equal_string "Pa" (node_name (parent (parent node)));
  equal_string "T" (node_name (parent (parent (parent node))))

let can_resolve_in_a_large_tree () =
  let rec depth count node =
    match Node.parent node with
    | None -> count
    | Some enclosing -> depth (count + 1) enclosing
  in
  equal_int 8 (depth 1 (Tree.resolve ~side:Tree.Right (recur ()) 10))

let caches_resolved_parents () =
  let a = Tree.resolve ~side:Tree.Right (recur ()) 3 in
  let b = Tree.resolve ~side:Tree.Right (recur ()) 3 in
  check "repeated resolution reuses the syntax node" (a == b)

let named name = Node_type.Name name
let flat nodes = String.concat "," (List.map node_name nodes)

let can_get_children_by_group () =
  let node = Tree.top_node (mk "aa(bb)[aabbcc]") in
  equal_string "a,a" (flat (Node.get_children node (named "atom")));
  equal_string "" (flat (Node.get_children (first_child node) (named "atom")));
  equal_string "a,a,b,b,c,c"
    (flat (Node.get_children (last_child node) (named "atom")))

let can_get_single_children () =
  let node = Tree.top_node (mk "abc()") in
  check "there is no bracket child"
    (Option.is_none (Node.get_child node (named "Br")));
  equal_string "Pa"
    (node_name (require_some "Pa" (Node.get_child node (named "Pa"))))

let can_get_children_between_others () =
  let node = Tree.top_node (mk "aa(bb)[aabbcc]") in
  let a = named "a" and b = named "b" and c = named "c" in
  let atom = named "atom" and pa = named "Pa" in
  check "Pa occurs between atom and Br"
    (Option.is_some (Node.get_child ~before:atom ~after:(named "Br") node pa));
  check "Pa does not occur between two atom children"
    (Option.is_none (Node.get_child ~before:atom ~after:atom node pa));
  let last = last_child node in
  equal_string "b,b" (flat (Node.get_children ~before:a ~after:c last b));
  equal_string "a,a" (flat (Node.get_children ~after:c last a));
  equal_string "c,c" (flat (Node.get_children ~before:b last c));
  equal_string "" (flat (Node.get_children ~before:c last b))

let syntax_node_skips_anonymous_nodes () =
  equal_string "T(a,b)" (Tree.to_string anon_tree);
  equal_string "T" (node_name (Tree.resolve anon_tree 1));
  let top = Tree.top_node anon_tree in
  equal_string "b" (node_name (last_child top));
  equal_string "a" (node_name (first_child top));
  equal_string "b"
    (node_name (require_some "a child after 1" (Node.child_after top 1)))

let allows_access_to_the_underlying_tree () =
  let rec sibling_named name node =
    if node_name node = name then node
    else
      sibling_named name
        (require_some "a next sibling" (Node.next_sibling node))
  in
  let tree = mk "aaa[bbbbb(bb)bbbbbbb]aaa" in
  let bracket = sibling_named "Br" (first_child (Tree.top_node tree)) in
  let bracket_tree = require_some "a tree for Br" (Node.tree bracket) in
  equal_string "Br" (Node_type.name (Tree.node_type bracket_tree));
  let paren = sibling_named "Pa" (first_child bracket) in
  check "the buffered Pa has no underlying tree"
    (Option.is_none (Node.tree paren));
  equal_string "Pa(b,b)" (Tree.to_string (Node.to_tree paren));
  let child = first_child paren in
  equal_string "b" (node_name child);
  equal_string "b" (Tree.to_string (Node.to_tree child));
  equal_int 0 (Tree.child_count (Node.to_tree child))

let simple_count =
  [ ("a", 7); ("b", 3); ("c", 3); ("Br", 3); ("Pa", 2); ("T", 1) ]

let increment counts name =
  let count = Option.value ~default:0 (Hashtbl.find_opt counts name) in
  Hashtbl.replace counts name (count + 1)

let check_count counts =
  List.iter
    (fun (name, expected) ->
      equal_int expected
        (require_some ("a count for " ^ name) (Hashtbl.find_opt counts name)))
    simple_count

let walk step cursor visit =
  let rec loop () =
    visit cursor;
    if step cursor then loop ()
  in
  loop ()

let iterates_over_all_nodes () =
  let counts = Hashtbl.create 6 and pos = ref 0 in
  walk
    (fun cursor -> Cursor.next cursor)
    (Tree.cursor (simple ()))
    (fun cursor ->
      let from = Cursor.from cursor in
      check "cursor start positions are nondecreasing" (from >= !pos);
      pos := from;
      increment counts (cursor_name cursor));
  check_count counts

let iterates_over_all_nodes_in_reverse () =
  let counts = Hashtbl.create 6 and pos = ref 100 in
  walk
    (fun cursor -> Cursor.prev cursor)
    (Tree.cursor (simple ()))
    (fun cursor ->
      let to_ = Cursor.to_ cursor in
      check "cursor end positions are nonincreasing" (to_ <= !pos);
      pos := to_;
      increment counts (cursor_name cursor));
  check_count counts

let works_with_internal_iteration () =
  let opens = Hashtbl.create 6 and closes = Hashtbl.create 6 in
  Tree.iterate
    ~enter:(fun cursor ->
      increment opens (cursor_name cursor);
      true)
    ~leave:(fun cursor -> increment closes (cursor_name cursor))
    (simple ());
  check_count opens;
  check_count closes

let handles_iterating_out_of_bounds () =
  let hits = ref 0 in
  Tree.iterate ~from:0 ~to_:200
    ~enter:(fun _ ->
      incr hits;
      true)
    ~leave:(fun _ -> incr hits)
    Tree.empty;
  equal_int 0 !hits

let internal_iteration_can_be_limited_to_a_range () =
  let seen = ref [] in
  Tree.iterate ~from:3 ~to_:14
    ~enter:(fun cursor ->
      let name = cursor_name cursor in
      seen := name :: !seen;
      name <> "Br")
    (simple ());
  equal_string "T,a,a,Pa,b,b,b,Br,Br" (String.concat "," (List.rev !seen))

let can_leave_nodes () =
  let cursor = Tree.cursor (simple ()) in
  check "cannot leave the top node" (not (Cursor.parent cursor));
  ignore (Cursor.next cursor);
  ignore (Cursor.next cursor);
  equal_int 1 (Cursor.from cursor);
  check "can move to the parent" (Cursor.parent cursor);
  equal_int 0 (Cursor.from cursor);
  for _ = 1 to 6 do
    ignore (Cursor.next cursor)
  done;
  equal_int 5 (Cursor.from cursor);
  check "can move to the enclosing Pa" (Cursor.parent cursor);
  equal_int 4 (Cursor.from cursor);
  check "can move to the top node" (Cursor.parent cursor);
  equal_int 0 (Cursor.from cursor);
  check "cannot leave the top node" (not (Cursor.parent cursor))

let can_move_to_a_given_position () =
  let tree = recur () in
  let start = Tree.length tree lsr 1 in
  let cursor = Tree.cursor_at ~side:Tree.Right tree start in
  walk
    (fun cursor -> Cursor.next cursor)
    cursor
    (fun cursor ->
      check "cursor does not precede its starting position"
        (Cursor.from cursor >= start))

let can_move_into_a_parent_node () =
  let cursor = Tree.cursor_at (simple ()) 10 in
  Cursor.move_to cursor 2;
  equal_string "T" (cursor_name cursor)

let can_move_to_a_specific_sibling () =
  let cursor = Tree.cursor (simple ()) in
  check "found a child after 2" (Cursor.child_after cursor 2);
  equal_int 3 (Cursor.to_ cursor);
  ignore (Cursor.parent cursor);
  check "found a child before 5" (Cursor.child_before cursor 5);
  equal_int 4 (Cursor.from cursor);
  check "found a child after 11" (Cursor.child_after cursor 11);
  equal_int 8 (Cursor.from cursor);
  check "found a child before 10" (Cursor.child_before cursor 10);
  equal_int 9 (Cursor.from cursor);
  check "no child before 0"
    (not (Cursor.child_before (Tree.cursor (simple ())) 0));
  check "no child after 100"
    (not (Cursor.child_after (Tree.cursor (simple ())) 100))

let check_bracket_ancestry node =
  equal_string "Br" (node_name node);
  equal_int 8 (Node.from node);
  let pa = parent node in
  equal_string "Pa" (node_name pa);
  equal_int 4 (Node.from pa);
  let top = parent pa in
  equal_string "T" (node_name top);
  equal_int 0 (Node.from top);
  check "top node has no parent" (Option.is_none (Node.parent top))

let can_produce_nodes () =
  check_bracket_ancestry
    (Cursor.node (Tree.cursor_at ~side:Tree.Right (simple ()) 8))

let can_produce_node_from_cursors_created_from_nodes () =
  let pa = last_child (Tree.top_node (simple ())) in
  let bracket = require_some "a child after 8" (Node.child_after pa 8) in
  let child = require_some "a child after 10" (Node.child_after bracket 10) in
  let cursor = Node.cursor child in
  equal_string "c" (cursor_name cursor);
  equal_int 10 (Cursor.from cursor);
  check "can move to the enclosing Br" (Cursor.parent cursor);
  check_bracket_ancestry (Cursor.node cursor)

let reuses_nodes_in_buffers () =
  let cursor = Tree.cursor_at ~side:Tree.Right (simple ()) 10 in
  let node = Cursor.node cursor in
  equal_string "c" (node_name node);
  equal_int 10 (Node.from node);
  check "repeated reads reuse the syntax node" (Cursor.node cursor == node);
  ignore (Cursor.next_sibling cursor);
  let sibling_parent = parent (Cursor.node cursor) in
  let node_parent = parent node in
  check "siblings share the same parent object" (sibling_parent == node_parent);
  ignore (Cursor.parent cursor);
  check "moving to the parent reuses the parent object"
    (Cursor.node cursor == node_parent)

let cursor_skips_anonymous_nodes () =
  let cursor = Tree.cursor anon_tree in
  Cursor.move_to cursor 1;
  equal_string "T" (cursor_name cursor);
  ignore (Cursor.first_child cursor);
  equal_string "a" (cursor_name cursor);
  ignore (Cursor.next_sibling cursor);
  equal_string "b" (cursor_name cursor);
  check "no node after b" (not (Cursor.next cursor))

let stops_at_anonymous_nodes_when_configured_as_full () =
  let mode = Tree.mode ~include_anonymous:true () in
  let cursor = Tree.cursor ~mode anon_tree in
  Cursor.move_to cursor 1;
  check "cursor is on Node_type.none" (Cursor.node_type cursor == Node_type.none);
  equal_int 2
    (Tree.length (require_some "the anonymous tree" (Cursor.tree cursor)));
  ignore (Cursor.first_child cursor);
  equal_string "a" (cursor_name cursor);
  ignore (Cursor.parent cursor);
  check "cursor returned to Node_type.none"
    (Cursor.node_type cursor == Node_type.none)

let can_match_on_nodes () =
  let node = Tree.resolve ~side:Tree.Right (simple ()) 10 in
  check "node matches T/Pa/Br" (Node.match_context node [ "T"; "Pa"; "Br" ])

let can_match_wildcards () =
  let node = Tree.resolve ~side:Tree.Right (simple ()) 10 in
  check "node matches T/*/Br" (Node.match_context node [ "T"; ""; "Br" ])

let can_mismatch_on_nodes () =
  let node = Tree.resolve ~side:Tree.Right (simple ()) 10 in
  check "node does not match Q/Br" (not (Node.match_context node [ "Q"; "Br" ]))

let can_match_on_cursor () =
  let cursor = Tree.cursor (simple ()) in
  for _ = 1 to 3 do
    ignore (Cursor.enter ~side:Tree.Left cursor 15)
  done;
  check "cursor matches T/Pa/Br"
    (Cursor.match_context cursor [ "T"; "Pa"; "Br" ])

(* A repeat of 300 ten-character nodes, with @lezer/lr-style look-ahead records
   recording a running maximum 2 past each node and 40 past the end. *)
let look_ahead_tree () =
  let buffer = postfix_buffer () and count = 300 in
  let atom_id = id "a" in
  for i = 0 to count - 1 do
    let start = i * 10 and stop = (i * 10) + 10 in
    append_record buffer atom_id start stop 4;
    append_record buffer (start + 12) stop stop (-4);
    if i <> 0 then append_record buffer repeat_id 0 stop (buffer.size + 4)
  done;
  let length = count * 10 in
  append_record buffer (length + 40) length length (-4);
  Tree_build.build ~node_set ~top_id:0 ~max_buffer_length:16
    ~min_repeat_type:repeat_id ~length
    (Flat (to_words buffer))

let doesnt_over_state_the_look_ahead_of_balanced_repeat_nodes () =
  let checked = ref 0 in
  let rec scan node pos =
    (match Tree.prop node Node_prop.look_ahead with
    | None -> ()
    | Some look_ahead ->
        incr checked;
        let stop = pos + Tree.length node in
        let limit = if stop = 3000 then 3040 else stop + 25 in
        let looked_to = stop + look_ahead in
        if looked_to > limit then
          failwith
            (Printf.sprintf "look-ahead reaches %d beyond limit %d" looked_to
               limit));
    Array.iter
      (function
        | offset, Tree.Node child -> scan child (pos + offset)
        | _, Tree.Buffer _ -> ())
      (Tree.children node)
  in
  scan (look_ahead_tree ()) 0;
  check "found at least one look-ahead property" (!checked > 0)

let cases =
  [
    ("SyntaxNode › can resolve at the top level", can_resolve_at_the_top_level);
    ("SyntaxNode › can resolve deeper", can_resolve_deeper);
    ("SyntaxNode › can resolve in a large tree", can_resolve_in_a_large_tree);
    ("SyntaxNode › caches resolved parents", caches_resolved_parents);
    ("SyntaxNode › skips anonymous nodes", syntax_node_skips_anonymous_nodes);
    ( "SyntaxNode › allows access to the underlying tree",
      allows_access_to_the_underlying_tree );
    ( "SyntaxNode › getChild › can get children by group",
      can_get_children_by_group );
    ("SyntaxNode › getChild › can get single children", can_get_single_children);
    ( "SyntaxNode › getChild › can get children between others",
      can_get_children_between_others );
    ("TreeCursor › iterates over all nodes", iterates_over_all_nodes);
    ( "TreeCursor › iterates over all nodes in reverse",
      iterates_over_all_nodes_in_reverse );
    ("TreeCursor › works with internal iteration", works_with_internal_iteration);
    ( "TreeCursor › handles iterating out of bounds",
      handles_iterating_out_of_bounds );
    ( "TreeCursor › internal iteration can be limited to a range",
      internal_iteration_can_be_limited_to_a_range );
    ("TreeCursor › can leave nodes", can_leave_nodes);
    ("TreeCursor › can move to a given position", can_move_to_a_given_position);
    ("TreeCursor › can move into a parent node", can_move_into_a_parent_node);
    ( "TreeCursor › can move to a specific sibling",
      can_move_to_a_specific_sibling );
    ("TreeCursor › can produce nodes", can_produce_nodes);
    ( "TreeCursor › can produce node from cursors created from nodes",
      can_produce_node_from_cursors_created_from_nodes );
    ("TreeCursor › reuses nodes in buffers", reuses_nodes_in_buffers);
    ("TreeCursor › skips anonymous nodes", cursor_skips_anonymous_nodes);
    ( "TreeCursor › stops at anonymous nodes when configured as full",
      stops_at_anonymous_nodes_when_configured_as_full );
    ("matchContext › can match on nodes", can_match_on_nodes);
    ("matchContext › can match wildcards", can_match_wildcards);
    ("matchContext › can mismatch on nodes", can_mismatch_on_nodes);
    ("matchContext › can match on cursor", can_match_on_cursor);
    ( "Tree.build › doesn't over-state the look-ahead of balanced repeat nodes",
      doesnt_over_state_the_look_ahead_of_balanced_repeat_nodes );
  ]

let run_case name f =
  try f () with
  | Failure message -> failwith (Printf.sprintf "%s: %s" name message)
  | exn -> failwith (Printf.sprintf "%s: %s" name (Printexc.to_string exn))

let run () = List.iter (fun (name, test) -> run_case name test) cases

let benchmark () =
  run_case "TreeCursor › isn't slow" (fun () ->
      let tree = recur () in
      let rec visit cursor count =
        if Cursor.from cursor < 0 || cursor_name cursor = "" then
          failwith "invalid cursor position or name";
        let count = count + 1 in
        if Cursor.next cursor then visit cursor count else count
      in
      let count = ref 0 in
      (* Sys.time measures process CPU time on native and process uptime in
         Melange under Node. Sample it at the upstream millisecond resolution. *)
      let clock_ms () = floor (Sys.time () *. 1000.) in
      let start = clock_ms () in
      check "benchmark clock is unavailable" (start >= 0.);
      for _ = 1 to 2000 do
        count := visit (Tree.cursor tree) !count
      done;
      let elapsed = clock_ms () -. start in
      let per_ms = float_of_int !count /. elapsed in
      Printf.printf
        "TreeCursor › isn't slow: %d nodes in %.0f ms (%.2f nodes/ms)\n%!"
        !count elapsed per_ms;
      if per_ms <= 10_000. then
        failwith (Printf.sprintf "expected > 10000 nodes/ms, got %.2f" per_ms))
