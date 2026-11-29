(* Based on CodeMirror view 6.44.2 src/docview.ts and src/buildtile.ts.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others, MIT license. *)

module State = Codemirror_ml_state
module Text = State.Text
module Change_desc = State.Change_desc
module Range_set = State.Range_set
module Widget = Decoration.Widget
module Index = Doc_view_index

type scope = { from : int; to_ : int; window : bool }
type 'node part = { scope : scope; entries : 'node Index.entry list }

type 'node host = {
  key : 'node -> int;
  create_node : Tile.content -> 'node;
  update_node : 'node -> Tile.content -> unit;
  set_children : 'node -> 'node list -> unit;
  mount_widget : block:bool -> Widget.t -> 'node;
  update_widget : 'node -> previous:Widget.t -> Widget.t -> bool;
  destroy_widget : 'node -> Widget.t -> unit;
}

type 'node composition = {
  from : int;
  to_ : int;
  text : 'node;
  line : 'node;
  marks : (Decoration.t * 'node) list;
}

type input = {
  doc : Text.t;
  ranges : (int * int) list;
  decorations : Decoration.set list;
  wrappers : Tile.Block_wrapper.set list;
  blocked_sources : int list;
  composition : (int * int * int list) option;
}

type 'node t = {
  host : 'node host;
  root : 'node;
  mutable tiles : 'node Tile.t list;
  mutable index : 'node Index.t;
  mutable parts : 'node part list;
  handles : (int, 'node Tile.t) Hashtbl.t;
  widgets : (int, 'node * Widget.t) Hashtbl.t;
  mutable previous : input option;
  mutable busy : bool;
  mutable destroyed : bool;
}

type 'node target = 'node Doc_view_index.target = {
  tile : 'node Tile.t;
  offset : int;
}

let create host ~root =
  {
    host;
    root;
    tiles = [];
    index = Doc_view_index.empty ();
    parts = [];
    handles = Hashtbl.create 16;
    widgets = Hashtbl.create 8;
    previous = None;
    busy = false;
    destroyed = false;
  }

let tiles t = t.tiles
let first_block t = Doc_view_index.first_block t.index
let resolve_block t = Doc_view_index.resolve_block t.index
let resolve t ~pos ~side = Doc_view_index.resolve t.index ~pos ~side ()

let resolve_coordinates t ~on_same_line ~pos ~side =
  Doc_view_index.resolve t.index ~on_same_line ~pos ~side ()

let find_handle t node = Hashtbl.find_opt t.handles (t.host.key node)

type edit = { from_a : int; to_a : int; from_b : int; to_b : int }

let edits changes =
  let reversed = ref [] in
  Option.iter
    (fun changes ->
      Change_desc.iter_changed_ranges changes (fun from_a to_a from_b to_b ->
          reversed := { from_a; to_a; from_b; to_b } :: !reversed))
    changes;
  Array.of_list (List.rev !reversed)

(* A single index avoids walking the full changeset for every visible tile.
   Both anchors are useful around insertions or removed boundaries. *)
let anchors edits pos =
  let rec search low high =
    if low = high then low
    else
      let mid = low + ((high - low) / 2) in
      if edits.(mid).to_a < pos then search (mid + 1) high else search low mid
  in
  let index = search 0 (Array.length edits) in
  if index = Array.length edits then
    let shift =
      if index = 0 then 0 else edits.(index - 1).to_b - edits.(index - 1).to_a
    in
    (pos + shift, pos + shift)
  else
    let edit = edits.(index) in
    if pos < edit.from_a then
      let shift = edit.from_b - edit.from_a in
      (pos + shift, pos + shift)
    else if pos = edit.to_a && edit.from_a < pos then (edit.to_b, edit.to_b)
    else (edit.from_b, edit.to_b)

type 'node candidate = { old : 'node Tile.t; mutable used : bool }

let candidates edits tiles =
  let table = Hashtbl.create 32 in
  let push key entry =
    match Hashtbl.find_opt table key with
    | Some bucket -> bucket := entry :: !bucket
    | None -> Hashtbl.add table key (ref [ entry ])
  in
  let rec collect tile =
    let category = Tile.Internal.category (Tile.content tile) in
    let left, right = anchors edits (Tile.from tile) in
    let entry = { old = tile; used = false } in
    push (left, category) entry;
    if right <> left then push (right, category) entry;
    List.iter collect (Tile.children tile)
  in
  List.iter collect tiles;
  Hashtbl.iter (fun _ bucket -> bucket := List.rev !bucket) table;
  table

let custom = function
  | Tile.Widget { value = Some value; _ } -> Some value
  | _ -> None

let block_widget = function Tile.Widget { block; _ } -> block | _ -> false

let compatible (old : Tile.content) (next : Tile.content) =
  match (old, next) with
  | Tile.Mark _, Mark _ | Block_wrapper _, Block_wrapper _ ->
      Tile.Internal.content_equal old next
  | Widget _, Widget _ ->
      Option.is_none (custom old) && Option.is_none (custom next)
  | _ -> true

let has_children : Tile.content -> bool = function
  | Line _ | Mark _ | Block_wrapper _ -> true
  | _ -> false

let select bucket try_entry =
  let rec scan reversed budget = function
    | [] ->
        bucket := List.rev reversed;
        None
    | { used = true; _ } :: rest -> scan reversed budget rest
    | rest when budget = 0 ->
        bucket := List.rev_append reversed rest;
        None
    | entry :: rest ->
        if try_entry entry.old then (
          entry.used <- true;
          bucket := List.rev_append reversed rest;
          Some entry.old)
        else scan (entry :: reversed) (budget - 1) rest
  in
  (* The upstream rebuild cache looks at up to six candidates of a kind.
     Bound the work when a source supplies many zero-width tiles at one offset. *)
  scan [] 6 !bucket

let find_candidate t pool ~reserved (plan : Tile.plan) =
  let next = plan.content in
  let category = Tile.Internal.category next in
  let at pos predicate =
    match (Hashtbl.find_opt pool (pos, category), reserved) with
    | None, _ -> None
    | Some bucket, [] -> select bucket predicate
    | Some bucket, _ ->
        select bucket (fun old ->
            (not (List.mem (t.host.key (Tile.handle old)) reserved))
            && predicate old)
  in
  let next_widget = custom next in
  let equal old =
    match (custom (Tile.content old), next_widget) with
    | Some previous, Some value ->
        Bool.equal (block_widget (Tile.content old)) (block_widget next)
        && Widget.equal previous value
    | _ -> Tile.Internal.content_equal (Tile.content old) next
  in
  let update old =
    match (custom (Tile.content old), next_widget) with
    | Some previous, Some value
      when Bool.equal (block_widget (Tile.content old)) (block_widget next)
           && Widget.same_family previous value ->
        t.host.update_widget (Tile.handle old) ~previous value
    | _ -> compatible (Tile.content old) next
  in
  let rec around radius predicate =
    if radius = 6 then None
    else
      match at (plan.from - radius) predicate with
      | Some _ as found -> found
      | None -> (
          match at (plan.from + radius) predicate with
          | Some _ as found -> found
          | None -> around (radius + 1) predicate)
  in
  match at plan.from equal with
  | Some _ as found -> found
  | None -> (
      match next_widget with
      | Some _ -> (
          match around 1 equal with
          | Some _ as found -> found
          | None -> (
              match at plan.from update with
              | Some _ as found -> found
              | None -> around 1 update))
      | None -> (
          match at plan.from update with
          | Some _ as found -> found
          | None -> (
              (* Nearby fallback is useful for buffers and marks that move
                 across an edit; keep line/text handles tied to their anchors. *)
              match next with
              | Tile.Buffer _ | Mark _ | Block_wrapper _ -> around 1 update
              | _ -> None)))

let equal_children host a b =
  List.equal
    (fun a b -> host.key (Tile.handle a) = host.key (Tile.handle b))
    a b

let composition_adoptions composition plans =
  let within (plan : Tile.plan) =
    plan.from <= composition.from && plan.to_ >= composition.to_
  in
  let rec inline marks (plan : Tile.plan) =
    match (plan.content, marks) with
    | Tile.Text _, []
      when plan.from = composition.from && plan.to_ = composition.to_ ->
        Some [ (plan, composition.text) ]
    | Tile.Mark actual, (mark, node) :: rest
      when within plan && Decoration.equal actual mark ->
        List.find_map (inline rest) plan.children
        |> Option.map (fun path -> (plan, node) :: path)
    | _ -> None
  in
  let marks = List.rev composition.marks in
  let rec block (plan : Tile.plan) =
    if not (within plan) then None
    else
      match plan.content with
      | Tile.Line _ ->
          List.find_map (inline marks) plan.children
          |> Option.map (fun path -> (plan, composition.line) :: path)
      | Tile.Block_wrapper _ -> List.find_map block plan.children
      | _ -> None
  in
  List.find_map block plans |> Option.value ~default:[]

let sync t pool ~available handles ~reserved adoptions plans =
  let adoptions = ref adoptions in
  let rec mount (plan : Tile.plan) =
    let adoption =
      match !adoptions with
      | (pinned, node) :: rest when pinned == plan ->
          adoptions := rest;
          Some node
      | _ -> None
    in
    let previous =
      if Option.is_some adoption then None
      else find_candidate t pool ~reserved plan
    in
    let widget = custom plan.content in
    let handle =
      match (adoption, previous, widget) with
      | Some node, _, _ -> node
      | None, Some previous, _ -> Tile.handle previous
      | None, None, Some widget ->
          t.host.mount_widget ~block:(block_widget plan.content) widget
      | None, None, None -> t.host.create_node plan.content
    in
    let key = t.host.key handle in
    Option.iter
      (fun widget -> Hashtbl.replace t.widgets key (handle, widget))
      widget;
    Option.iter
      (fun previous ->
        if
          Option.is_none widget
          && not
               (Tile.Internal.content_equal (Tile.content previous) plan.content)
        then t.host.update_node handle plan.content)
      previous;
    (match (adoption, plan.content) with
    | Some _, Tile.Line _ -> t.host.update_node handle plan.content
    | _ -> ());
    let children = List.map mount plan.children in
    (if has_children plan.content then
       let before =
         match previous with None -> [] | Some tile -> Tile.children tile
       in
       if not (equal_children t.host before children) then
         t.host.set_children handle (List.map Tile.handle children));
    let tile = Tile.Internal.mount plan ~handle ~children in
    if Hashtbl.mem handles key || key = t.host.key t.root || not (available key)
    then invalid_arg "Doc_view: host returned a duplicate live handle";
    Hashtbl.add handles key tile;
    tile
  in
  List.map mount plans

let dispose t removals =
  let first_error = ref None in
  List.iter
    (fun (key, (node, widget)) ->
      Hashtbl.remove t.widgets key;
      try t.host.destroy_widget node widget
      with exn -> if Option.is_none !first_error then first_error := Some exn)
    removals;
  Option.iter raise !first_error

let dropped_widgets t tiles retained =
  let rec collect reversed tile =
    let key = t.host.key (Tile.handle tile) in
    let reversed =
      match Hashtbl.find_opt t.widgets key with
      | Some widget when not (retained key) -> (key, widget) :: reversed
      | _ -> reversed
    in
    List.fold_left collect reversed (Tile.children tile)
  in
  List.rev (List.fold_left collect [] tiles)

(* Melange does not implement the backtrace primitives used by Fun.protect. *)
let protect ~finally run =
  match run () with
  | value ->
      finally ();
      value
  | exception exn ->
      finally ();
      raise exn

let clear t =
  t.tiles <- [];
  t.index <- Doc_view_index.empty ();
  t.parts <- [];
  Hashtbl.clear t.handles;
  t.previous <- None;
  let widgets = Hashtbl.to_seq t.widgets |> List.of_seq in
  protect
    ~finally:(fun () -> dispose t widgets)
    (fun () -> t.host.set_children t.root [])

let same_input (a : input) (b : input) =
  a.doc == b.doc && a.ranges = b.ranges
  && a.composition = b.composition
  && a.blocked_sources = b.blocked_sources
  && List.equal ( == ) a.decorations b.decorations
  && List.equal ( == ) a.wrappers b.wrappers

let iter_sources empty old next f =
  let rec loop a b =
    match (a, b) with
    | [], [] -> ()
    | old :: a, next :: b ->
        if old != next then f old next;
        loop a b
    | old :: a, [] ->
        if old != empty then f old empty;
        loop a []
    | [], next :: b ->
        if empty != next then f empty next;
        loop [] b
  in
  loop old next

let wrapper_changes diff before after add =
  let module Cursor = Range_set.Cursor in
  let a = Range_set.iter before and b = Range_set.iter after in
  let old_length = Change_desc.length diff in
  let old_range () =
    match Cursor.current a with
    | Some range when range.from <= old_length ->
        Some
          ( Change_desc.map_pos diff ~assoc:(-1) range.from,
            Change_desc.map_pos diff ~assoc:1 (min old_length range.to_),
            range.value )
    | _ -> None
  in
  let same a b =
    let rank value =
      Tile.Block_wrapper.rank (State.Range_value.payload value)
    in
    a == b || (State.Range_value.equal a b && rank a = rank b)
  in
  let rec compare () =
    match (old_range (), Cursor.current b) with
    | None, None -> ()
    | Some (from, to_, _), None ->
        add from to_;
        Cursor.next a;
        compare ()
    | None, Some range ->
        add range.from range.to_;
        Cursor.next b;
        compare ()
    | Some (from, to_, value), Some range ->
        if from < range.from then (
          add from to_;
          Cursor.next a)
        else if from > range.from then (
          add range.from range.to_;
          Cursor.next b)
        else (
          if to_ <> range.to_ || not (same value range.value) then
            add from (max to_ range.to_);
          Cursor.next a;
          Cursor.next b);
        compare ()
  in
  compare ()

let dirty_ranges old input diff edits =
  let ranges = ref [] in
  let add from to_ = ranges := (from, to_) :: !ranges in
  Array.iter (fun edit -> add edit.from_b edit.to_b) edits;
  Option.iter
    (fun (from, to_, _) ->
      add
        (Change_desc.map_pos diff ~assoc:(-1) from)
        (Change_desc.map_pos diff ~assoc:1 to_))
    old.composition;
  Option.iter (fun (from, to_, _) -> add from to_) input.composition;
  (* Tiles contain absolute offsets. Handles in shifted spans can be reused
     by the reconciliation cache, but the old tile records cannot. *)
  Change_desc.iter_gaps diff (fun from_a from_b length ->
      if from_a <> from_b then add from_b (from_b + length));
  let equal_value a b =
    let module Value = State.Range_value in
    (* Mark affinity controls nesting at points in other sources. Equal
       widget descriptions can keep their host node, but disposal still
       needs the current value. *)
    a == b
    || Value.start_side a = Value.start_side b
       && Value.end_side a = Value.end_side b
       && Value.equal a b
       && Option.equal ( == )
            (Decoration.widget_of (Value.payload a))
            (Decoration.widget_of (Value.payload b))
  in
  let compare_decorations before after =
    Range_set.compare ~equal_value
      ~old_sets:[ Decoration.indexed_ranges before ]
      ~new_sets:[ Decoration.indexed_ranges after ]
      ~text_diff:diff
      {
        compare_range = (fun from to_ _ _ -> add from to_);
        compare_point = (fun from to_ _ _ -> add from to_);
        bound_change = Some (fun pos -> add pos pos);
      }
  in
  iter_sources Decoration.none old.decorations input.decorations
    compare_decorations;
  (* Wrappers use their endpoints and rank to open and close tile scopes,
     even when adjacent ranges have equal attributes. Compare the raw scopes
     rather than the coverage produced by a range-set sweep. *)
  iter_sources Range_set.empty old.wrappers input.wrappers (fun before after ->
      wrapper_changes diff before after add);
  let rec merge rev = function
    | [] -> Array.of_list (List.rev rev)
    | (from, to_) :: rest -> (
        match rev with
        | (start, stop) :: tail when from <= stop ->
            merge ((start, max stop to_) :: tail) rest
        | _ -> merge ((from, to_) :: rev) rest)
  in
  merge [] (List.sort compare !ranges)

let clean ranges ~from ~to_ =
  let rec search low high =
    if low = high then low = Array.length ranges || fst ranges.(low) > to_
    else
      let mid = low + ((high - low) / 2) in
      if snd ranges.(mid) < from then search (mid + 1) high else search low mid
  in
  search 0 (Array.length ranges)

let scopes ~length ranges =
  let gap from to_ rev =
    if from < to_ then { from; to_; window = false } :: rev else rev
  in
  let rec scan pos rev = function
    | [] -> List.rev (gap pos length rev)
    | (from, to_) :: rest ->
        scan to_ ({ from; to_; window = true } :: gap pos from rev) rest
  in
  scan 0 [] ranges

type 'node piece = Keep of 'node Index.entry list | Draw of Tile.plan list
type 'node part_plan = { scope : scope; pieces : 'node piece list }

let plan_update input composition previous_parts dirty =
  let length = Text.length input.doc in
  let draw ~trailing_line ~from ~to_ =
    let allow_block rank = not (List.mem rank input.blocked_sources) in
    let composition =
      Option.bind composition (fun (active : _ composition) ->
          if from <= active.from && active.to_ <= to_ then
            Some (active.from, active.to_, List.map fst active.marks)
          else None)
    in
    Draw
      (Build_tile.window ~block_wrappers:input.wrappers ~allow_block
         ~trailing_line ?composition ~doc:input.doc
         ~decorations:input.decorations ~from ~to_ ())
  in
  let draw_scope scope =
    if scope.window then
      draw ~trailing_line:true ~from:scope.from ~to_:scope.to_
    else Draw (Build_tile.gap ~from:scope.from ~to_:scope.to_)
  in
  let replaced = ref [] in
  let drop entries =
    List.iter (fun entry -> replaced := Index.tile entry :: !replaced) entries
  in
  (* A line break consumed outside a wrapper resets all builder state. Keep
     wrapper roots atomic and never cut after one: its scope may continue at
     the boundary. Marks can cross a cut, since each line opens its own marks.
     Points at the cut are owned exclusively by the group on the right. *)
  let splice (scope : scope) (previous : _ part) =
    let rec scan ~start ~pending pieces group = function
      | [] ->
          finish ~start ~pending ~stop:previous.scope.to_ ~terminal:true pieces
            group []
      | entry :: rest -> (
          let tile = Index.tile entry in
          let group = entry :: group in
          let stop = Tile.to_ tile + 1 in
          match rest with
          | next :: _
            when Tile.break_after tile && Tile.from (Index.tile next) = stop ->
              finish ~start ~pending ~stop ~terminal:false pieces group rest
          | _ -> scan ~start ~pending pieces group rest)
    and finish ~start ~pending ~stop ~terminal pieces group rest =
      let keep =
        (if terminal then stop = scope.to_ else stop < scope.to_)
        && clean dirty ~from:start ~to_:stop
      in
      let pieces, pending =
        if keep then
          let pieces =
            if pending < start then
              draw ~trailing_line:false ~from:pending ~to_:start :: pieces
            else pieces
          in
          (Keep (List.rev group) :: pieces, stop)
        else (
          drop (List.rev group);
          (pieces, pending))
      in
      if terminal then
        List.rev
          (if keep then pieces
           else draw ~trailing_line:true ~from:pending ~to_:scope.to_ :: pieces)
      else scan ~start:stop ~pending pieces [] rest
    in
    scan ~start:scope.from ~pending:scope.from [] [] previous.entries
  in
  let key (scope : scope) = (scope.from, not scope.window) in
  let rec plan previous next rev =
    match (previous, next) with
    | [], [] -> List.rev rev
    | (part : _ part) :: rest, [] ->
        drop part.entries;
        plan rest [] rev
    | (part : _ part) :: rest, scope :: more ->
        let order = compare (key part.scope) (key scope) in
        if order < 0 then (
          drop part.entries;
          plan rest next rev)
        else if order > 0 then
          plan previous more ({ scope; pieces = [ draw_scope scope ] } :: rev)
        else
          let pieces =
            if
              part.scope.to_ = scope.to_
              && ((not scope.window)
                 || clean dirty ~from:scope.from ~to_:scope.to_)
            then [ Keep part.entries ]
            else if scope.window then splice scope part
            else (
              drop part.entries;
              [ draw_scope scope ])
          in
          plan rest more ({ scope; pieces } :: rev)
    | [], scope :: more ->
        plan [] more ({ scope; pieces = [ draw_scope scope ] } :: rev)
  in
  let planned = plan previous_parts (scopes ~length input.ranges) [] in
  (planned, List.rev !replaced)

let reconcile t composition edits planned replaced =
  let pool = candidates edits replaced in
  let retired = Hashtbl.create 16 and handles = Hashtbl.create 16 in
  let rec retire tile =
    Hashtbl.add retired (t.host.key (Tile.handle tile)) ();
    List.iter retire (Tile.children tile)
  in
  List.iter retire replaced;
  let available key =
    (not (Hashtbl.mem t.handles key)) || Hashtbl.mem retired key
  in
  let reserved =
    match composition with
    | None -> []
    | Some active ->
        List.map t.host.key
          (active.text :: active.line :: List.map snd active.marks)
  in
  let parts, entries, next =
    try
      let part { scope; pieces } =
        let entries =
          match pieces with
          | [ Keep entries ] -> entries
          | _ ->
              List.concat_map
                (function
                  | Keep entries -> entries
                  | Draw plans ->
                      let adoptions =
                        match composition with
                        | None -> []
                        | Some active -> composition_adoptions active plans
                      in
                      List.map Index.entry
                        (sync t pool ~available handles ~reserved adoptions
                           plans))
                pieces
        in
        ({ scope; entries } : _ part)
      in
      let parts = List.map part planned in
      let entries =
        List.concat_map (fun (part : _ part) -> part.entries) parts
      in
      let next = List.map Index.tile entries in
      if not (equal_children t.host t.tiles next) then
        t.host.set_children t.root (List.map Tile.handle next);
      (parts, entries, next)
    with exn ->
      (try clear t with _ -> ());
      raise exn
  in
  let removed = dropped_widgets t replaced (Hashtbl.mem handles) in
  Hashtbl.iter (fun key () -> Hashtbl.remove t.handles key) retired;
  Hashtbl.iter (Hashtbl.add t.handles) handles;
  t.tiles <- next;
  t.parts <- parts;
  t.index <- Index.build entries;
  removed

let update t ?changes ?(block_wrappers = []) ?allow_block ?composition ~doc
    ~ranges ~decorations () =
  if t.busy || t.destroyed then invalid_arg "Doc_view.update: unavailable view";
  t.busy <- true;
  protect
    ~finally:(fun () -> t.busy <- false)
    (fun () ->
      let length = Text.length doc in
      let ranges = Build_tile.normalize ~length ranges in
      (match (t.previous, changes) with
      | Some before, Some changes
        when Change_desc.length changes <> Text.length before.doc
             || Change_desc.new_length changes <> length ->
          invalid_arg
            "Doc_view.update: change lengths do not match the documents"
      | _ -> ());
      let blocked_sources =
        match allow_block with
        | None -> []
        | Some allow ->
            List.filter_map Fun.id
              (List.mapi
                 (fun rank set ->
                   if set != Decoration.none && not (allow rank) then Some rank
                   else None)
                 decorations)
      in
      let identity =
        Option.map
          (fun (active : _ composition) ->
            ( active.from,
              active.to_,
              List.map t.host.key
                (active.text :: active.line :: List.map snd active.marks) ))
          composition
      in
      let input =
        { doc; ranges; decorations; wrappers = block_wrappers;
          blocked_sources; composition = identity }
      in
      if not (Option.fold ~none:false ~some:(same_input input) t.previous) then (
        let edits = edits changes in
        let diff =
          match (t.previous, changes) with
          | Some old, Some diff when old.blocked_sources = blocked_sources ->
              Some (old, diff)
          | Some old, None
            when old.doc == doc && old.blocked_sources = blocked_sources ->
              Some (old, State.Change_set.desc (State.Change_set.empty length))
          | _ -> None
        in
        let planned, replaced =
          match diff with
          | Some (old, diff) ->
              plan_update input composition t.parts
                (dirty_ranges old input diff edits)
          | None ->
              let planned, _ = plan_update input composition [] [||] in
              (planned, t.tiles)
        in
        let unchanged =
          replaced = []
          && List.for_all
               (fun part ->
                 match part.pieces with [ Keep _ ] -> true | _ -> false)
               planned
        in
        let removed =
          if unchanged then [] else reconcile t composition edits planned replaced
        in
        t.previous <- Some input;
        dispose t removed))

let destroy t =
  if t.busy then invalid_arg "Doc_view.destroy: update in progress";
  if not t.destroyed then (
    t.destroyed <- true;
    let widgets = dropped_widgets t t.tiles (fun _ -> false) in
    t.tiles <- [];
    t.index <- Doc_view_index.empty ();
    t.parts <- [];
    Hashtbl.clear t.handles;
    t.previous <- None;
    protect
      ~finally:(fun () -> dispose t widgets)
      (fun () -> t.host.set_children t.root []))
