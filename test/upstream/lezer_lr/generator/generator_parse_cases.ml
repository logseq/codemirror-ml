(* Behavioral cases from @lezer/generator/test/test-parse.ts.
   MIT, copyright (C) 2018 Marijn Haverbeke and others. *)
open Lezer_common
open Lezer_lr
open Generator_support
module Cursor = Tree_cursor

let grammar name = List.assoc name Generator_data.grammars |> Lazy.force
let repeat n text = String.concat "" (List.init n (fun _ -> text))

let replace doc from to_ text =
  String.sub doc 0 from ^ text ^ String.sub doc to_ (String.length doc - to_)

let change from_a to_a from_b to_b = { Fragment.from_a; to_a; from_b; to_b }
let same_change from to_ = change from to_ from to_

let fragments tree changes =
  Fragment.apply_changes ~min_gap:2 (Fragment.add_tree tree) changes

module Tree_table = Hashtbl.Make (struct
  type t = Tree.t

  let equal = ( == )
  let hash = Tree.identity_hash
end)

module Buffer_table = Hashtbl.Make (struct
  type t = Tree_buffer.t

  let equal = ( == )
  let hash buffer = Tree_buffer.identity_hash (Tree_buffer.identity buffer)
end)

let shared old_tree new_tree =
  let trees = Tree_table.create 32 and buffers = Buffer_table.create 32 in
  let mounted tree =
    match Tree.prop tree Tree.mounted with
    | Some { tree; overlay = None; _ } -> tree
    | _ -> tree
  in
  let rec register = function
    | Tree.Node tree ->
        let tree = mounted tree in
        Array.iter (fun (_, child) -> register child) (Tree.children tree);
        Tree_table.replace trees tree ()
    | Tree.Buffer buffer -> Buffer_table.replace buffers buffer ()
  in
  let rec scan = function
    | Tree.Node tree ->
        if Tree_table.mem trees tree then Tree.length tree
        else
          Array.fold_left
            (fun length (_, child) -> length + scan child)
            0
            (Tree.children (mounted tree))
    | Tree.Buffer buffer ->
        if Buffer_table.mem buffers buffer then Tree_buffer.length buffer else 0
  in
  register (Tree.Node old_tree);
  let ratio =
    100.
    *. float_of_int (scan (Tree.Node new_tree))
    /. float_of_int (Tree.length new_tree)
  in
  int_of_float (floor (ratio +. 0.5))

let check_shared old_tree new_tree threshold =
  let actual = shared old_tree new_tree in
  if actual <= threshold then
    failwith
      (Printf.sprintf "expected >%d%% shared syntax, got %d%%" threshold actual)

let check_cursor (name, from, to_) cursor =
  equal_string "node name" name (Cursor.name cursor);
  equal_int (name ^ " start") from (Cursor.from cursor);
  equal_int (name ^ " end") to_ (Cursor.to_ cursor)

let incremental () =
  let doc =
    repeat 10
      "if true { print(1); hello; } while false { if 1 do(something 1 2 3); }"
  in
  let parser = grammar "statements" |> Parse.configure ~buffer_length:2 in
  let tree = parse parser doc in
  let content =
    "Cond(Var,Block(Call(Var,Num),Var)),Loop(Var,Block(Cond(Num,Call(Var,Var,Num,Num,Num))))"
  in
  let expected = "T(" ^ repeat 9 (content ^ ",") ^ content ^ ")" in
  check_tree expected tree;
  equal_int "old length" 700 (Tree.length tree);
  let pos = 35 in
  equal_string "replacement site" "false" (String.sub doc pos 5);
  let updated = replace doc pos (pos + 5) "x" in
  let next =
    parse parser updated
      ~fragments:(fragments tree [ change pos (pos + 5) pos (pos + 1) ])
  in
  check_tree expected next;
  check_shared tree next 40;
  equal_int "new length" 696 (Tree.length next)

let positions () =
  let parser =
    grammar "statements" |> Parse.configure ~buffer_length:10 ~strict:true
  in
  let tree = parse parser "if 1 { while 2 { foo(bar(baz bug)); } }" in
  equal_int "tree length" 39 (Tree.length tree);
  let nth name nth from to_ =
    let cursor = Tree.cursor tree in
    let rec find count =
      let count =
        if String.equal name (Cursor.name cursor) then count - 1 else count
      in
      if count = 0 then check_cursor (name, from, to_) cursor
      else if Cursor.next cursor then find count
      else failwith ("missing " ^ name)
    in
    find nth
  in
  nth "Cond" 1 0 39;
  nth "Num" 1 3 4;
  nth "Loop" 1 7 37;
  nth "Num" 2 13 14;
  nth "Call" 1 17 34;
  nth "Call" 2 21 33;
  nth "Var" 2 21 24;
  nth "Var" 4 29 32

let resolve_positions buffer_length () =
  let parser =
    grammar "statements" |> Parse.configure ~strict:true ~buffer_length
  in
  let tree = parse parser "while 111 { one; two(three 20); }" in
  let three_digits = Tree.cursor_at tree 7 in
  check_cursor ("Num", 6, 9) three_digits;
  check "Num has a parent" (Cursor.parent three_digits);
  check_cursor ("Loop", 0, 33) three_digits;
  let three = Tree.cursor_at tree 22 in
  check_cursor ("Var", 21, 26) three;
  check "Var has a parent" (Cursor.parent three);
  check_cursor ("Call", 17, 30) three;
  Cursor.move_to three 18;
  check_cursor ("Var", 17, 20) three;
  equal_string "left boundary" "Loop" (Cursor.name (Tree.cursor_at tree 6));
  equal_string "right boundary" "Loop" (Cursor.name (Tree.cursor_at tree 9));
  let call = Tree.cursor_at tree 20 in
  check "Call has a child" (Cursor.first_child call);
  equal_string "first child" "Var" (Cursor.name call);
  check "Call has a second child" (Cursor.next_sibling call);
  equal_string "second child" "Var" (Cursor.name call);
  check "Call has a third child" (Cursor.next_sibling call);
  equal_string "third child" "Num" (Cursor.name call);
  check "Call has exactly three children" (not (Cursor.next_sibling call))

let iteration buffer_length partial () =
  let complete =
    "T,0,Loop,0,Num,6,/Num,7,Block,8,Var,10,/Var,11,Var,13,/Var,14,Call,16,Var,16,/Var,17,Var,18,/Var,19,Var,20,/Var,21,/Call,22,/Block,25,/Loop,25,Loop,26,Num,32,/Num,33,Block,34,Var,36,/Var,37,/Block,40,/Loop,40,/T,40"
  in
  let selected =
    "T,0,Loop,0,Block,8,Var,13,/Var,14,Call,16,Var,16,/Var,17,Var,18,/Var,19,/Call,22,/Block,25,/Loop,25,/T,40"
  in
  let parser =
    grammar "statements" |> Parse.configure ~strict:true ~buffer_length
  in
  let tree = parse parser "while 1 { a; b; c(d e); } while 2 { f; }" in
  let from, to_, expected =
    if partial then (13, 19, selected) else (0, Tree.length tree, complete)
  in
  let events = ref [] in
  let enter node =
    events := string_of_int (Cursor.from node) :: Cursor.name node :: !events;
    true
  in
  let leave node =
    events :=
      string_of_int (Cursor.to_ node) :: ("/" ^ Cursor.name node) :: !events
  in
  Tree.iterate ~from ~to_ ~enter ~leave tree;
  equal_string "iteration events" expected
    (String.concat "," (List.rev !events))

let skip_nodes () =
  let tree = parse (grammar "statements") "foo(baz(baz), bug(quux)" in
  let vars = ref 0 in
  Tree.iterate tree ~enter:(fun node ->
      let name = Cursor.name node in
      if name = "Var" then incr vars;
      not (Cursor.from node = 4 && name = "Call"));
  equal_int "visited variables" 3 !vars

let reuse_precedence () =
  let parser =
    grammar "precedence" |> Parse.configure ~strict:true ~buffer_length:2
  in
  let tree = parse parser "x + x + x" in
  check_tree "T(Bin(Bin(Var,Plus,Var),Plus,Var))" tree;
  let tree =
    parse parser "x * x + x + x" ~fragments:(fragments tree [ change 0 0 0 4 ])
  in
  check_tree "T(Bin(Bin(Bin(Var,Times,Var),Plus,Var),Plus,Var))" tree

let cache_skipped () =
  let parser = grammar "comments" |> Parse.configure ~buffer_length:10 in
  let doc = "x  (one (two) (three " ^ repeat 500 "(y)" ^ ")) x" in
  let tree = parse (Parse.configure ~strict:true parser) doc in
  let next =
    parse parser (replace doc 0 1 "")
      ~fragments:(fragments tree [ change 0 1 0 0 ])
  in
  check_shared tree next 80

let invalid_input () =
  (* Same 500ms guard as upstream. Sys.time uses process CPU time on native
     and process uptime on Melange. *)
  let clock_ms () = floor (Sys.time () *. 1000.) in
  let start = clock_ms () in
  let tree = parse (grammar "statements") (String.make 2000 '#') in
  check "invalid input took 500ms or more" (clock_ms () -. start < 500.);
  check_tree "T(⚠)" tree

let range from to_ = Range.make ~from ~to_

let input_ranges () =
  let tree =
    parse (grammar "statements") "if 1{{x}}0{{y}}0 foo {{z}};"
      ~ranges:[ range 0 4; range 9 10; range 15 21; range 26 27 ]
  in
  check_tree "T(Cond(Num,Var))" tree

let lookahead () =
  let parser = grammar "lookahead" |> Parse.configure ~buffer_length:10 in
  let doc = "xxx(" ^ String.make 996 'x' in
  let tree = parse parser doc in
  let fragments =
    Fragment.apply_changes (Fragment.add_tree tree)
      [ change 1000 1000 1000 1001 ]
  in
  let next = parse parser (doc ^ ")") ~fragments in
  check_tree "Top(Char,Char,Char,Group)" next

let rec depth tree =
  Array.fold_left
    (fun result (_, child) ->
      let child_depth =
        match child with Tree.Node tree -> depth tree | Tree.Buffer _ -> 1
      in
      max result (1 + child_depth))
    1 (Tree.children tree)

let rec breadth tree =
  Array.fold_left
    (fun result (_, child) ->
      match child with
      | Tree.Node tree -> max result (breadth tree)
      | Tree.Buffer _ -> result)
    (Tree.child_count tree) (Tree.children tree)

let balanced doc () =
  let parser =
    grammar "sequences" |> Parse.configure ~strict:true ~buffer_length:10
  in
  let tree = parse parser doc in
  let d = depth tree and b = breadth tree in
  check (Printf.sprintf "depth %d outside 4..6" d) (d >= 4 && d <= 6);
  check (Printf.sprintf "breadth %d outside 5..10" b) (b >= 5 && b <= 10)

let contentless_repeat () =
  let parser =
    grammar "contentless_repeat" |> Parse.configure ~buffer_length:10
  in
  let tree = parse parser ("a[" ^ String.make 500 'b' ^ "]") in
  check_tree "T(A,B)" tree;
  check "depth below 5" (depth tree >= 5)

let cache_sequences () =
  let doc = String.make 1000 'x' in
  let parser = grammar "sequences" |> Parse.configure ~buffer_length:10 in
  let tree = parse parser doc in
  let reparse min_shared fragments =
    check_shared tree (parse parser doc ~fragments) min_shared
  in
  reparse 99 (Fragment.add_tree tree);
  reparse 50 (fragments tree [ same_change 900 1000 ]);
  reparse 50 (fragments tree [ same_change 0 100 ]);
  reparse 50 (fragments tree [ same_change 0 100; same_change 900 1000 ]);
  reparse 50 (fragments tree [ same_change 450 550 ])

let sequence_positions () =
  let doc = String.make 100 'x' ^ "y;;;;;;;;;" ^ String.make 90 'x' in
  let parser = grammar "sequences" |> Parse.configure ~buffer_length:10 in
  let tree = parse parser doc in
  let index = ref 0 in
  Tree.iterate tree ~enter:(fun node ->
      (match !index with
      | 0 -> equal_string "root name" "T" (Cursor.name node)
      | 101 -> check_cursor ("Y", 100, 110) node
      | i ->
          let from = if i <= 100 then i - 1 else i + 8 in
          check_cursor ("X", from, from + 1) node);
      incr index;
      true);
  equal_int "sequence traversal count" 192 !index

let named_tops () =
  let parser = grammar "named_tops" in
  check_tree "X(FOO(B),C)" (parse parser "bc");
  check_tree "X(FOO(B),C)" (parse (Parse.configure ~top:"X" parser) "bc");
  check_tree "Y(B,C)" (parse (Parse.configure ~top:"Y" parser) "bc")

let default_top () =
  let parser = grammar "default_top" in
  check_tree "X(FOO(B),C)" (parse parser "bc");
  check_tree "Y(B,C)" (parse (Parse.configure ~top:"Y" parser) "bc")

let cases =
  [
    ("parsing/can parse incrementally", incremental);
    ("parsing/assigns the correct node positions", positions);
    ("parsing/can resolve positions in buffers", resolve_positions 1024);
    ("parsing/can resolve positions in trees", resolve_positions 2);
    ("parsing/supports forward iteration in buffers", iteration 1024 false);
    ("parsing/supports forward iteration in trees", iteration 2 false);
    ( "parsing/supports partial forward iteration in buffers",
      iteration 1024 true );
    ("parsing/supports partial forward iteration in trees", iteration 2 true);
    ("parsing/can skip individual nodes during iteration", skip_nodes);
    ("parsing/doesn't incorrectly reuse nodes", reuse_precedence);
    ("parsing/can cache skipped content", cache_skipped);
    ("parsing/doesn't get slow on long invalid input", invalid_input);
    ("parsing/supports input ranges", input_ranges);
    ( "parsing/doesn't reuse nodes whose tokens looked ahead beyond the \
       unchanged fragments",
      lookahead );
    ("sequences/balances parsed sequences", balanced (String.make 1000 'x'));
    ( "sequences/creates a tree for long content-less repeats",
      contentless_repeat );
    ( "sequences/balancing doesn't get confused by skipped nodes",
      balanced (repeat 1000 "xc") );
    ("sequences/caches parts of sequences", cache_sequences);
    ("sequences/assigns the right positions to sequences", sequence_positions);
    ("multiple tops/parses named tops", named_tops);
    ("multiple tops/parses first top as default", default_top);
  ]
