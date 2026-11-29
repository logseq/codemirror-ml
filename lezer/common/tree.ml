(* Ported from Lezer Common 1.5.7, tree.ts. See LICENSE. *)
type t = {
  identity_hash : int;
  type_ : Node_type.t;
  children : (int * child) Child_slots.t;
  length : int;
  props : Node_prop.tree_scope Node_prop.store;
  resolved : syntax_node option Atomic.t;
  resolved_inner : syntax_node option Atomic.t;
}

and child = Node of t | Buffer of Tree_buffer.t
and syntax_node = Tree_node of tree_node | Buffer_node of buffer_node

and tree_node = {
  storage : t;
  start : int;
  slot : int;
  up : syntax_node option;
}

and buffer_context = {
  buffer : Tree_buffer.t;
  owner : syntax_node;
  buffer_slot : int;
  base : int;
}

and buffer_node = {
  context : buffer_context;
  index : int;
  up_in_buffer : syntax_node option;
}

type child_tree = t

type mount = {
  tree : t;
  overlay : Range.t list option;
  parser : Parser_id.t;
  bracketed : bool;
}

let mounted = Node_prop.create_tree ()
let next_identity = Atomic.make 0

let make_with_slots type_ children length props =
  {
    identity_hash = Atomic.fetch_and_add next_identity 1;
    type_;
    children;
    length;
    props;
    resolved = Atomic.make None;
    resolved_inner = Atomic.make None;
  }

let make ?(props = []) type_ children ~length =
  make_with_slots type_
    (Child_slots.of_array children)
    length
    (Node_prop.of_bindings props)

let empty = make Node_type.none [||] ~length:0
let identity_hash t = t.identity_hash
let length t = t.length
let node_type t = t.type_
let children t = Child_slots.to_array t.children
let child_count t = Child_slots.length t.children
let child t index = Child_slots.get t.children index

let prop : type scope a. t -> (scope, a) Node_prop.t -> a option =
 fun t key ->
  match Node_prop.scope key with
  | Node_prop.Type -> Node_type.prop t.type_ key
  | Node_prop.Tree -> Node_prop.get key t.props

let prop_values t = Node_prop.bindings t.props

let with_prop t key value =
  let props = Node_prop.set (Node_prop.bind key value) t.props in
  make_with_slots t.type_ t.children t.length props

let rec to_string t =
  match prop t mounted with
  | Some { tree; overlay = None; _ } -> to_string tree
  | _ ->
      let contents =
        Child_slots.fold_left
          (fun out (_, child) ->
            let str =
              match child with
              | Node node -> to_string node
              | Buffer b -> Tree_buffer.to_string b
            in
            if str = "" then out else str :: out)
          [] t.children
        |> List.rev |> String.concat ","
      in
      let name = Node_name.display t.type_ in
      if name = "" then contents
      else if contents = "" then name
      else name ^ "(" ^ contents ^ ")"

type side = Left | Neutral | Right
type mode = int

let exclude = 1
let anonymous = 2
let ignore_mount = 4
let ignore_overlay = 8
let bracketed_entry = 16
let has mode flag = mode land flag <> 0

let mode ?(exclude_buffers = false) ?(include_anonymous = false)
    ?(ignore_mounts = false) ?(ignore_overlays = false)
    ?(enter_bracketed = false) () =
  (if exclude_buffers then exclude else 0)
  lor (if include_anonymous then anonymous else 0)
  lor (if ignore_mounts then ignore_mount else 0)
  lor (if ignore_overlays then ignore_overlay else 0)
  lor if enter_bracketed then bracketed_entry else 0

type boundary = Before | At of side | After | Anywhere
type direction = Forward | Backward

let delta = function Forward -> 1 | Backward -> -1
let initial dir size = match dir with Forward -> 0 | Backward -> size - 1

let check boundary pos from to_ =
  match boundary with
  | Before -> from < pos
  | After -> to_ > pos
  | At Left -> from < pos && to_ >= pos
  | At Neutral -> from < pos && to_ > pos
  | At Right -> from <= pos && to_ > pos
  | Anywhere -> true

let within side pos from to_ = from <> to_ && check (At side) pos from to_

let rec scan_buffer_child buffer stop dir pos boundary index pick =
  if index = stop then pick
  else
    let hit =
      match boundary with
      | Anywhere -> true
      | _ ->
          check boundary pos
            (Tree_buffer.from buffer index)
            (Tree_buffer.to_ buffer index)
    in
    if hit && dir = Forward then index
    else
      scan_buffer_child buffer stop dir pos boundary
        (Tree_buffer.end_index buffer index)
        (if hit then index else pick)

let find_buffer_child buffer ~first ~stop dir pos boundary =
  scan_buffer_child buffer stop dir pos boundary first (-1)

let node_from = function
  | Tree_node n -> n.start
  | Buffer_node n -> n.context.base + Tree_buffer.from n.context.buffer n.index

let node_to = function
  | Tree_node n -> n.start + n.storage.length
  | Buffer_node n -> n.context.base + Tree_buffer.to_ n.context.buffer n.index

let node_type_of = function
  | Tree_node n -> n.storage.type_
  | Buffer_node n -> Tree_buffer.node_type n.context.buffer n.index

let node_name n = Node_type.name (node_type_of n)
let node_tree = function Tree_node n -> Some n.storage | Buffer_node _ -> None

let rec significant_parent parent =
  match parent with
  | Some (Tree_node { up = Some _ as up; storage; _ })
    when Node_type.is_anonymous storage.type_ ->
      significant_parent up
  | _ -> parent

let node_parent ?(mode = 0) = function
  | Tree_node n -> if has mode anonymous then n.up else significant_parent n.up
  | Buffer_node n -> (
      match n.up_in_buffer with
      | Some _ as parent -> parent
      | None ->
          let owner = Some n.context.owner in
          if has mode anonymous then owner else significant_parent owner)

let top_at t start = Tree_node { storage = t; start; slot = 0; up = None }
let top_node t = top_at t 0

let rec has_child tree =
  Child_slots.exists
    (function
      | _, Buffer _ -> true
      | _, Node child ->
          (not (Node_type.is_anonymous child.type_)) || has_child child)
    tree.children

(* Separate packed positions from stable syntax nodes so cursor moves within a
   buffer need not materialize wrapper nodes or their ancestor chain. *)
type found =
  | Missing
  | In_tree of syntax_node
  | In_buffer of buffer_context * int

let rec tree_child owner parent i dir pos boundary mode =
  if i < 0 || i >= child_count parent.storage then
    if has mode anonymous || not (Node_type.is_anonymous parent.storage.type_)
    then Missing
    else
      match parent.up with
      | Some (Tree_node p as up) ->
          let next =
            if parent.slot >= 0 then parent.slot + delta dir
            else if dir = Forward then child_count p.storage
            else -1
          in
          tree_child up p next dir pos boundary mode
      | _ -> Missing
  else
    let offset, child = child parent.storage i in
    let start = parent.start + offset in
    let next_slot = i + delta dir in
    match child with
    | Buffer buffer ->
        if
          has mode exclude
          || not (check boundary pos start (start + Tree_buffer.length buffer))
        then tree_child owner parent next_slot dir pos boundary mode
        else
          let index =
            find_buffer_child buffer ~first:0 ~stop:(Tree_buffer.size buffer)
              dir (pos - start) boundary
          in
          if index < 0 then
            tree_child owner parent next_slot dir pos boundary mode
          else
            In_buffer ({ buffer; owner; buffer_slot = i; base = start }, index)
    | Node storage ->
        let stop = start + storage.length in
        let mount = prop storage mounted in
        let bracket =
          has mode bracketed_entry && pos >= start && pos <= stop
          &&
          match mount with
          | Some { overlay = None; bracketed = true; _ } -> true
          | _ -> false
        in
        if
          (not (bracket || check boundary pos start stop))
          || (not (has mode anonymous))
             && Node_type.is_anonymous storage.type_
             && not (has_child storage)
        then tree_child owner parent next_slot dir pos boundary mode
        else
          let replacement =
            match mount with
            | Some { tree; overlay = None; _ } when not (has mode ignore_mount)
              ->
                Some tree
            | _ -> None
          in
          let child_storage = Option.value replacement ~default:storage in
          let n =
            { storage = child_storage; start; slot = i; up = Some owner }
          in
          let next = Tree_node n in
          if
            Option.is_some replacement || has mode anonymous
            || not (Node_type.is_anonymous child_storage.type_)
          then In_tree next
          else
            tree_child next n
              (initial dir (child_count child_storage))
              dir pos boundary mode

let first_tree_child owner parent dir pos boundary mode =
  tree_child owner parent
    (initial dir (child_count parent.storage))
    dir pos boundary mode

let enter_tree owner parent side pos mode =
  let fallback () = first_tree_child owner parent Forward pos (At side) mode in
  if has mode ignore_overlay then fallback ()
  else
    match prop parent.storage mounted with
    | Some
        {
          tree;
          overlay = Some ((first : Range.t) :: _ as ranges);
          bracketed;
          _;
        } ->
        let relative = pos - parent.start in
        let inclusive = bracketed && has mode bracketed_entry in
        if
          List.exists
            (fun (r : Range.t) ->
              (if side = Right || inclusive then r.from <= relative
               else r.from < relative)
              &&
              if side = Left || inclusive then r.to_ >= relative
              else r.to_ > relative)
            ranges
        then
          In_tree
            (Tree_node
               {
                 storage = tree;
                 start = parent.start + first.from;
                 slot = -1;
                 up = Some owner;
               })
        else fallback ()
    | _ -> fallback ()

let as_node = function
  | Missing -> None
  | In_tree node -> Some node
  | In_buffer (context, index) ->
      Some (Buffer_node { context; index; up_in_buffer = None })

let buffer_child context index dir pos boundary =
  let buffer = context.buffer in
  find_buffer_child buffer ~first:(index + 4)
    ~stop:(Tree_buffer.end_index buffer index)
    dir (pos - context.base) boundary

let node_buffer_child owner n dir pos boundary =
  let index = buffer_child n.context n.index dir pos boundary in
  if index < 0 then None
  else
    Some (Buffer_node { context = n.context; index; up_in_buffer = Some owner })

let node_child dir pos boundary = function
  | Tree_node parent as owner ->
      as_node (first_tree_child owner parent dir pos boundary 0)
  | Buffer_node n as owner -> node_buffer_child owner n dir pos boundary

let node_enter ?(side = Neutral) ?(mode = 0) node pos =
  match node with
  | Tree_node parent -> as_node (enter_tree node parent side pos mode)
  | Buffer_node n ->
      if has mode exclude then None
      else
        node_buffer_child node n
          (if side = Right then Forward else Backward)
          pos (At side)

let find_buffer_sibling context index parent dir =
  let buffer = context.buffer in
  match dir with
  | Forward ->
      let after = Tree_buffer.end_index buffer index in
      let stop =
        if parent < 0 then Tree_buffer.size buffer
        else Tree_buffer.end_index buffer parent
      in
      if after < stop then after else -1
  | Backward ->
      let first = if parent < 0 then 0 else parent + 4 in
      find_buffer_child buffer ~first ~stop:index Backward 0 Anywhere

let tree_sibling up slot dir mode =
  match up with
  | Some (Tree_node parent as owner) when slot >= 0 ->
      tree_child owner parent (slot + delta dir) dir 0 Anywhere mode
  | _ -> Missing

let external_sibling ctx dir mode =
  match ctx.owner with
  | Tree_node parent ->
      tree_child ctx.owner parent
        (ctx.buffer_slot + delta dir)
        dir 0 Anywhere mode
  | Buffer_node _ -> Missing

let node_sibling dir = function
  | Tree_node n -> as_node (tree_sibling n.up n.slot dir 0)
  | Buffer_node n ->
      let parent =
        match n.up_in_buffer with Some (Buffer_node p) -> p.index | _ -> -1
      in
      let index = find_buffer_sibling n.context n.index parent dir in
      if index >= 0 then Some (Buffer_node { n with index })
      else if parent < 0 then as_node (external_sibling n.context dir 0)
      else None

let is_overlay = function
  | Tree_node { slot; _ } -> slot < 0
  | Buffer_node _ -> false

let resolve_node overlays node pos side =
  let rec leave_overlays node scan =
    match node_parent scan with
    | None -> node
    | Some parent ->
        let node =
          if is_overlay scan then
            match node_enter ~side parent pos with
            | Some other when node_from other = node_from scan -> node
            | _ -> parent
          else node
        in
        leave_overlays node parent
  in
  let rec descend mode node =
    match node_enter ~side ~mode node pos with
    | None -> node
    | Some inner -> descend mode inner
  in
  (* Return the highest reachable node immediately when the position is
     outside it, without trying to enter one of its descendants. *)
  let rec start node =
    if within side pos (node_from node) (node_to node) then descend_from node
    else if (not overlays) && is_overlay node then node
    else
      match node_parent node with None -> node | Some parent -> start parent
  and descend_from node =
    if overlays then descend 0 (leave_overlays node node)
    else descend ignore_overlay node
  in
  start node

let cached cache ?(side = Neutral) root pos overlays =
  let scope =
    match Atomic.get cache with None -> top_node root | Some node -> node
  in
  let result = resolve_node overlays scope pos side in
  Atomic.set cache (Some result);
  result

let resolve ?side t pos = cached t.resolved ?side t pos false
let resolve_inner ?side t pos = cached t.resolved_inner ?side t pos true

type packed_cursor = {
  context : buffer_context;
  mutable index : int;
  mutable stack : int list;
}

type cursor_position = Materialized of syntax_node | Packed of packed_cursor

type cursor = {
  mode : mode;
  mutable position : cursor_position;
  mutable buffer_cache : syntax_node option;
  mutable current_type : Node_type.t;
  mutable start : int;
  mutable stop : int;
}

let cursor_from_node ?(mode = 0) node =
  let rec stack acc = function
    | Some (Buffer_node n) -> stack (n.index :: acc) n.up_in_buffer
    | _ -> List.rev acc
  in
  let position, buffer_cache =
    match node with
    | Tree_node _ -> (Materialized node, None)
    | Buffer_node n ->
        ( Packed
            {
              context = n.context;
              index = n.index;
              stack = stack [] n.up_in_buffer;
            },
          Some node )
  in
  {
    mode = mode land lnot bracketed_entry;
    position;
    buffer_cache;
    current_type = node_type_of node;
    start = node_from node;
    stop = node_to node;
  }

let cursor_from ?mode t ~from = cursor_from_node ?mode (top_at t from)
let cursor ?mode t = cursor_from ?mode t ~from:0

let yield_tree cursor node =
  cursor.position <- Materialized node;
  cursor.current_type <- node_type_of node;
  cursor.start <- node_from node;
  cursor.stop <- node_to node;
  true

let yield_buffer (cursor : cursor) (packed : packed_cursor) index =
  let buffer = packed.context.buffer in
  packed.index <- index;
  cursor.current_type <- Tree_buffer.node_type buffer index;
  cursor.start <- packed.context.base + Tree_buffer.from buffer index;
  cursor.stop <- packed.context.base + Tree_buffer.to_ buffer index;
  true

let yield cursor = function
  | Missing -> false
  | In_tree node -> yield_tree cursor node
  | In_buffer (context, index) ->
      let packed = { context; index; stack = [] } in
      cursor.position <- Packed packed;
      yield_buffer cursor packed index

let cursor_node (cursor : cursor) =
  match cursor.position with
  | Materialized node -> node
  | Packed packed ->
      let rec ancestor index = function
        | Some (Buffer_node n as node) when n.context == packed.context ->
            if n.index = index then Some node else ancestor index n.up_in_buffer
        | _ -> None
      in
      let from_cache index parent =
        match ancestor index cursor.buffer_cache with
        | Some node -> node
        | None ->
            Buffer_node
              { context = packed.context; index; up_in_buffer = parent () }
      in
      let rec parents = function
        | [] -> None
        | index :: rest -> Some (from_cache index (fun () -> parents rest))
      in
      let node = from_cache packed.index (fun () -> parents packed.stack) in
      cursor.buffer_cache <- Some node;
      node

let cursor_tree (cursor : cursor) =
  match cursor.position with
  | Materialized node -> node_tree node
  | Packed _ -> None

let packed_child (cursor : cursor) (packed : packed_cursor) dir pos boundary =
  let index = buffer_child packed.context packed.index dir pos boundary in
  if index < 0 then false
  else (
    packed.stack <- packed.index :: packed.stack;
    yield_buffer cursor packed index)

let cursor_child (cursor : cursor) dir pos boundary =
  match cursor.position with
  | Materialized (Tree_node parent as node) ->
      yield cursor (first_tree_child node parent dir pos boundary cursor.mode)
  | Packed packed -> packed_child cursor packed dir pos boundary
  | Materialized (Buffer_node _) -> assert false

let cursor_enter ?(side = Neutral) ?mode:requested (cursor : cursor) pos =
  let mode = Option.value requested ~default:cursor.mode in
  match cursor.position with
  | Materialized (Tree_node parent as owner) ->
      yield cursor (enter_tree owner parent side pos mode)
  | Packed packed ->
      (not (has mode exclude))
      && packed_child cursor packed Forward pos (At side)
  | Materialized (Buffer_node _) -> assert false

let cursor_parent (cursor : cursor) =
  match cursor.position with
  | Materialized node -> (
      match node_parent ~mode:cursor.mode node with
      | None -> false
      | Some n -> yield_tree cursor n)
  | Packed packed -> (
      match packed.stack with
      | index :: rest ->
          packed.stack <- rest;
          yield_buffer cursor packed index
      | [] ->
          let owner = packed.context.owner in
          let parent =
            if has cursor.mode anonymous then owner
            else Option.value (significant_parent (Some owner)) ~default:owner
          in
          yield_tree cursor parent)

let cursor_sibling (cursor : cursor) dir =
  match cursor.position with
  | Materialized (Tree_node node) ->
      yield cursor (tree_sibling node.up node.slot dir cursor.mode)
  | Packed packed ->
      let parent = match packed.stack with index :: _ -> index | [] -> -1 in
      let index = find_buffer_sibling packed.context packed.index parent dir in
      if index >= 0 then yield_buffer cursor packed index
      else
        parent < 0
        && yield cursor (external_sibling packed.context dir cursor.mode)
  | Materialized (Buffer_node _) -> assert false

let cursor_at_last (cursor : cursor) dir =
  (* Match the upstream end detection, including an attempted ascent out
     of a buffer before testing the outer tree for available siblings. *)
  let rec no_siblings up slot =
    match up with
    | Some (Tree_node parent) ->
        let count = child_count parent.storage in
        let rec scan i =
          if i < 0 || i >= count then no_siblings parent.up parent.slot
          else
            match snd (child parent.storage i) with
            | Buffer _ -> false
            | Node tree
              when has cursor.mode anonymous
                   || (not (Node_type.is_anonymous tree.type_))
                   || has_child tree ->
                false
            | Node _ -> scan (i + delta dir)
        in
        if slot < 0 then no_siblings parent.up parent.slot
        else scan (slot + delta dir)
    | _ -> true
  in
  match cursor.position with
  | Materialized (Tree_node node) -> no_siblings node.up node.slot
  | Packed packed ->
      let rec has_earlier i =
        i < packed.index
        && (Tree_buffer.get packed.context.buffer (i + 3) < packed.index
           || has_earlier (i + 1))
      in
      (match dir with
        | Forward -> packed.index >= Tree_buffer.size packed.context.buffer
        | Backward -> not (has_earlier 0))
      && no_siblings (Some packed.context.owner) packed.context.buffer_slot
  | Materialized (Buffer_node _) -> assert false

let cursor_move dir ?(enter = true) (cursor : cursor) =
  let rec move () =
    cursor_sibling cursor dir
    || ((not (cursor_at_last cursor dir)) && cursor_parent cursor && move ())
  in
  (enter && cursor_child cursor dir 0 Anywhere) || move ()

let cursor_move_to ?(side = Neutral) (cursor : cursor) pos =
  while
    (not (within side pos cursor.start cursor.stop)) && cursor_parent cursor
  do
    ()
  done;
  while cursor_child cursor Forward pos (At side) do
    ()
  done

let cursor_at ?side ?mode:_ t pos =
  (* Common 1.5.7 accepts a mode at this entry point but initializes the
     cursor with the default mode. Use [cursor] to configure traversal. *)
  let scope =
    match Atomic.get t.resolved with None -> top_node t | Some n -> n
  in
  let c = cursor_from_node scope in
  cursor_move_to ?side c pos;
  let base =
    match c.position with
    | Materialized node -> node
    | Packed packed -> packed.context.owner
  in
  Atomic.set t.resolved (Some base);
  c

let rec match_context_at node = function
  | [] -> true
  | name :: rest as names ->
      let type_ = node_type_of node in
      if Node_type.is_anonymous type_ then match_context_above node names
      else
        (name = "" || name = Node_type.name type_)
        && match_context_above node rest

and match_context_above node = function
  | [] -> true
  | _ :: _ as names -> (
      match node with
      | Tree_node { up = None; _ } -> false
      | Tree_node { up = Some parent; _ }
      | Buffer_node { up_in_buffer = Some parent; _ } ->
          match_context_at parent names
      | Buffer_node { context; _ } -> match_context_at context.owner names)

let rec match_packed_context context stack names =
  match (stack, names) with
  | _, [] -> true
  | [], _ -> match_context_at context.owner names
  | index :: stack, name :: rest ->
      let type_ = Tree_buffer.node_type context.buffer index in
      if Node_type.is_anonymous type_ then
        match_packed_context context stack names
      else
        (name = "" || name = Node_type.name type_)
        && match_packed_context context stack rest

type node_iterator = { node : syntax_node; next : unit -> node_iterator option }

let rec parent_stack node =
  { node; next = (fun () -> Option.map parent_stack (node_parent node)) }

let rec merged_stack = function
  | [] -> None
  | first :: rest as heads ->
      let _, pick, node =
        List.fold_left
          (fun (index, pick, current) node ->
            let index = index + 1 in
            if
              node_from node > node_from current
              || node_to node < node_to current
            then (index, index, node)
            else (index, pick, current))
          (0, 0, first) rest
      in
      let next () =
        let parent = if is_overlay node then None else node_parent node in
        let heads =
          List.filter_mapi
            (fun i n -> if i = pick then parent else Some n)
            heads
        in
        merged_stack heads
      in
      Some { node; next }

let resolve_stack ?(side = Neutral) t pos =
  let inner = resolve_inner ~side t pos in
  let scan =
    match inner with Tree_node _ -> inner | Buffer_node n -> n.context.owner
  in
  let rec layers acc scan =
    match scan with
    | Tree_node node -> (
        match node_parent scan with
        | Some host when is_overlay scan -> (
            let acc = resolve_node false host pos side :: acc in
            match node_parent host with
            | None -> acc
            | Some parent -> layers acc parent)
        | up -> (
            let acc =
              match prop node.storage mounted with
              | Some
                  { tree; overlay = Some ((first : Range.t) :: _ as ranges); _ }
                when first.from <= pos && (List.hd (List.rev ranges)).to_ >= pos
                ->
                  let root =
                    Tree_node
                      {
                        storage = tree;
                        start = node.start + first.from;
                        slot = -1;
                        up = Some scan;
                      }
                  in
                  resolve_node false root pos side :: acc
              | _ -> acc
            in
            match up with None -> acc | Some parent -> layers acc parent))
    | Buffer_node n -> layers acc n.context.owner
  in
  match layers [] scan with
  | [] -> parent_stack inner
  | extra -> Option.get (merged_stack (inner :: List.rev extra))

let iterate ?(from = 0) ?to_ ?(mode = 0) ?leave ~enter tree =
  let limit = Option.value to_ ~default:tree.length in
  let show_anonymous = has mode anonymous in
  let cursor = cursor ~mode:(mode lor anonymous) tree in
  let visible () =
    show_anonymous || not (Node_type.is_anonymous cursor.current_type)
  in
  let enter_range () =
    cursor.start <= limit && cursor.stop >= from
    && ((not (visible ())) || enter cursor)
  in
  let rec next entered =
    if entered && visible () then Option.iter (fun f -> f cursor) leave;
    cursor_sibling cursor Forward || (cursor_parent cursor && next true)
  in
  let rec walk () =
    let entered = enter_range () in
    if (entered && cursor_child cursor Forward 0 Anywhere) || next entered then
      walk ()
  in
  walk ()

module Tree_cursor = struct
  type t = cursor

  let from (t : t) = t.start
  let to_ t = t.stop
  let node_type t = t.current_type
  let name t = Node_type.name t.current_type
  let tree = cursor_tree
  let node = cursor_node

  let to_string t =
    match t.position with
    | Materialized (Tree_node n) -> to_string n.storage
    | Packed p -> Tree_buffer.node_to_string p.context.buffer p.index
    | Materialized (Buffer_node _) -> assert false

  let first_child t = cursor_child t Forward 0 Anywhere
  let last_child t = cursor_child t Backward 0 Anywhere
  let child_after t pos = cursor_child t Forward pos After
  let child_before t pos = cursor_child t Backward pos Before
  let enter = cursor_enter
  let parent = cursor_parent
  let next_sibling t = cursor_sibling t Forward
  let prev_sibling t = cursor_sibling t Backward
  let next = cursor_move Forward
  let prev = cursor_move Backward
  let move_to = cursor_move_to
  let match_context_reversed t names =
    match t.position with
    | Materialized node -> match_context_above node names
    | Packed packed -> match_packed_context packed.context packed.stack names

  let match_context t names = match_context_reversed t (List.rev names)

  let iterate ?leave ~enter t =
    let rec next depth entered =
      if entered then Option.iter (fun f -> f t) leave;
      if depth = 0 then -1
      else if next_sibling t then depth
      else if parent t then next (depth - 1) true
      else -1
    in
    let rec walk depth =
      let anonymous = Node_type.is_anonymous (node_type t) in
      let entered = anonymous || enter t in
      if entered && first_child t then walk (depth + 1)
      else
        let sibling_depth = next depth (entered && not anonymous) in
        if sibling_depth >= 0 then walk sibling_depth
    in
    walk 0
end

module Syntax_node = struct
  type t = syntax_node

  let from = node_from
  let to_ = node_to
  let node_type = node_type_of
  let name = node_name
  let tree = node_tree

  let to_tree = function
    | Tree_node n -> n.storage
    | Buffer_node n ->
        let b = n.context.buffer in
        let start = Tree_buffer.from b n.index in
        let length = Tree_buffer.to_ b n.index - start in
        let stop = Tree_buffer.end_index b n.index in
        let children =
          if n.index + 4 = stop then [||]
          else
            [|
              ( 0,
                Buffer
                  (Tree_buffer.slice b ~start:(n.index + 4) ~stop ~offset:start)
              );
            |]
        in
        make (Tree_buffer.node_type b n.index) children ~length

  let prop : type scope a. t -> (scope, a) Node_prop.t -> a option =
   fun node key ->
    match node with
    | Tree_node n -> prop n.storage key
    | Buffer_node _ -> (
        match Node_prop.scope key with
        | Node_prop.Type -> Node_type.prop (node_type node) key
        | Node_prop.Tree -> None)

  let parent node = node_parent node
  let first_child = node_child Forward 0 Anywhere
  let last_child = node_child Backward 0 Anywhere
  let child_after node pos = node_child Forward pos After node
  let child_before node pos = node_child Backward pos Before node
  let enter = node_enter
  let next_sibling = node_sibling Forward
  let prev_sibling = node_sibling Backward
  let cursor = cursor_from_node
  let resolve ?(side = Neutral) node pos = resolve_node false node pos side
  let resolve_inner ?(side = Neutral) node pos = resolve_node true node pos side
  let match_context_reversed = match_context_above
  let match_context node names = match_context_reversed node (List.rev names)

  let enter_unfinished_nodes_before node pos =
    let rec scan node = function
      | Some candidate -> (
          match last_child candidate with
          | Some last when to_ last = to_ candidate ->
              if Node_type.is_error (node_type last) && from last = to_ last
              then scan candidate (prev_sibling last)
              else scan node (Some last)
          | _ -> node)
      | None -> node
    in
    scan node (child_before node pos)

  let get_children ?before ?after node selector =
    let rec after_start node =
      match (before, node) with
      | None, _ | _, None -> node
      | Some before, Some child ->
          if Node_type.matches (node_type child) before then next_sibling child
          else after_start (next_sibling child)
    in
    let rec gather acc = function
      | None -> if Option.is_none after then List.rev acc else []
      | Some child ->
          let type_ = node_type child in
          if Option.fold ~none:false ~some:(Node_type.matches type_) after then
            List.rev acc
          else
            let acc =
              if Node_type.matches type_ selector then child :: acc else acc
            in
            gather acc (next_sibling child)
    in
    gather [] (after_start (first_child node))

  let get_child ?before ?after node selector =
    match get_children ?before ?after node selector with
    | child :: _ -> Some child
    | [] -> None
end

module Node_weak_map = struct
  type tree = t

  type 'a t = {
    trees : (tree, 'a) Weak_identity_map.t;
    buffers : (Tree_buffer.identity, (int, 'a) Hashtbl.t) Weak_identity_map.t;
  }

  let create () =
    {
      trees = Weak_identity_map.create ~hash:identity_hash ();
      buffers = Weak_identity_map.create ~hash:Tree_buffer.identity_hash ();
    }

  let set_buffer map buffer index value =
    let identity = Tree_buffer.identity buffer in
    let values =
      match Weak_identity_map.get map.buffers identity with
      | Some values -> values
      | None ->
          let values = Hashtbl.create 4 in
          Weak_identity_map.set map.buffers identity values;
          values
    in
    Hashtbl.replace values (Tree_buffer.identity_index buffer index) value

  let get_buffer map buffer index =
    Option.bind
      (Weak_identity_map.get map.buffers (Tree_buffer.identity buffer))
      (fun values ->
        Hashtbl.find_opt values (Tree_buffer.identity_index buffer index))

  let set map node value =
    match node with
    | Tree_node n -> Weak_identity_map.set map.trees n.storage value
    | Buffer_node n -> set_buffer map n.context.buffer n.index value

  let get map node =
    match node with
    | Tree_node n -> Weak_identity_map.get map.trees n.storage
    | Buffer_node n -> get_buffer map n.context.buffer n.index

  let cursor_set map (cursor : cursor) value =
    match cursor.position with
    | Packed packed -> set_buffer map packed.context.buffer packed.index value
    | Materialized node -> set map node value

  let cursor_get map (cursor : cursor) =
    match cursor.position with
    | Packed packed -> get_buffer map packed.context.buffer packed.index
    | Materialized node -> get map node
end

module Slots = Map.Make (Int)

type rewrites = { edits : (t -> t) list; below : rewrites Slots.t }

let no_edits = { edits = []; below = Slots.empty }

let rewrite_nodes root updates =
  let rec path steps = function
    | Tree_node { storage; up = None; _ } ->
        if storage == root then steps
        else invalid_arg "Tree.rewrite_nodes: unrelated node"
    | Tree_node { slot; up = Some parent; _ } ->
        if slot < 0 then
          invalid_arg "Tree.rewrite_nodes: overlay nodes have no host slot";
        path (slot :: steps) parent
    | Buffer_node n -> (
        let steps = n.index :: steps in
        match n.up_in_buffer with
        | Some parent -> path steps parent
        | None -> path (n.context.buffer_slot :: steps) n.context.owner)
  in
  let rec insert edits steps edit =
    match steps with
    | [] -> { edits with edits = edit :: edits.edits }
    | slot :: rest ->
        let child =
          Option.value (Slots.find_opt slot edits.below) ~default:no_edits
        in
        {
          edits with
          below = Slots.add slot (insert child rest edit) edits.below;
        }
  in
  let edits =
    List.fold_left
      (fun edits (node, edit) -> insert edits (path [] node) edit)
      no_edits updates
  in
  let finish edits node =
    List.fold_right (fun edit node -> edit node) edits.edits node
  in
  let rec update edits old =
    let children =
      Slots.fold
        (fun i edits children ->
          let offset, child = Child_slots.get children i in
          match child with
          | Node child ->
              let next = update edits child in
              if next == child then children
              else Child_slots.set children i (offset, Node next)
          | Buffer b ->
              let next =
                split edits b ~start:0 ~stop:(Tree_buffer.size b) ~offset:0
                  ~length:(Tree_buffer.length b) Node_type.none
              in
              Child_slots.set children i (offset, Node next))
        edits.below old.children
    in
    let node =
      if children == old.children then old
      else make_with_slots old.type_ children old.length old.props
    in
    finish edits node
  and split edits b ~start ~stop ~offset ~length type_ =
    let add_buffer children start stop =
      if start = stop then children
      else
        let from = Tree_buffer.from b start in
        ( from - offset,
          Buffer (Tree_buffer.shared_slice b ~start ~stop ~offset:from) )
        :: children
    in
    let after, children =
      Slots.fold
        (fun index edits (previous, children) ->
          let children = add_buffer children previous index in
          let from = Tree_buffer.from b index in
          let stop = Tree_buffer.end_index b index in
          let length = Tree_buffer.to_ b index - from in
          let type_ = Tree_buffer.node_type b index in
          let child =
            if Slots.is_empty edits.below then
              let children =
                if index + 4 = stop then [||]
                else
                  [|
                    ( 0,
                      Buffer
                        (Tree_buffer.shared_slice b ~start:(index + 4) ~stop
                           ~offset:from) );
                  |]
              in
              finish edits (make type_ children ~length)
            else
              split edits b ~start:(index + 4) ~stop ~offset:from ~length type_
          in
          (stop, (from - offset, Node child) :: children))
        edits.below (start, [])
    in
    let children =
      add_buffer children after stop |> List.rev |> Array.of_list
    in
    finish edits (make type_ children ~length)
  in
  update edits root
