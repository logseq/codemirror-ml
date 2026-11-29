type anchor = { pos : int; above : bool; strict_side : bool; arrow : bool }
type slot = Tooltip of anchor | Panel of [ `Top | `Bottom ] | Gutter of [ `Before | `After ]

type handlers = {
  click : (unit -> bool) option;
  mouse_down : (unit -> bool) option;
  keydown : (Keymap.event -> bool) option;
  mouse_enter : (unit -> unit) option;
  mouse_leave : (unit -> unit) option;
  mouse_move : (unit -> unit) option;
  scroll : (unit -> unit) option;
}

type tag = Text of Codemirror_ml_state.Utf16.t | Element of string
type box = { left : float; top : float; right : float; bottom : float }
type measured = { box : box; parent : box; space : box; by_id : string -> box option }
type position = { class_name : string option; style : string option }

type node = {
  key : string option;
  tag : tag;
  attrs : View_attributes.t;
  handlers : handlers;
  focus : bool;
  reveal : bool;
  anchor : int option;
  position : (measured -> position) option;
  children : node list;
}

let no_handlers =
  { click = None; mouse_down = None; keydown = None; mouse_enter = None;
    mouse_leave = None; mouse_move = None; scroll = None }

let text16 text =
  { key = None; tag = Text text; attrs = []; handlers = no_handlers; focus = false; reveal = false;
    anchor = None; position = None; children = [] }

let text value = text16 (Codemirror_ml_state.Utf16.of_utf8 value)

let element ?key ?(attrs = []) ?on_click ?on_mouse_down ?on_keydown
    ?on_mouse_enter ?on_mouse_leave ?on_mouse_move ?on_scroll
    ?(focus = false) ?(reveal = false)
    ?anchor ?position tag children =
  let handlers =
    { click = on_click; mouse_down = on_mouse_down; keydown = on_keydown;
      mouse_enter = on_mouse_enter; mouse_leave = on_mouse_leave;
      mouse_move = on_mouse_move; scroll = on_scroll }
  in
  { key; tag = Element tag; attrs; handlers; focus; reveal; anchor; position; children }

type t = { key : string; slot : slot; content : node; anchor_id : string option }
let make ~key ?anchor_id slot content = { key; slot; content; anchor_id }

let place_tooltip anchor ~viewport ~target ~width ~height =
  if target.bottom < viewport.top || target.top > viewport.bottom
     || target.right < viewport.left || target.left > viewport.right then None
  else
    let gap = if anchor.arrow then 7. else 0. in
    let available_above = target.top -. viewport.top -. gap
    and available_below = viewport.bottom -. target.bottom -. gap in
    let above =
      if anchor.strict_side then anchor.above
      else if anchor.above then height <= available_above || available_above >= available_below
      else height > available_below && available_above > available_below
    in
    let height = min height (max 0. (if above then available_above else available_below)) in
    let left = max viewport.left (min target.left (viewport.right -. width)) in
    let top = if above then target.top -. gap -. height else target.bottom +. gap in
    Some ({ left; top; right = left +. width; bottom = top +. height }, above)

module Retained = struct
  type 'node ops = {
    create : tag -> 'node;
    text : 'node -> Codemirror_ml_state.Utf16.t -> unit;
    attributes : 'node -> previous:View_attributes.t -> View_attributes.t -> unit;
    handlers : 'node -> handlers -> (unit -> unit);
    insert : parent:'node -> before:'node option -> 'node -> unit;
    detach : 'node -> unit;
    release : 'node -> unit;
    focus : 'node -> unit;
    reveal : 'node -> unit;
  }

  type 'node entry = {
    handle : 'node;
    mutable old : node;
    mutable unsubscribe : unit -> unit;
    mutable children : 'node entry list;
    mutable index : int;
    mutable positioned : View_attributes.t;
    mutable needs_position : bool;
  }

  type 'node t = {
    ops : 'node ops;
    root : 'node;
    mutable children : 'node entry list;
    mutable last : node list;
  }

  let create ops root = { ops; root; children = []; last = [] }
  let root t = t.root

  let rec remove ops entry =
    entry.unsubscribe ();
    List.iter (remove ops) entry.children;
    ops.detach entry.handle;
    ops.release entry.handle

  let same_tag a b =
    match a, b with
    | Text _, Text _ -> true
    | Element a, Element b -> String.equal a b
    | _ -> false

  let same_handler lhs rhs =
    match lhs, rhs with
    | Some a, Some b -> a == b
    | None, None -> true
    | _ -> false

  let same_handlers a b =
    a == b
    || same_handler a.click b.click
       && same_handler a.mouse_down b.mouse_down
       && same_handler a.keydown b.keydown
       && same_handler a.mouse_enter b.mouse_enter
       && same_handler a.mouse_leave b.mouse_leave
       && same_handler a.mouse_move b.mouse_move
       && same_handler a.scroll b.scroll

  let rec reconcile ops parent entries nodes focus reveal =
    if entries = [] && nodes = [] then []
    else
    let keyed = Hashtbl.create (List.length entries) in
    List.iteri (fun index entry ->
        entry.index <- index;
        Option.iter (fun key -> Hashtbl.replace keyed key entry) entry.old.key)
      entries;
    let remaining = ref entries in
    let next_unkeyed () =
      let rec pop = function
        | [] -> remaining := []; None
        | entry :: tail ->
            if Option.is_some entry.old.key then pop tail
            else (remaining := tail; Some entry)
      in
      pop !remaining
    in
    let used = Array.make (List.length entries) false in
    let next =
      List.map (fun (node : node) ->
          let previous =
            match node.key with
            | None -> next_unkeyed ()
            | Some key ->
                let entry = Hashtbl.find_opt keyed key in
                Hashtbl.remove keyed key;
                entry
          in
          match previous with
          | Some entry when same_tag entry.old.tag node.tag ->
              used.(entry.index) <- true;
              update_entry ops focus reveal entry node;
              entry
          | _ ->
              let handle = ops.create node.tag in
              if node.attrs <> [] then ops.attributes handle ~previous:[] node.attrs;
              let unsubscribe = ops.handlers handle node.handlers in
              let children = reconcile ops handle [] node.children focus reveal in
              if node.focus then focus := Some handle;
              if node.reveal then reveal := Some handle;
              { handle; old = node; children; unsubscribe; index = -1;
                positioned = node.attrs; needs_position =
                   Option.is_some node.position || List.exists (fun e -> e.needs_position) children })
        nodes
    in
    List.iter (fun entry -> if not used.(entry.index) then remove ops entry) entries;
    let expected = ref (Array.length used - 1) in
    let before = ref None in
    List.iter (fun entry ->
        while !expected >= 0 && not used.(!expected) do decr expected done;
        if entry.index >= 0 && entry.index = !expected then decr expected
        else (
          ops.insert ~parent ~before:!before entry.handle;
          if entry.index >= 0 then used.(entry.index) <- false);
        before := Some entry.handle)
      (List.rev next);
    next

  and update_entry ops focus reveal entry node =
    let old = entry.old in
    if old != node then (
      (match old.tag, node.tag with
      | Text a, Text b when not (Codemirror_ml_state.Utf16.equal a b) ->
          ops.text entry.handle b
      | _ -> ());
      if old.attrs <> node.attrs || Option.is_none node.position then (
        if entry.positioned <> node.attrs then
          ops.attributes entry.handle ~previous:entry.positioned node.attrs;
        entry.positioned <- node.attrs);
      if not (same_handlers old.handlers node.handlers) then (
        entry.unsubscribe ();
        entry.unsubscribe <- ops.handlers entry.handle node.handlers);
      if old.children != node.children then
        entry.children <- reconcile ops entry.handle entry.children node.children focus reveal;
      if node.focus && not old.focus then focus := Some entry.handle;
      if node.reveal && not old.reveal then reveal := Some entry.handle;
      entry.needs_position <-
        Option.is_some node.position || List.exists (fun e -> e.needs_position) entry.children;
      entry.old <- node)

  let update t nodes =
    if t.last == nodes then false
    else (
      let focus = ref None and reveal = ref None in
      t.children <- reconcile t.ops t.root t.children nodes focus reveal;
      t.last <- nodes;
      Option.iter t.ops.focus !focus;
      Option.iter t.ops.reveal !reveal;
      true)

  let clear t = ignore (update t [])

  let iter_anchors t f =
    let rec run entry =
      Option.iter (f entry.handle) entry.old.anchor;
      List.iter run entry.children
    in
    List.iter run t.children

  let rec find_id id = function
    | [] -> None
    | entry :: rest ->
        if List.assoc_opt "id" entry.old.attrs = Some id then Some entry.handle
        else
          match find_id id entry.children with
          | None -> find_id id rest
          | some -> some

  let by_id t id = find_id id t.children

  let position t ~space ~bounds =
    let rec collect parent pending entry =
      if not entry.needs_position then pending
      else
        let pending =
          match entry.old.position with
          | None -> pending
          | Some place ->
              (match bounds entry.handle, bounds parent with
              | Some box, Some parent ->
                  let answer =
                    place { box; parent; space;
                            by_id = (fun id -> Option.bind (by_id t id) bounds) }
                  in
                  let attrs =
                    View_attributes.combine ~base:entry.old.attrs
                      [List.filter_map Fun.id
                        [Option.map (fun class_name -> "class", class_name) answer.class_name;
                         Option.map (fun css -> "style", css) answer.style]]
                  in
                  if attrs = entry.positioned then pending else (entry, attrs) :: pending
              | _ -> pending)
        in
        List.fold_left (collect entry.handle) pending entry.children
    in
    List.fold_left (collect t.root) [] t.children
    |> List.iter (fun (entry, attrs) ->
        t.ops.attributes entry.handle ~previous:entry.positioned attrs;
        entry.positioned <- attrs)
end

module Mounts = struct
  type overlay = t
  type 'node mounted = { tree : 'node Retained.t; slot : slot; content : node }
  type 'node t = {
    ops : 'node Retained.ops;
    mount : slot -> 'node;
    layout : key:string -> slot -> 'node Retained.t -> anchor_node:'node option -> unit;
    mounted : (string, 'node mounted) Hashtbl.t;
  }

  let create_keyed ops ~mount ~layout =
    { ops; mount; layout; mounted = Hashtbl.create 4 }

  let create ops ~mount ~layout =
    create_keyed ops ~mount ~layout:(fun ~key:_ -> layout)

  let same_slot a b =
    match a, b with
    | Tooltip _, Tooltip _ -> true
    | Panel a, Panel b -> a = b
    | Gutter a, Gutter b -> a = b
    | _ -> false

  let remove t mounted =
    Retained.clear mounted.tree;
    let root = Retained.root mounted.tree in
    t.ops.detach root;
    t.ops.release root

  let update t overlays =
    let live = Hashtbl.create (List.length overlays) in
    let changed = ref false in
    let laid_out = List.filter_map (fun ({ key; slot; content; anchor_id } : overlay) ->
        if not (Hashtbl.mem live key) then (
          Hashtbl.add live key ();
          let old = Hashtbl.find_opt t.mounted key in
          let tree, previous =
            match old with
            | Some old when same_slot old.slot slot -> old.tree, Some old.content
            | _ ->
                Option.iter (remove t) old;
                changed := true;
                Retained.create t.ops (t.mount slot), None
          in
          (match previous with
          | Some previous when previous == content -> ()
          | _ -> changed := Retained.update tree [content] || !changed);
          Hashtbl.replace t.mounted key { tree; slot; content };
          Some (key, slot, tree, anchor_id))
        else None)
      overlays in
    let abandoned =
      Hashtbl.fold (fun key mounted acc ->
          if Hashtbl.mem live key then acc else (key, mounted) :: acc)
        t.mounted []
    in
    List.iter (fun (key, mounted) -> Hashtbl.remove t.mounted key; remove t mounted)
      abandoned;
    let find_anchor id =
      List.find_map (fun (_, _, tree, _) -> Retained.by_id tree id) laid_out
    in
    List.iter (fun (key, slot, tree, _) -> match slot with
        | Tooltip _ -> ()
        | _ -> t.layout ~key slot tree ~anchor_node:None) laid_out;
    List.iter (fun (key, slot, tree, anchor_id) -> match slot with
        | Tooltip _ -> t.layout ~key slot tree ~anchor_node:(Option.bind anchor_id find_anchor)
        | _ -> ()) laid_out;
    !changed || abandoned <> []

  let roots t =
    Hashtbl.fold (fun _ mounted acc -> Retained.root mounted.tree :: acc) t.mounted []

  let by_id t id =
    Hashtbl.to_seq_values t.mounted
    |> Seq.find_map (fun mounted -> Retained.by_id mounted.tree id)

  let clear t = ignore (update t [])
end
