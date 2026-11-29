type 'custom node = {
  owner : unit ref;
  id : int;
  root : bool;
  mutable content : 'custom Surface.content option;
  mutable attributes : Surface.attributes;
  mutable placement : Geometry.rect option;
  mutable rect : Geometry.rect option;
  mutable parent : 'custom node option;
  mutable first : 'custom node option;
  mutable last : 'custom node option;
  mutable prev : 'custom node option;
  mutable next : 'custom node option;
}

type 'custom t = {
  owner : unit ref;
  mutable next_id : int;
  content : 'custom node;
  top : 'custom node;
  bottom : 'custom node;
  before : 'custom node;
  after : 'custom node;
  above : 'custom node;
  below : 'custom node;
  tooltip : 'custom node;
}

let node owner ~id ~root content =
  { owner; id; root; content = Some content; attributes = []; placement = None;
    rect = None; parent = None; first = None; last = None; prev = None; next = None }

let create () =
  let owner = ref () in
  let root id = node owner ~id ~root:true Surface.Element in
  { owner; next_id = 8; content = root 0; top = root 1; bottom = root 2;
    before = root 3; after = root 4; above = root 5; below = root 6;
    tooltip = root 7 }

let content (t : _ t) (node : _ node) =
  if node.owner != t.owner then invalid_arg "Fake_host surface belongs to another host";
  match node.content with
  | Some content -> content
  | None -> invalid_arg "Fake_host surface has been released"

let check_live t node = ignore (content t node)

let root t = function
  | Surface.Content -> t.content
  | Panel `Top -> t.top
  | Panel `Bottom -> t.bottom
  | Gutter `Before -> t.before
  | Gutter `After -> t.after
  | Layer `Above -> t.above
  | Layer `Below -> t.below
  | Tooltip -> t.tooltip
  | External node -> check_live t node; node

let create_child t content =
  let id = t.next_id in
  t.next_id <- id + 1;
  node t.owner ~id ~root:false content

let node_id t node =
  check_live t node;
  node.id

let check_child t node =
  check_live t node;
  if node.root then invalid_arg "Fake_host cannot move or release a surface root"

let unlink node =
  match node.parent with
  | None -> ()
  | Some parent ->
      (match node.prev with None -> parent.first <- node.next | Some prev -> prev.next <- node.next);
      (match node.next with None -> parent.last <- node.prev | Some next -> next.prev <- node.prev);
      node.parent <- None;
      node.next <- None;
      node.prev <- None

let detach t node =
  check_child t node;
  unlink node

let release t node =
  check_child t node;
  if Option.is_some node.parent || Option.is_some node.first then
    invalid_arg "Fake_host release requires a detached childless node";
  node.content <- None;
  node.attributes <- [];
  node.placement <- None;
  node.rect <- None

let rec is_ancestor candidate node =
  node == candidate ||
  match node.parent with Some parent -> is_ancestor candidate parent | None -> false

let link ~parent ~before node =
  let prev = match before with Some next -> next.prev | None -> parent.last in
  let child = Some node in
  node.parent <- Some parent;
  node.prev <- prev;
  node.next <- before;
  (match prev with None -> parent.first <- child | Some prev -> prev.next <- child);
  (match before with None -> parent.last <- child | Some next -> next.prev <- child)

let insert t ~parent ~before node =
  check_child t node;
  check_live t parent;
  let same_parent = Option.exists (fun previous -> previous == parent) node.parent in
  (match before with
   | Some next ->
       check_live t next;
       if not (Option.exists (fun p -> p == parent) next.parent) then
         invalid_arg "Fake_host insertion reference is not a child of the parent"
   | None -> ());
  if not same_parent && is_ancestor node parent then
    invalid_arg "Fake_host insertion would create a cycle";
  if not (Option.exists (fun next -> next == node) before) then (
    unlink node;
    link ~parent ~before node)

let with_node t access node =
  check_live t node;
  access node

let capability t =
  { Surface.root = root t;
    create = create_child t;
    update = with_node t (fun node content -> node.content <- Some content);
    set_attributes = with_node t (fun node attrs -> node.attributes <- attrs);
    insert = insert t;
    detach = detach t;
    release = release t;
    place = with_node t (fun node placement -> node.placement <- placement);
    rect = with_node t (fun node -> node.rect);
    parent = with_node t (fun node -> node.parent);
    same = ( == ) }

let children t node =
  check_live t node;
  let rec loop acc = function
    | None -> acc
    | Some child -> loop (child :: acc) child.prev
  in
  loop [] node.last

let attributes t = with_node t (fun node -> node.attributes)
let placement t = with_node t (fun node -> node.placement)
let set_rect t = with_node t (fun node rect -> node.rect <- rect)
