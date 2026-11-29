type anchor = { pos : int; above : bool; strict_side : bool; arrow : bool }
type slot = Tooltip of anchor | Panel of [ `Top | `Bottom ] | Gutter of [ `Before | `After ]

type handlers = {
  click : (unit -> bool) option;
  mouse_down : (unit -> bool) option;
  keydown : (Keymap.event -> bool) option;
  mouse_enter : (unit -> unit) option;
  mouse_leave : (unit -> unit) option;
}

type tag = Text of Codemirror_ml_state.Utf16.t | Element of string

type node = {
  key : string option;
  tag : tag;
  attrs : View_attributes.t;
  handlers : handlers;
  focus : bool;
  anchor : int option;
  children : node list;
}

let no_handlers =
  { click = None; mouse_down = None; keydown = None; mouse_enter = None; mouse_leave = None }

let text16 text =
  { key = None; tag = Text text; attrs = []; handlers = no_handlers; focus = false;
    anchor = None; children = [] }

let text value = text16 (Codemirror_ml_state.Utf16.of_utf8 value)

let element ?key ?(attrs = []) ?on_click ?on_mouse_down ?on_keydown
    ?on_mouse_enter ?on_mouse_leave ?(focus = false) ?anchor tag children =
  let handlers =
    { click = on_click; mouse_down = on_mouse_down; keydown = on_keydown;
      mouse_enter = on_mouse_enter; mouse_leave = on_mouse_leave }
  in
  { key; tag = Element tag; attrs; handlers; focus; anchor; children }

type t = { key : string; slot : slot; content : node }
let make ~key slot content = { key; slot; content }

type box = { left : float; top : float; right : float; bottom : float }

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
  }

  type 'node entry = {
    handle : 'node;
    mutable old : node;
    mutable unsubscribe : unit -> unit;
    mutable children : 'node entry list;
    mutable index : int;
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

  let rec reconcile ops parent entries nodes focus =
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
              update_entry ops focus entry node;
              entry
          | _ ->
              let handle = ops.create node.tag in
              if node.attrs <> [] then ops.attributes handle ~previous:[] node.attrs;
              let unsubscribe = ops.handlers handle node.handlers in
              let children = reconcile ops handle [] node.children focus in
              if node.focus then focus := Some handle;
              { handle; old = node; children; unsubscribe; index = -1 })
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

  and update_entry ops focus entry node =
    let old = entry.old in
    if old != node then (
      (match old.tag, node.tag with
      | Text a, Text b when not (Codemirror_ml_state.Utf16.equal a b) ->
          ops.text entry.handle b
      | _ -> ());
      if old.attrs <> node.attrs then
        ops.attributes entry.handle ~previous:old.attrs node.attrs;
      if not (same_handlers old.handlers node.handlers) then (
        entry.unsubscribe ();
        entry.unsubscribe <- ops.handlers entry.handle node.handlers);
      if old.children != node.children then
        entry.children <- reconcile ops entry.handle entry.children node.children focus;
      if node.focus && not old.focus then focus := Some entry.handle;
      entry.old <- node)

  let update t nodes =
    if t.last == nodes then false
    else (
      let focus = ref None in
      t.children <- reconcile t.ops t.root t.children nodes focus;
      t.last <- nodes;
      Option.iter t.ops.focus !focus;
      true)

  let clear t = ignore (update t [])

  let iter_anchors t f =
    let rec run entry =
      Option.iter (f entry.handle) entry.old.anchor;
      List.iter run entry.children
    in
    List.iter run t.children
end
