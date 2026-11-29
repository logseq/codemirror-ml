module Decoration = Codemirror_ml_view.Decoration
module Doc_view = Codemirror_ml_view.Doc_view
module Tile = Codemirror_ml_view.Tile

type ('custom, 'node) widgets = {
  mount : block:bool -> Decoration.Widget.t -> 'custom option;
  update :
    'node ->
    previous:Decoration.Widget.t ->
    Decoration.Widget.t ->
    'custom option;
  destroy : 'node -> Decoration.Widget.t -> unit;
}

type 'node handle = {
  key : int;
  node : 'node;
  mutable children : 'node handle list;
  mutable placement : Geometry.rect option;
  mutable widget_text : 'node option;
}

type ('custom, 'node) t = {
  host : ('custom, 'node) Host.t;
  view : 'node handle Doc_view.t;
  root : 'node handle;
  nodes : (int, 'node handle) Hashtbl.t;
  pending : (int, 'node handle * 'node handle list) Hashtbl.t;
  mutable busy : bool;
}

let content = function
  | Tile.Text text -> Surface.Text text
  | _ -> Surface.Element

let attributes = function
  | Tile.Line attrs -> attrs
  | Tile.Mark mark -> Decoration.attributes mark
  | Tile.Block_wrapper wrapper -> Tile.Block_wrapper.attributes wrapper
  | Tile.Buffer _ -> [ ("class", "cm-widgetBuffer"); ("aria-hidden", "true") ]
  | Tile.Gap _ -> [ ("class", "cm-gap"); ("aria-hidden", "true") ]
  | Tile.Break | Tile.Text _ | Tile.Widget _ -> []

let make_handle key node =
  { key; node; children = []; placement = None; widget_text = None }

let virtual_gap widget =
  Option.is_some (Codemirror_ml_view.View_state.line_gap_widget widget)

let create ?widgets host =
  let surface = host.Host.surface in
  let next = ref 0 in
  let nodes = Hashtbl.create 32 and pending = Hashtbl.create 16 in
  let root = make_handle 0 (surface.root Surface.Content) in
  let make contents =
    incr next;
    let handle = make_handle !next (surface.create contents) in
    Hashtbl.add nodes handle.key handle;
    handle
  in
  let from_custom = function
    | Some custom -> Surface.Custom custom
    | None -> Surface.Element
  in
  let clear_widget_text handle =
    Option.iter
      (fun node ->
        surface.detach node;
        surface.release node)
      handle.widget_text;
    handle.widget_text <- None
  in
  let sync_widget_text handle widget =
    match (handle.widget_text, Decoration.Widget.text widget) with
    | _, None -> clear_widget_text handle
    | Some node, Some text -> surface.update node (Surface.Text text)
    | None, Some text ->
        let node = surface.create (Surface.Text text) in
        surface.insert ~parent:handle.node ~before:None node;
        handle.widget_text <- Some node
  in
  let adapter : _ Doc_view.host =
    {
      key = (fun handle -> handle.key);
      create_node =
        (fun tile ->
          let handle = make (content tile) in
          let attrs = attributes tile in
          if attrs <> [] then surface.set_attributes handle.node attrs;
          handle);
      update_node =
        (fun handle tile ->
          match tile with
          | Tile.Text _ -> surface.update handle.node (content tile)
          | _ -> surface.set_attributes handle.node (attributes tile));
      set_children =
        (fun parent children ->
          Hashtbl.replace pending parent.key (parent, children));
      mount_widget =
        (fun ~block widget ->
          if virtual_gap widget then make Surface.Element
          else
            match Decoration.Widget.attributes widget with
            | None -> make (from_custom (Option.bind widgets (fun w -> w.mount ~block widget)))
            | Some attrs ->
                let handle = make Surface.Element in
                surface.set_attributes handle.node attrs;
                sync_widget_text handle widget;
                handle);
      update_widget =
        (fun handle ~previous widget ->
          if virtual_gap previous then virtual_gap widget
          else if virtual_gap widget then false
          else
            match Decoration.Widget.attributes previous, Decoration.Widget.attributes widget with
            | Some _, Some attrs ->
                surface.set_attributes handle.node attrs;
                sync_widget_text handle widget;
                true
            | Some _, None | None, Some _ -> false
            | None, None ->
                (match Option.bind widgets (fun w -> w.update handle.node ~previous widget) with
                | None -> false
                | Some custom ->
                    surface.update handle.node (Surface.Custom custom);
                    true));
      destroy_widget =
        (fun handle widget ->
          clear_widget_text handle;
          if not (virtual_gap widget)
             && Option.is_none (Decoration.Widget.attributes widget)
          then
            Option.iter (fun w -> w.destroy handle.node widget) widgets);
    }
  in
  {
    host;
    view = Doc_view.create adapter ~root;
    root;
    nodes;
    pending;
    busy = false;
  }

let has_parent surface ~parent child =
  Option.exists (surface.Surface.same parent.node) (surface.parent child.node)

let flush t =
  let surface = t.host.surface in
  let live handle = Option.is_some (Doc_view.find_handle t.view handle) in
  let retired =
    Hashtbl.fold
      (fun _ handle retired ->
        if live handle then retired else handle :: retired)
      t.nodes []
  in
  let changes =
    Hashtbl.fold
      (fun key ((parent, _) as change) changes ->
        if key = t.root.key || live parent then change :: changes else changes)
      t.pending []
  in
  (* Detach cross-parent moves first. Reusing nested handles can reverse an
     old parent-child relationship, so the order of insertions alone is unsafe. *)
  List.iter (fun handle -> surface.detach handle.node) retired;
  List.iter
    (fun (parent, children) ->
      List.iter
        (fun child ->
          match surface.parent child.node with
          | Some owner when not (surface.same owner parent.node) ->
              surface.detach child.node
          | _ -> ())
        children)
    changes;
  List.iter
    (fun (parent, children) ->
      let positions = Hashtbl.create (List.length parent.children) in
      List.iteri
        (fun pos child -> Hashtbl.add positions child.key pos)
        parent.children;
      (* Retain a subsequence of the old siblings with no surface writes. *)
      let rec insert before upper_bound = function
        | [] -> ()
        | child :: rest ->
            let upper_bound =
              match Hashtbl.find_opt positions child.key with
              | Some pos
                when pos < upper_bound && has_parent surface ~parent child ->
                  pos
              | _ ->
                  surface.insert ~parent:parent.node ~before child.node;
                  upper_bound
            in
            insert (Some child.node) upper_bound rest
      in
      insert None max_int (List.rev children);
      parent.children <- children)
    changes;
  Hashtbl.clear t.pending;
  List.iter
    (fun handle ->
      surface.release handle.node;
      Hashtbl.remove t.nodes handle.key)
    retired

let run t render =
  if t.busy then invalid_arg "Editor_render: reconciliation in progress";
  let before = Doc_view.tiles t.view in
  t.busy <- true;
  Fun.protect
    ~finally:(fun () -> t.busy <- false)
    (fun () ->
      Fun.protect
        ~finally:(fun () ->
          if before != Doc_view.tiles t.view || Hashtbl.length t.pending <> 0
          then flush t)
        render;
      before != Doc_view.tiles t.view)

let update t ?changes ?block_wrappers ?allow_block ~doc ~ranges ~decorations ()
    =
  run t (fun () ->
      Doc_view.update t.view ?changes ?block_wrappers ?allow_block ~doc ~ranges
        ~decorations ())

let destroy t = ignore (run t (fun () -> Doc_view.destroy t.view))

module Mounted = struct
  type 'node t = 'node handle Tile.t

  let node tile = (Tile.handle tile).node
  let content = Tile.content
  let from = Tile.from
  let to_ = Tile.to_
  let children = Tile.children
end

let tiles t = Doc_view.tiles t.view

let widget_target t node =
  let surface = t.host.surface in
  let rec ancestors node =
    if surface.same t.root.node node then [ node ]
    else node :: Option.fold ~none:[] ~some:ancestors (surface.parent node)
  in
  let targets = ancestors node in
  let rec find tile =
    match Tile.content tile with
    | Widget { value = Some widget; _ }
      when List.exists (surface.same (Mounted.node tile)) targets ->
        Some { Codemirror_ml_view.View_event.widget; from = Tile.from tile }
    | _ -> List.find_map find (Tile.children tile)
  in
  if List.exists (surface.same t.root.node) targets then
    List.find_map find (tiles t)
  else None

let place_gaps t ~rect_for_gap =
  List.iter
    (fun tile ->
      match Tile.content tile with
      | Tile.Gap _ ->
          let handle = Tile.handle tile in
          let rect = rect_for_gap ~from:(Tile.from tile) ~to_:(Tile.to_ tile) in
          if handle.placement <> rect then (
            t.host.surface.place handle.node rect;
            handle.placement <- rect)
      | _ -> ())
    (Doc_view.tiles t.view)

type 'node block = {
  node : 'node;
  range : Geometry.range;
  rect : Geometry.rect;
}

let measure_blocks ?range t =
  let exception Stop in
  let reversed = ref [] in
  let rec measure (tile : _ handle Tile.t) =
    let from = Tile.from tile and to_ = Tile.to_ tile in
    let intersects =
      Option.for_all (fun (r : Geometry.range) -> from <= r.to_ && to_ >= r.from)
        range
    in
    if intersects then
    match Tile.content tile with
    | Tile.Block_wrapper _ ->
        List.iter measure (Tile.children tile)
    | Tile.Line _ | Tile.Widget { block = true; _ } ->
        if Option.for_all (fun (r : Geometry.range) -> from >= r.from && to_ <= r.to_)
             range then (
          let node = (Tile.handle tile).node in
          match t.host.surface.rect node with
          | None -> if Option.is_some range then raise Stop
          | Some rect ->
              reversed := { node; range = { Geometry.from; to_ }; rect } :: !reversed)
    | Tile.Gap _ ->
        if Option.exists (fun (r : Geometry.range) -> from < r.to_ && to_ > r.from)
             range then raise Stop
    | _ -> ()
  in
  (try List.iter measure (Doc_view.tiles t.view) with Stop -> ());
  List.rev !reversed

let rect_for_range t range = t.host.geometry.rect_for_range range

type 'node target = { node : 'node; offset : int }

let resolve t ~pos ~side =
  Option.map
    (fun ({ tile; offset } : _ handle Doc_view.target) ->
      { node = (Tile.handle tile).node; offset })
    (Doc_view.resolve t.view ~pos ~side)
