(* Based on CodeMirror view 6.44.2 src/docview.ts and src/buildtile.ts.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others, MIT license. *)

module State = Codemirror_ml_state
module Text = State.Text
module Change_desc = State.Change_desc
module Widget = Decoration.Widget

type 'node host = {
  key : 'node -> int;
  create_node : Tile.content -> 'node;
  update_node : 'node -> Tile.content -> unit;
  set_children : 'node -> 'node list -> unit;
  mount_widget : block:bool -> Widget.t -> 'node;
  update_widget : 'node -> previous:Widget.t -> Widget.t -> bool;
  destroy_widget : 'node -> Widget.t -> unit;
}

type input = {
  doc : Text.t;
  ranges : (int * int) list;
  decorations : Decoration.set list;
  wrappers : Tile.Block_wrapper.set list;
  plain : bool;
  composition : (int * int * int * int) option;
}

type 'node t = {
  host : 'node host;
  root : 'node;
  mutable tiles : 'node Tile.t list;
  mutable index : 'node Doc_view_index.t;
  mutable handles : (int, 'node Tile.t) Hashtbl.t;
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
    handles = Hashtbl.create 16;
    widgets = Hashtbl.create 8;
    previous = None;
    busy = false;
    destroyed = false;
  }

let tiles t = t.tiles
let resolve_block t = Doc_view_index.resolve_block t.index
let resolve t = Doc_view_index.resolve t.index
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
    match Hashtbl.find_opt pool (pos, category) with
    | None -> None
    | Some bucket ->
        select bucket (fun old ->
            reserved <> Some (t.host.key (Tile.handle old)) && predicate old)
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

let sync t pool handles composition plans =
  let reserved =
    Option.map (fun (_, _, node, _) -> t.host.key node) composition
  in
  let rec mount adoption (plan : Tile.plan) =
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
    let children = mount_children handle plan.children in
    (if has_children plan.content then
       let before =
         match previous with None -> [] | Some tile -> Tile.children tile
       in
       if not (equal_children t.host before children) then
         t.host.set_children handle (List.map Tile.handle children));
    let tile = Tile.Internal.mount plan ~handle ~children in
    if Hashtbl.mem handles key || key = t.host.key t.root then
      invalid_arg "Doc_view: host returned a duplicate live handle";
    Hashtbl.add handles key tile;
    tile
  and mount_children parent plans =
    match composition with
    | Some (from, to_, node, expected_parent)
      when t.host.key parent = t.host.key expected_parent ->
        List.concat_map
          (fun (plan : Tile.plan) ->
            match plan.content with
            | Tile.Text text when plan.from <= from && to_ <= plan.to_ ->
                let part start stop =
                  {
                    plan with
                    from = start;
                    to_ = stop;
                    content =
                      Tile.Text
                        (State.Utf16.sub text (start - plan.from) (stop - start));
                  }
                in
                let after =
                  if to_ = plan.to_ then []
                  else [ mount None (part to_ plan.to_) ]
                in
                let pinned = mount (Some node) (part from to_) :: after in
                if from = plan.from then pinned
                else mount None (part plan.from from) :: pinned
            | _ -> [ mount None plan ])
          plans
    | _ -> List.map (mount None) plans
  in
  mount_children t.root plans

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
  Hashtbl.clear t.handles;
  t.previous <- None;
  let widgets = Hashtbl.to_seq t.widgets |> List.of_seq in
  protect
    ~finally:(fun () -> dispose t widgets)
    (fun () -> t.host.set_children t.root [])

let same_input (a : input) (b : input) =
  a.doc == b.doc && a.ranges = b.ranges
  && a.composition = b.composition
  && ((a.plain && b.plain)
     || List.equal ( == ) a.decorations b.decorations
        && List.equal ( == ) a.wrappers b.wrappers)

type 'node work = {
  before_rev : 'node Tile.t list;
  replaced : 'node Tile.t list;
  after : 'node Tile.t list;
  plans : Tile.plan list;
}

(* With no decoration spans or wrappers, every physical line break resets the
   window builder. Splice at unchanged breaks so the prefix and suffix keep
   their complete line subtrees. Absolute tile positions limit suffix reuse
   to edits that leave the suffix unshifted. *)
let plain_update previous input edits tiles =
  match (previous, input.ranges, Array.length edits) with
  | ( Some { plain = true; ranges = [ (old_from, old_to) ]; _ },
      [ (from, to_) ],
      n )
    when input.plain && from = old_from && n > 0 ->
      let first = edits.(0) and last = edits.(n - 1) in
      if first.from_a < from || last.to_a > old_to || last.to_b > to_ then None
      else
        let rec prefix before_rev start = function
          | tile :: rest
            when Tile.break_after tile && Tile.to_ tile < first.from_a ->
              prefix (tile :: before_rev) (Tile.to_ tile + 1) rest
          | rest -> (before_rev, start, rest)
        in
        let leading, old_window =
          match tiles with
          | tile :: rest when Tile.from tile < from -> ([ tile ], rest)
          | _ -> ([], tiles)
        in
        let before_rev, start, rest = prefix leading from old_window in
        let rec suffix replaced_rev = function
          | tile :: _ as after
            when Tile.from tile > last.to_a && Tile.to_ tile <= old_to ->
              (List.rev replaced_rev, after)
          | tile :: rest -> suffix (tile :: replaced_rev) rest
          | [] -> (rest, [])
        in
        let replaced, after =
          if old_to = to_ && last.to_a = last.to_b then suffix [] rest
          else (rest, [])
        in
        if start = from && after = [] then None
        else
          let stop =
            match after with tile :: _ -> Tile.from tile | [] -> to_
          in
          let trailing_line = after = [] in
          let plans =
            Build_tile.window ~trailing_line ~doc:input.doc ~decorations:[]
              ~from:start ~to_:stop ()
          in
          let plans =
            if trailing_line then
              plans @ Build_tile.gap ~from:to_ ~to_:(Text.length input.doc)
            else plans
          in
          Some { before_rev; replaced; after; plans }
  | _ -> None

let index_retained host handles =
  let rec index tile =
    Hashtbl.add handles (host.key (Tile.handle tile)) tile;
    List.iter index (Tile.children tile)
  in
  List.iter index

let update t ?changes ?(block_wrappers = []) ?allow_block ?composition ~doc
    ~ranges ~decorations () =
  if t.busy || t.destroyed then invalid_arg "Doc_view.update: unavailable view";
  let length = Text.length doc in
  let ranges = Build_tile.normalize ~length ranges in
  (* Decoration constructors canonicalize empty sets to [Decoration.none]. *)
  let plain =
    List.for_all (fun set -> set == Decoration.none) decorations
    && List.for_all State.Range_set.is_empty block_wrappers
  in
  let identity =
    Option.map
      (fun (from, to_, node, parent) ->
        (from, to_, t.host.key node, t.host.key parent))
      composition
  in
  let input =
    {
      doc;
      ranges;
      decorations;
      wrappers = block_wrappers;
      plain;
      composition = identity;
    }
  in
  (match (t.previous, changes) with
  | Some before, Some changes
    when Change_desc.length changes <> Text.length before.doc
         || Change_desc.new_length changes <> length ->
      invalid_arg "Doc_view.update: change lengths do not match the documents"
  | _ -> ());
  if
    (Option.is_some allow_block && not plain)
    || not (Option.fold ~none:false ~some:(same_input input) t.previous)
  then (
    t.busy <- true;
    protect
      ~finally:(fun () -> t.busy <- false)
      (fun () ->
        let edits = edits changes in
        let work =
          let previous =
            match t.previous with
            | Some previous
              when Option.is_some previous.composition
                   && Option.is_none identity ->
                None
            | previous -> previous
          in
          match plain_update previous input edits t.tiles with
          | Some work -> work
          | None ->
              let plans =
                Build_tile.build ~block_wrappers ?allow_block ~doc ~decorations
                  ~ranges ()
              in
              { before_rev = []; replaced = t.tiles; after = []; plans }
        in
        let pool = candidates edits work.replaced in
        let handles = Hashtbl.create (Hashtbl.length t.handles) in
        index_retained t.host handles work.before_rev;
        index_retained t.host handles work.after;
        let next =
          try
            let dirty = sync t pool handles composition work.plans in
            let next = List.rev_append work.before_rev (dirty @ work.after) in
            if not (equal_children t.host t.tiles next) then
              t.host.set_children t.root (List.map Tile.handle next);
            next
          with exn ->
            (try clear t with _ -> ());
            raise exn
        in
        let removed = dropped_widgets t work.replaced (Hashtbl.mem handles) in
        t.tiles <- next;
        t.index <- Doc_view_index.build next;
        t.handles <- handles;
        t.previous <- Some input;
        dispose t removed))

let destroy t =
  if t.busy then invalid_arg "Doc_view.destroy: update in progress";
  if not t.destroyed then (
    t.destroyed <- true;
    let widgets = dropped_widgets t t.tiles (fun _ -> false) in
    t.tiles <- [];
    t.index <- Doc_view_index.empty ();
    Hashtbl.clear t.handles;
    t.previous <- None;
    protect
      ~finally:(fun () -> dispose t widgets)
      (fun () -> t.host.set_children t.root []))
