open Lezer_common

let check label condition = if not condition then failwith label
let only label = function Some value -> value | None -> failwith label

let props () =
  let key = Node_prop.create ~combine:(fun a b -> a ^ b) () in
  let same_payload_type = Node_prop.create () in
  let type_ =
    Node_type.define ~name:"T"
      ~props:[ Node_type.Binding (Node_prop.bind key "a") ]
      0
  in
  let untouched = Node_type.define ~name:"U" 1 in
  let more =
    Node_prop.add key (fun t ->
        if t == type_ then Node_type.prop t key else None)
  in
  let set =
    Node_set.extend (Node_set.create [| type_; untouched |]) [ more; more ]
  in
  let changed = Node_set.get set 0 in
  check "node type extension is persistent" (Node_type.prop type_ key = Some "a");
  check "sources see the old type and combine in order"
    (Node_type.prop changed key = Some "aaa");
  check "same payload types do not alias"
    (Node_type.prop changed same_payload_type = None);
  check "unchanged types retain identity" (Node_set.get set 1 == untouched)

let mounts () =
  let ty name id = Node_type.define ~name id in
  let host_type = ty "Host" 0
  and inner_type = ty "Inner" 1
  and root_type = ty "Root" 2 in
  let host = Tree.make host_type [||] ~length:6 in
  let inner = Tree.make inner_type [||] ~length:6 in
  let mounting overlay : Tree.mount =
    { tree = inner; overlay; parser = Parser_id.create (); bracketed = true }
  in
  let root host = Tree.make root_type [| (3, Tree.Node host) |] ~length:12 in
  let replaced = root (Tree.with_prop host Tree.mounted (mounting None)) in
  let original = root host in
  check "whole mount replaces the host" (Tree.to_string replaced = "Root(Inner)");
  check "persistent mount leaves the source tree intact"
    (Tree.to_string original = "Root(Host)");
  let raw = Tree.cursor ~mode:(Tree.mode ~ignore_mounts:true ()) replaced in
  check "ignore mounts exposes the host"
    (Tree_cursor.first_child raw && Tree_cursor.name raw = "Host");
  let ranges = [ { Range.from = 1; to_ = 3 }; { Range.from = 5; to_ = 6 } ] in
  let overlaid =
    root (Tree.with_prop host Tree.mounted (mounting (Some ranges)))
  in
  let raw = Tree.resolve overlaid 5 in
  check "resolve skips overlays" (Syntax_node.name raw = "Host");
  let inside = Tree.resolve_inner overlaid 5 in
  check "overlay coordinates are host-relative"
    (Syntax_node.name inside = "Inner" && Syntax_node.from inside = 4);
  check "resolution leaves the overlay in its gap"
    (Syntax_node.name (Tree.resolve_inner overlaid 7) = "Host");
  check "the overlay remains traversable on the right at its start"
    (Syntax_node.name (Tree.resolve_inner ~side:Right overlaid 4) = "Inner");
  let bracketed =
    Syntax_node.enter ~mode:(Tree.mode ~enter_bracketed:true ()) raw 4
    |> only "bracketed entry"
  in
  check "bracketed entry crosses a neutral boundary"
    (Syntax_node.name bracketed = "Inner")

let packed_rewrite () =
  let host_type = Node_type.define ~name:"Host" 0 in
  let part_type = Node_type.define ~name:"Part" 1 in
  let item_type = Node_type.define ~name:"Item" 2 in
  let set = Node_set.create [| host_type; part_type; item_type |] in
  let records = [| 1; 0; 5; 16; 2; 0; 1; 8; 2; 2; 3; 12; 2; 4; 5; 16 |] in
  let packed = Tree_buffer.make set records ~length:5 in
  let sibling = Tree.make item_type [||] ~length:1 in
  let children = [| (0, Tree.Buffer packed); (5, Tree.Node sibling) |] in
  let tree = Tree.make host_type children ~length:6 in
  let target = Tree.resolve ~side:Right tree 2 in
  let cache = Node_weak_map.create () in
  let last_packed = Tree.cursor_at ~side:Right tree 4 in
  Node_weak_map.cursor_set cache last_packed None;
  Node_weak_map.set cache target (Some "old target");
  Node_weak_map.set cache (Tree.resolve ~side:Right tree 5) (Some "sibling");
  let key = Node_prop.create_tree () in
  let altered =
    Tree.rewrite_nodes tree [ (target, fun t -> Tree.with_prop t key "target") ]
  in
  check "packed paths materialize only for the new tree"
    (Syntax_node.tree target = None
    && Syntax_node.prop (Tree.resolve ~side:Right altered 2) key = Some "target"
    );
  check "packed rewrite preserves traversal"
    (Tree.to_string altered = "Host(Part(Item,Item,Item),Item)"
    && Tree.to_string altered = Tree.to_string tree);
  check "untouched siblings preserve storage identity"
    (match Tree.child altered 1 with
    | _, Tree.Node same -> same == sibling
    | _, Tree.Buffer _ -> false);
  check "weak cache preserves packed siblings across views"
    (Node_weak_map.get cache (Tree.resolve ~side:Right altered 4) = Some None);
  check "weak cache isolates the updated node and retains the original entry"
    (Node_weak_map.cursor_get cache (Tree.cursor_at ~side:Right altered 2)
     = None
    && Node_weak_map.get cache target = Some (Some "old target"));
  check "weak cache retains unchanged tree nodes"
    (Node_weak_map.cursor_get cache (Tree.cursor_at ~side:Right altered 5)
    = Some (Some "sibling"));
  records.(0) <- 2;
  children.(1) <- (5, Tree.Node Tree.empty);
  check "callers cannot mutate published storage"
    (Tree.to_string tree = "Host(Part(Item,Item,Item),Item)")

let wide_tree_iteration () =
  let width = 32_768 in
  let root_type = Node_type.define ~name:"Root" 0 in
  let leaf_type = Node_type.define ~name:"Leaf" 1 in
  let leaf = Tree.Node (Tree.make leaf_type [||] ~length:1) in
  let tree =
    Tree.make root_type (Array.init width (fun position -> (position, leaf)))
      ~length:width
  in
  let check_iteration iterate =
    let entered = ref 0 and left = ref 0 in
    iterate
      ~enter:(fun cursor ->
        let index = !entered in
        incr entered;
        if index = 0 then check "enter root first" (Tree_cursor.name cursor = "Root")
        else check "enter leaves in order" (Tree_cursor.from cursor = index - 1);
        true)
      ~leave:(fun cursor ->
        let index = !left in
        incr left;
        if index = width then check "leave root last" (Tree_cursor.name cursor = "Root")
        else check "leave leaves in order" (Tree_cursor.from cursor = index));
    check "visit all nodes" (!entered = width + 1 && !left = width + 1)
  in
  check_iteration (fun ~enter ~leave -> Tree.iterate ~enter ~leave tree);
  let cursor = Tree.cursor tree in
  check_iteration (fun ~enter ~leave -> Tree_cursor.iterate ~enter ~leave cursor);
  check "restore the cursor" (Tree_cursor.name cursor = "Root")

let run () =
  List.iter
    (fun (name, run) ->
      run ();
      Printf.printf "ok - %s\n%!" name)
    [
      ("typed props preserve generativity, order and identity", props);
      ( "replacement and overlay mounts preserve host coordinates and identity",
        mounts );
      ( "packed rewrite is persistent and preserves unaffected tree identity",
        packed_rewrite );
      ("tree traversal visits wide trees in order", wide_tree_iteration);
    ]
