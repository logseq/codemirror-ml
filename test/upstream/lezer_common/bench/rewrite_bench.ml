open Lezer_common

let bench width =
  let branch_type = Node_type.define ~name:"Branch" 0 in
  let leaf_type = Node_type.define ~name:"Leaf" 1 in
  let prop = Node_prop.create_tree () in
  let leaf = Tree.make leaf_type [||] ~length:1 in
  let children = Array.init width (fun i -> (i, Tree.Node leaf)) in
  let root = Tree.make branch_type children ~length:width in
  let position = width / 2 in
  let node = Tree.resolve ~side:Tree.Right root position in
  let iterations = 20_000 in
  let allocated_bytes =
    match Sys.backend_type with
    | Native -> fun () -> Gc.allocated_bytes ()
    | Bytecode | Other _ -> fun () -> 0.
  in
  let edit leaf = Tree.with_prop leaf prop true in
  let edits = [ (node, edit) ] in
  let start = Sys.time () in
  let before = allocated_bytes () in
  let result = ref root in
  for _ = 1 to iterations do
    result := Tree.rewrite_nodes root edits
  done;
  let per_edit = (allocated_bytes () -. before) /. float_of_int iterations in
  let seconds = Sys.time () -. start in
  let updated = Tree.resolve ~side:Tree.Right !result position in
  if Syntax_node.prop updated prop <> Some true then failwith "missing rewrite";
  let edits_per_second = float_of_int iterations /. seconds in
  Printf.printf "Local tree rewrite, %d siblings: %.0f edits/s" width
    edits_per_second;
  if Sys.backend_type = Native then Printf.printf ", %.0f bytes/edit" per_edit;
  Printf.printf "\n%!";
  per_edit

let () =
  let narrow = bench 32 in
  let wide = bench 65_536 in
  if wide -. narrow > 4_096. then
    failwith "rewriting one child must not copy the wide sibling array"
