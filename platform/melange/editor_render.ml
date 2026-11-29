(* DOM realization of CodeMirror view 6.44.2 src/tile.ts and src/docview.ts.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT license. *)

module View = Codemirror_ml_view
module Decoration = View.Decoration
module Heightmap = View.Heightmap
module State = Codemirror_ml_state
module Doc_view = View.Doc_view
module Tile = View.Tile

type ('key, 'value) weak_map

external weak_map : unit -> ('key, 'value) weak_map = "WeakMap" [@@mel.new]

external weak_get : ('key, 'value) weak_map -> 'key -> 'value option = "get"
[@@mel.send] [@@mel.return undefined_to_opt]

external weak_set : ('key, 'value) weak_map -> 'key -> 'value -> unit = "set"
[@@mel.send]

external weak_delete : ('key, 'value) weak_map -> 'key -> bool = "delete"
[@@mel.send]

type widget_host = {
  mount : Decoration.Widget.t -> Dom.element option;
  update :
    Dom.element -> previous:Decoration.Widget.t -> Decoration.Widget.t -> bool;
  destroy : Dom.element -> Decoration.Widget.t -> unit;
  editable : Decoration.Widget.t -> bool;
  coords :
    Dom.element ->
    Decoration.Widget.t ->
    offset:int ->
    side:int ->
    Geometry.rect option;
}

type node = {
  id : int;
  dom : Dom.node;
  mutable attributes : Tile.attributes;
  custom : Dom.element option;
  mutable gap_height : float option;
  mutable parent : node option;
  mutable children : node array;
  mutable composition : bool;
}

type dirty = {
  node : node;
  mutable children : bool;
  mutable text : bool;
  mutable attributes : (string * string option) list;
}

type t = {
  root : node;
  handles : (Dom.node, node) weak_map;
  register_node : Dom.node -> node;
  view : node Doc_view.t;
  scratch : Geometry.scratch Lazy.t;
  widgets : widget_host option;
  dirty : (int, dirty) Hashtbl.t;
  mutable document : State.Text.t option;
  mutable length : int option;
}

let to_dom_text text =
  match Utf16.of_code_units (State.Utf16.to_code_units text) with
  | Ok text -> text
  | Error _ -> invalid_arg "Editor_render: invalid UTF-16 code unit"

let to_dom_string value =
  let rec ascii i =
    i = String.length value || (Char.code value.[i] < 128 && ascii (i + 1))
  in
  if ascii 0 then value
  else
    match State.Utf16.of_utf8_result value with
    | Ok text -> Utf16.to_js_string (to_dom_text text)
    | Error _ -> value

let set_attribute element name value =
  Dom.set_attribute element (to_dom_string name) (to_dom_string value)

let set_attributes (node : node) element next =
  List.iter
    (fun (name, _) ->
      if not (List.mem_assoc name next) then
        Dom.remove_attribute element (to_dom_string name))
    node.attributes;
  List.iter
    (fun (name, value) ->
      if List.assoc_opt name node.attributes <> Some value then
        set_attribute element name value)
    next;
  node.attributes <- next

let sync_children handles parent children =
  Array.iter
    (fun child ->
      if Option.exists (fun owner -> owner == parent) child.parent then
        child.parent <- None)
    parent.children;
  parent.children <- Array.of_list children;
  List.iter (fun child -> child.parent <- Some parent) children;
  let wanted =
    lazy
      (let ids = Hashtbl.create (List.length children) in
       List.iter (fun child -> Hashtbl.replace ids child.id ()) children;
       ids)
  in
  let rec remove_rest = function
    | None -> ()
    | Some child ->
        let next = Dom.next_sibling child in
        Dom.remove_child parent.dom child;
        remove_rest next
  in
  let rec sync cursor = function
    | [] -> remove_rest cursor
    | child :: rest -> (
        match cursor with
        | Some current when Dom.same_node current child.dom ->
            sync (Dom.next_sibling current) rest
        | Some current
          when not
                 (Option.exists
                    (fun handle -> Hashtbl.mem (Lazy.force wanted) handle.id)
                    (weak_get handles current)) ->
            let next = Dom.next_sibling current in
            Dom.remove_child parent.dom current;
            sync next (child :: rest)
        | Some current
          when child.composition
               && Option.exists (Dom.same_node parent.dom)
                    (Dom.parent child.dom) ->
            (* Move siblings around the composing node. Moving the node
               itself can reset the selection and cancel the browser's IME. *)
            let next = Dom.next_sibling current in
            Dom.insert_before parent.dom current
              ~before:(Dom.next_sibling child.dom);
            sync next (child :: rest)
        | _ ->
            Dom.insert_before parent.dom child.dom ~before:cursor;
            sync cursor rest)
  in
  sync (Dom.first_child parent.dom) children

let create ?widgets ~root () =
  let root_dom = Dom.node_of_element root in
  let document =
    match Dom.owner_document root_dom with
    | Some document -> document
    | None -> invalid_arg "Editor_render.create: root has no owner document"
  in
  let handles = weak_map () and next_id = ref 0 in
  let register ?custom dom =
    match weak_get handles dom with
    | Some _ ->
        invalid_arg "Editor_render: widget mount returned a reused DOM node"
    | None ->
        let id = !next_id in
        incr next_id;
        let node =
          {
            id;
            dom;
            attributes = [];
            custom;
            gap_height = None;
            parent = None;
            children = [||];
            composition = false;
          }
        in
        weak_set handles dom node;
        node
  in
  let element tag = Dom.create_element document (to_dom_string tag) in
  let new_element tag attributes =
    let element = element tag in
    let node = register (Dom.node_of_element element) in
    set_attributes node element attributes;
    node
  in
  let placeholder ~block =
    new_element
      (if block then "div" else "span")
      [ ("contenteditable", "false") ]
  in
  let create_node = function
    | Tile.Line attributes -> new_element "div" attributes
    | Tile.Mark mark ->
        new_element
          (Option.value (Decoration.tag_name mark) ~default:"span")
          (Decoration.attributes mark)
    | Tile.Text text ->
        register
          (Dom.node_of_text (Dom.create_text document (to_dom_text text)))
    | Tile.Widget { block; _ } -> placeholder ~block
    | Tile.Buffer _ ->
        new_element "img"
          [ ("class", "cm-widgetBuffer"); ("aria-hidden", "true") ]
    | Tile.Break -> new_element "br" []
    | Tile.Block_wrapper wrapper ->
        new_element
          (Tile.Block_wrapper.tag_name wrapper)
          (Tile.Block_wrapper.attributes wrapper)
    | Tile.Gap _ -> new_element "div" [ ("class", "cm-gap") ]
  in
  let update_node node = function
    | Tile.Text value ->
        Option.iter
          (fun text ->
            let value = to_dom_text value in
            if Utf16.to_js_string (Dom.text text) <> Utf16.to_js_string value
            then Dom.set_text text value)
          (Dom.as_text node.dom)
    | Tile.Line attributes ->
        Option.iter
          (fun element -> set_attributes node element attributes)
          (Dom.as_element node.dom)
    | _ -> ()
  in
  let gap_attributes (size, vertical) =
    let px = Js.Float.toString size ^ "px" in
    let style =
      if vertical then "height: " ^ px
      else "display: inline-block; width: " ^ px ^ "; height: 2px"
    in
    [ ("contenteditable", "false"); ("aria-hidden", "true"); ("style", style) ]
  in
  let sync_widget_text node widget =
    let child = Dom.first_child node.dom in
    match Decoration.Widget.text widget with
    | None -> Option.iter (Dom.remove_child node.dom) child
    | Some source ->
        let source = to_dom_text source in
        (match Option.bind child Dom.as_text with
        | Some text -> Dom.set_text text source
        | None ->
            Option.iter (Dom.remove_child node.dom) child;
            Dom.append_child node.dom (Dom.node_of_text (Dom.create_text document source)))
  in
  let mount_widget ~block widget =
    match (View.View_state.line_gap_widget widget, widgets) with
    | Some gap, _ -> new_element "div" (gap_attributes gap)
    | None, _ when Option.is_some (Decoration.Widget.attributes widget) ->
        let attrs = Option.get (Decoration.Widget.attributes widget) in
        let node =
          new_element (if block then "div" else "span")
            (("contenteditable", "false") :: attrs)
        in
        sync_widget_text node widget;
        node
    | None, Some host -> (
        match host.mount widget with
        | None -> placeholder ~block
        | Some element -> (
            let node = register ~custom:element (Dom.node_of_element element) in
            match
              if not (host.editable widget) then
                set_attribute element "contenteditable" "false"
            with
            | () -> node
            | exception exn ->
                ignore (weak_delete handles node.dom);
                (try host.destroy element widget with _ -> ());
                raise exn))
    | None, None -> placeholder ~block
  in
  let update_widget node ~previous widget =
    match
      ( View.View_state.line_gap_widget previous,
        View.View_state.line_gap_widget widget )
    with
    | Some _, Some gap ->
        Option.iter
          (fun element -> set_attributes node element (gap_attributes gap))
          (Dom.as_element node.dom);
        true
    | Some _, None | None, Some _ -> false
    | None, None when Option.is_some (Decoration.Widget.attributes previous)
                    || Option.is_some (Decoration.Widget.attributes widget) ->
        (match Decoration.Widget.attributes previous, Decoration.Widget.attributes widget with
        | Some _, Some attrs ->
            Option.iter
              (fun element -> set_attributes node element (("contenteditable", "false") :: attrs))
              (Dom.as_element node.dom);
            sync_widget_text node widget;
            true
        | _ -> false)
    | None, None -> (
        match (widgets, node.custom) with
        | Some host, Some element -> host.update element ~previous widget
        | None, _ -> true
        | Some _, None -> false)
  in
  let destroy_widget node widget =
    ignore (weak_delete handles node.dom);
    match (widgets, node.custom) with
    | Some host, Some element -> host.destroy element widget
    | _ -> ()
  in
  let host : node Doc_view.host =
    {
      key = (fun node -> node.id);
      create_node;
      update_node;
      set_children = sync_children handles;
      mount_widget;
      update_widget;
      destroy_widget;
    }
  in
  let root = register root_dom in
  {
    root;
    handles;
    register_node = (fun dom -> register dom);
    view = Doc_view.create host ~root;
    scratch = lazy (Geometry.scratch document);
    widgets;
    dirty = Hashtbl.create 4;
    document = None;
    length = None;
  }

let tile_dom tile = (Tile.handle tile).dom

let lookup t node =
  Option.bind (weak_get t.handles node) (Doc_view.find_handle t.view)

let gap_style value = "height: " ^ Js.Float.toString value ^ "px"

external remove_attribute_ns : Dom.element -> Js.String.t -> Js.String.t -> unit
  = "removeAttributeNS"
[@@mel.send]

let restore_dom t =
  let restore _ (dirty : dirty) =
    let node = dirty.node in
    let tile = Doc_view.find_handle t.view node in
    if node == t.root || Option.is_some tile then (
      if dirty.children then
        sync_children t.handles node (Array.to_list node.children);
      (if dirty.text then
         match (Option.map Tile.content tile, Dom.as_text node.dom) with
         | Some (Tile.Text expected), Some text ->
             let expected = to_dom_text expected in
             if
               Utf16.to_js_string (Dom.text text) <> Utf16.to_js_string expected
             then Dom.set_text text expected
         | _ -> ());
      Option.iter
        (fun element ->
          List.iter
            (fun (name, namespace) ->
              match namespace with
              | Some namespace ->
                  remove_attribute_ns element (to_dom_string namespace)
                    (to_dom_string name)
              | None -> (
                  let value =
                    if name = "style" && Option.is_some node.gap_height then
                      Option.map gap_style node.gap_height
                    else List.assoc_opt name node.attributes
                  in
                  match value with
                  | Some value -> set_attribute element name value
                  | None -> Dom.remove_attribute element (to_dom_string name)))
            dirty.attributes)
        (Dom.as_element node.dom))
  in
  Hashtbl.iter restore t.dirty;
  Hashtbl.clear t.dirty

let element_attributes : Dom.element -> (Js.String.t * Js.String.t) array =
  [%mel.raw
    {|element => Array.from(element.attributes, attr => [attr.name, attr.value])|}]

let portable_string value =
  State.Utf16.of_code_units (Utf16.to_code_units (Utf16.of_js_string value))
  |> State.Utf16.to_utf8

let contains_line_break : Js.String.t -> bool =
  [%mel.raw {|text => /[\n\r]/.test(text)|}]

let read_attributes element =
  Array.to_list (element_attributes element)
  |> List.map (fun (name, value) ->
      (portable_string name, portable_string value))

let composition_context t ~doc (from, to_, dom) =
  let node_for ?(attributes = []) dom =
    match weak_get t.handles dom with
    | Some node -> node
    | None ->
        let node = t.register_node dom in
        node.attributes <- attributes;
        node
  in
  let rec ancestors marks fallback_line parent =
    if Dom.same_node parent t.root.dom then
      Option.map (fun line -> (line, List.rev marks)) fallback_line
    else
      let ascend marks line =
        Option.bind (Dom.parent parent) (ancestors marks line)
      in
      let retained =
        Option.bind (weak_get t.handles parent) (Doc_view.find_handle t.view)
        |> Option.map Tile.content
      in
      match (retained, Dom.as_element parent) with
      | Some (Tile.Line _), _ -> Some (node_for parent, List.rev marks)
      | Some (Tile.Mark mark), _ ->
          ascend ((mark, node_for parent) :: marks) fallback_line
      | Some (Tile.Block_wrapper _), _ -> ascend marks fallback_line
      | None, Some _ when Option.is_some fallback_line ->
          ascend marks fallback_line
      | None, Some element ->
          let attributes = read_attributes element in
          if List.assoc_opt "contenteditable" attributes = Some "false" then
            None
          else
            let handle = node_for ~attributes parent in
            let name = Dom.node_name parent in
            if name = "DIV" then ascend marks (Some handle)
            else
              let mark =
                Decoration.mark
                  ~tag_name:(String.lowercase_ascii name)
                  ~attributes ()
              in
              ascend ((mark, handle) :: marks) fallback_line
      | _ -> None
  in
  if
    from < 0 || to_ <= from
    || to_ > State.Text.length doc
    || (not (Dom.contains t.root.dom dom))
    || to_ > (State.Text.line_bounds_at doc from).to_
  then None
  else
    match Dom.as_text dom with
    | Some text
      when Utf16.length (Dom.text text) = to_ - from
           && (not (contains_line_break (Utf16.to_js_string (Dom.text text))))
           && Utf16.to_js_string (Dom.text text)
              = Utf16.to_js_string
                  (to_dom_text (State.Text.slice_string doc ~from ~to_ ())) ->
        Option.bind (Dom.parent dom) (ancestors [] None)
        |> Option.map (fun (line, marks) : node Doc_view.composition ->
            { from; to_; text = node_for dom; line; marks })
    | _ -> None

let update t ?changes ?block_wrappers ?allow_block ?composition ~doc ~ranges
    ~decorations () =
  let composition = Option.bind composition (composition_context t ~doc) in
  let pinned =
    match composition with
    | None -> []
    | Some active -> active.text :: active.line :: List.map snd active.marks
  in
  let protect_composition active =
    List.iter (fun node -> node.composition <- active) pinned
  in
  let before = Doc_view.tiles t.view in
  let next_length = Some (State.Text.length doc) in
  let repair = Hashtbl.length t.dirty > 0 in
  protect_composition true;
  match
    Doc_view.update t.view ?changes ?block_wrappers ?allow_block ?composition
      ~doc ~ranges ~decorations ();
    let after = Doc_view.tiles t.view in
    if Option.is_none t.length && after = [] then
      sync_children t.handles t.root [];
    t.document <- Some doc;
    t.length <- next_length;
    restore_dom t;
    before != after || repair
  with
  | changed ->
      protect_composition false;
      changed
  | exception exn ->
      protect_composition false;
      (* Reconciliation clears the tree on a mount failure, but commits it
         before disposing old widgets. Either failure can reach this handler. *)
      let after = Doc_view.tiles t.view in
      if before != after then (
        t.document <- (if after = [] then None else Some doc);
        t.length <- (if after = [] then None else next_length));
      raise exn

let contains t node = Dom.contains t.root.dom node

let widget_tile_at t node =
  let rec nearest node =
    if Dom.same_node node t.root.dom then None
    else
      match lookup t node with
      | Some tile -> (
          match Tile.content tile with
          | Tile.Widget _ -> Some tile
          | _ -> None)
      | None -> Option.bind (Dom.parent node) nearest
  in
  if contains t node then nearest node else None

let widget_at t node = Option.map Tile.from (widget_tile_at t node)

let widget_target t node =
  Option.bind (widget_tile_at t node) (fun tile ->
      match Tile.content tile with
      | Widget { value = Some widget; _ } ->
          Some { View.View_event.widget; from = Tile.from tile }
      | _ -> None)

let point node offset : Dom.point = { node; offset }
let clip ~limit offset = max 0 (min limit offset)

module Mutation = struct
  type retained = {
    parent : Dom.node;
    from : int;
    to_ : int;
    break_after : bool;
    content : Tile.content;
  }

  type bounds = {
    from : int;
    to_ : int;
    before : Dom.node option;
    after : Dom.node option;
  }

  let root t = t.root.dom
  let length t = t.length

  let is_current t doc =
    Option.exists (fun rendered -> rendered == doc) t.document

  let retained t dom =
    Option.bind (lookup t dom) (fun tile ->
        Option.map
          (fun parent ->
            {
              parent = parent.dom;
              from = Tile.from tile;
              to_ = Tile.to_ tile;
              break_after = Tile.break_after tile;
              content = Tile.content tile;
            })
          (Tile.handle tile).parent)

  let mark t dom update =
    Option.iter
      (fun node ->
        let dirty =
          match Hashtbl.find_opt t.dirty node.id with
          | Some dirty -> dirty
          | None ->
              let dirty =
                { node; children = false; text = false; attributes = [] }
              in
              Hashtbl.add t.dirty node.id dirty;
              dirty
        in
        update dirty)
      (weak_get t.handles dom)

  let dirty_children t dom = mark t dom (fun dirty -> dirty.children <- true)
  let dirty_text t dom = mark t dom (fun dirty -> dirty.text <- true)

  let dirty_attribute t dom ~name ~namespace =
    mark t dom (fun dirty ->
        let attr = (name, namespace) in
        if not (List.mem attr dirty.attributes) then
          dirty.attributes <- attr :: dirty.attributes)

  (* Find the last intact tile strictly before, or the first strictly after,
     the dirty interval. Child ranges are ordered, so the walk starts by
     searching near the affected position rather than visiting preceding lines. *)
  let anchor t ~before pos =
    let rec search (parent : node) =
      let children = parent.children in
      let length = Array.length children in
      let at index = Doc_view.find_handle t.view children.(index) in
      let rec lower_bound lo hi =
        if lo = hi then lo
        else
          let mid = lo + ((hi - lo) / 2) in
          let earlier =
            match at mid with
            | None -> false
            | Some tile ->
                if before then Tile.from tile <= pos else Tile.to_ tile < pos
          in
          if earlier then lower_bound (mid + 1) hi else lower_bound lo mid
      in
      let rec scan index =
        if index < 0 || index >= length then None
        else
          let next () = scan (index + if before then -1 else 1) in
          let node = children.(index) in
          match at index with
          | Some tile
            when Option.exists (Dom.same_node parent.dom) (Dom.parent node.dom)
            -> (
              let gap =
                match Tile.content tile with Tile.Gap _ -> true | _ -> false
              in
              let outside =
                if before then
                  Tile.to_ tile < pos || (gap && Tile.to_ tile = pos)
                else Tile.from tile > pos || (gap && Tile.from tile = pos)
              in
              if outside then Some tile
              else
                match search node with
                | Some _ as result -> result
                | None -> next ())
          | _ -> next ()
      in
      let nearest = lower_bound 0 length in
      scan (if before then nearest - 1 else nearest)
    in
    search t.root

  let bounds t ~from ~to_ =
    match t.length with
    | Some length when from >= 0 && from <= to_ && to_ <= length ->
        let before = anchor t ~before:true from in
        let after = anchor t ~before:false to_ in
        Some
          {
            from =
              Option.fold ~none:0
                ~some:(fun tile ->
                  Tile.to_ tile + Bool.to_int (Tile.break_after tile))
                before;
            to_ = Option.fold ~none:length ~some:Tile.from after;
            before = Option.map tile_dom before;
            after = Option.map tile_dom after;
          }
    | _ -> None
end

let line_element t ~pos =
  Option.bind (Doc_view.resolve_block t.view ~pos ~side:1) (fun { tile; _ } ->
      let node = tile_dom tile in
      match Tile.content tile with
      | Tile.Line _ when contains t node -> Dom.as_element node
      | _ -> None)

let block_element t ~pos =
  Option.bind (Doc_view.resolve_block t.view ~pos ~side:1) (fun { tile; _ } ->
      let node = tile_dom tile in
      if contains t node then Dom.as_element node else None)

let child_index node =
  let rec count i child =
    match Dom.previous_sibling child with
    | None -> i
    | Some previous -> count (i + 1) previous
  in
  count 0 node

let point_around node ~after =
  Option.map
    (fun parent -> point parent (child_index node + if after then 1 else 0))
    (Dom.parent node)

let dom_at_pos t ~pos ~side =
  match Doc_view.resolve t.view ~pos ~side with
  | None -> None
  | Some { tile; offset } -> (
      let node = tile_dom tile in
      if contains t node then
        match Tile.content tile with
        | Tile.Text _ ->
            Some (point node (clip ~limit:(Dom.max_offset node) offset))
        | Tile.Line _ -> Some (point node 0)
        | Tile.Widget { block; placement; _ } ->
            let after =
              match placement with
              | Point { after } when not block -> not after
              | Point _ -> side > 0
              | Replacement _ ->
                  if Tile.to_ tile > Tile.from tile then offset > 0
                  else side > 0
            in
            point_around node ~after
        | Tile.Buffer bias -> point_around node ~after:(bias = `Before)
        | Tile.Break -> point_around node ~after:false
        | _ -> None
      else
        match Doc_view.resolve_block t.view ~pos ~side with
        | Some { tile; _ } -> (
            match Tile.content tile with
            | Tile.Line _ when contains t (tile_dom tile) ->
                Some (point (tile_dom tile) 0)
            | _ -> None)
        | None -> None)

let after_in_composite parent (p : Dom.point) =
  if Dom.same_node parent p.node then Dom.child_at parent (max 0 p.offset)
  else
    let initial_bias =
      if Dom.max_offset p.node = 0 then 0 else if p.offset <= 0 then -1 else 1
    in
    let rec climb node bias =
      match Dom.parent node with
      | None -> None
      | Some outer when Dom.same_node outer parent ->
          if bias < 0 then Some node else Dom.next_sibling node
      | Some outer ->
          let bias =
            if bias <> 0 then bias
            else if Option.is_some (Dom.previous_sibling node) then 1
            else if Option.is_some (Dom.next_sibling node) then -1
            else 0
          in
          climb outer bias
    in
    climb p.node initial_bias

let composite_pos t node p ~from ~to_ =
  let after = after_in_composite node p in
  if
    Option.equal Dom.same_node after (Dom.first_child node)
    && Option.is_some after
  then from
  else
    let rec next_retained = function
      | None -> to_
      | Some child -> (
          match lookup t child with
          | Some tile -> Tile.from tile
          | None -> next_retained (Dom.next_sibling child))
    in
    next_retained after

let pos_from_dom t (p : Dom.point) =
  match t.length with
  | Some length when contains t p.node ->
      let rec nearest node =
        if Dom.same_node node t.root.dom then
          composite_pos t node p ~from:0 ~to_:length
        else
          match lookup t node with
          | Some tile -> (
              let from = Tile.from tile and to_ = Tile.to_ tile in
              match Tile.content tile with
              | Tile.Line _ | Tile.Mark _ | Tile.Block_wrapper _ ->
                  composite_pos t node p ~from ~to_
              | Tile.Text _ -> from + clip ~limit:(to_ - from) p.offset
              | _ -> from)
          | None -> (
              match Dom.parent node with
              | Some parent -> nearest parent
              | None -> length)
      in
      Some (nearest p.node)
  | _ -> None

let rect_height rect = Geometry.bottom rect -. Geometry.top rect
let rect_width rect = Geometry.right rect -. Geometry.left rect

let flatten rect ~left =
  let x = if left then Geometry.left rect else Geometry.right rect in
  Geometry.rect ~x ~y:(Geometry.top rect) ~width:0. ~height:(rect_height rect)

let edge_rect rects ~first =
  let length = Geometry.length rects in
  if length = 0 then None
  else Geometry.get rects (if first then 0 else length - 1)

let text_rects t text ~from ~to_ =
  Geometry.text_rects (Lazy.force t.scratch) text ~from ~to_

let rect_in_text t text ~offset ~side rtl =
  let length = Utf16.length (Dom.text text) in
  let offset = clip ~limit:length offset in
  let before = side < 0 in
  let at_edge = (before && offset = 0) || ((not before) && offset = length) in
  let from = if before && not at_edge then offset - 1 else offset in
  let to_ = if (not before) && not at_edge then offset + 1 else offset in
  let rects = text_rects t text ~from ~to_ in
  let rect = edge_rect rects ~first:(not before) in
  let flatten_for_direction rect =
    match rtl with None -> rect | Some rtl -> flatten rect ~left:(before = rtl)
  in
  match rect with
  | Some rect when rect_height rect > 0. -> Some (flatten_for_direction rect)
  | _ when at_edge && length > 0 ->
      (* Some browsers return no usable rectangle for a collapsed range. *)
      let from, to_ = if offset = 0 then (0, 1) else (length - 1, length) in
      let rects = text_rects t text ~from ~to_ in
      Option.map
        (fun rect ->
          flatten rect ~left:(offset = 0 <> Option.value rtl ~default:false))
        (edge_rect rects ~first:(offset = 0))
  | _ -> Option.map flatten_for_direction rect

let rect_in_widget t tile element { Tile.value; block; placement } ~offset ~side
    =
  let node = Tile.handle tile in
  let custom =
    match (t.widgets, node.custom, value) with
    | Some widgets, Some element, Some value ->
        widgets.coords element value ~offset ~side
    | _ -> None
  in
  let length = Tile.to_ tile - Tile.from tile in
  match custom with
  | Some _ -> custom
  | None when block ->
      Some
        (flatten
           (Geometry.element_box element)
           ~left:(if length = 0 then side <= 0 else offset = 0))
  | None ->
      let from_back =
        match placement with
        | Point { after } -> not after
        | Replacement _ -> offset > 0
      in
      let rects = Geometry.element_rects element in
      let count = Geometry.length rects in
      let rec scan index =
        match Geometry.get rects index with
        | None -> None
        | Some rect ->
            let at_edge = if from_back then index = 0 else index = count - 1 in
            let usable =
              if offset > 0 then index = 0
              else index = count - 1 || rect_height rect > 0.
            in
            if at_edge || usable then Some (flatten rect ~left:(not from_back))
            else scan (if from_back then index - 1 else index + 1)
      in
      if count = 0 then None else scan (if from_back then count - 1 else 0)

let line_fallback_rect t node element =
  match Dom.child_at node (Dom.child_count node - 1) with
  | None -> Some (Geometry.element_box element)
  | Some last -> (
      match (Dom.as_text last, Dom.as_element last) with
      | Some text, _ ->
          edge_rect
            (text_rects t text ~from:0 ~to_:(Dom.max_offset last))
            ~first:false
      | _, Some element ->
          edge_rect (Geometry.element_rects element) ~first:false
      | _ -> None)

let block_box tile =
  Option.map Geometry.element_box (Dom.as_element (tile_dom tile))

let hit ~after from to_ : View.View_host.hit =
  if after then { pos = to_; assoc = -1 } else { pos = from; assoc = 1 }

let hit_test t ~(viewport : View.View_host.range) ~precise ~line_order
    (point : View.View_host.point) =
  let get_rects tile =
    match (Dom.as_text (tile_dom tile), Dom.as_element (tile_dom tile)) with
    | Some text, _ ->
        Some (text_rects t text ~from:0 ~to_:(Dom.max_offset (tile_dom tile)))
    | _, Some element -> Some (Geometry.element_rects element)
    | _ -> None
  in
  let scan_text scan tile value =
    match Dom.as_text (tile_dom tile) with
    | None -> hit ~after:false (Tile.from tile) (Tile.to_ tile)
    | Some text ->
        let from = Tile.from tile and to_ = Tile.to_ tile in
        let limit = min (to_ - from) (Dom.max_offset (tile_dom tile)) in
        if limit = 0 then hit ~after:false from to_
        else
          let rec boundaries rev offset =
            let rev = (from + offset) :: rev in
            if offset = limit then Array.of_list (List.rev rev)
            else
              let next = State.Grapheme.find_cluster_break value offset in
              boundaries rev (min limit next)
          in
          let positions = boundaries [] 0 in
          let index, after =
            Editor_coordinates.nearest scan positions (fun i ->
                Some
                  (text_rects t text
                     ~from:(positions.(i) - from)
                     ~to_:(positions.(i + 1) - from)))
          in
          hit ~after positions.(index) positions.(index + 1)
  in
  let rec scan_tile scan tile =
    let from = Tile.from tile and to_ = Tile.to_ tile in
    match Tile.content tile with
    | Tile.Text value -> scan_text scan tile value
    | Tile.Line _ | Tile.Mark _ -> (
        match Tile.children tile with
        | [] -> hit ~after:false from to_
        | _ when from = to_ -> hit ~after:false from to_
        | [ child ] -> scan_tile scan child
        | children -> (
            let children = Array.of_list children in
            let count = Array.length children in
            let positions =
              Array.init (count + 1) (fun i ->
                  if i < count then Tile.from children.(i) else to_)
            in
            let i, after =
              Editor_coordinates.nearest scan positions (fun i ->
                  match Tile.content children.(i) with
                  | Tile.Widget { placement = Point _; _ }
                  | Tile.Buffer _ | Tile.Break ->
                      None
                  | _ -> get_rects children.(i))
            in
            let child = children.(i) in
            match Tile.content child with
            | Tile.Text _ | Tile.Mark _ -> scan_tile scan child
            | _ -> hit ~after positions.(i) positions.(i + 1)))
    | _ -> hit ~after:false from to_
  in
  Option.bind t.length (fun length ->
      let first = Doc_view.first_block t.view ~skip:(fun _ -> false) in
      if
        Option.fold ~none:false
          ~some:(fun rect -> point.y < Geometry.top rect)
          (Option.bind first block_box)
      then Some (hit ~after:false 0 0)
      else
        match
          Doc_view.first_block t.view ~skip:(fun tile ->
              Option.fold ~none:true
                ~some:(fun rect -> Geometry.bottom rect < point.y)
                (block_box tile))
        with
        | None -> Some (hit ~after:true length length)
        | Some tile -> (
            let from = Tile.from tile and to_ = Tile.to_ tile in
            let outside = viewport.from >= to_ || viewport.to_ <= from in
            match Tile.content tile with
            | Tile.Gap _ -> None
            | _ when precise && outside -> None
            | Tile.Widget _ ->
                Option.map
                  (fun rect ->
                    let middle =
                      (Geometry.top rect +. Geometry.bottom rect) /. 2.
                    in
                    hit ~after:(point.y >= middle) from to_)
                  (block_box tile)
            | Tile.Line _ when not outside ->
                let scan =
                  Editor_coordinates.scan point ~line_order ~pos:from
                in
                Some (scan_tile scan tile)
            | _ -> None))

let rect_in_tile t tile ~offset ~side rtl =
  let node = tile_dom tile in
  if not (contains t node) then None
  else
    match Tile.content tile with
    | Tile.Text _ ->
        Option.bind (Dom.as_text node) (fun text ->
            rect_in_text t text ~offset ~side rtl)
    | content ->
        Option.bind (Dom.as_element node) (fun element ->
            match content with
            | Tile.Widget widget ->
                rect_in_widget t tile element widget ~offset ~side
            | Tile.Buffer _ ->
                let rect = Geometry.element_box element in
                Some
                  (match rtl with
                  | None -> rect
                  | Some rtl -> flatten rect ~left:(side > 0 = rtl))
            | Tile.Break ->
                Option.map
                  (fun rect -> flatten rect ~left:false)
                  (edge_rect (Geometry.element_rects element) ~first:true)
            | Tile.Line _ -> line_fallback_rect t node element
            | _ -> None)

let coords_at_pos t ?rtl ~pos ~side () =
  let on_same_line first second =
    match
      ( rect_in_tile t first ~offset:0 ~side:1 None,
        rect_in_tile t second ~offset:0 ~side:1 None )
    with
    | Some first, Some second -> Geometry.top second < Geometry.bottom first
    | _ -> false
  in
  Option.bind (Doc_view.resolve_coordinates t.view ~on_same_line ~pos ~side)
    (fun { tile; offset } -> rect_in_tile t tile ~offset ~side rtl)

let coords_for_char t ~pos =
  let rec scan = function
    | [] -> None
    | tile :: rest ->
        if pos < Tile.to_ tile && pos >= Tile.from tile then
          match Tile.content tile with
          | Tile.Mark _ -> scan (Tile.children tile)
          | Tile.Text value ->
              let dom = tile_dom tile in
              if not (contains t dom) then None
              else
                Option.bind (Dom.as_text dom) (fun text ->
                    let from = pos - Tile.from tile in
                    let to_ =
                      min (Dom.max_offset dom)
                        (State.Grapheme.find_cluster_break value from)
                    in
                    if to_ <= from then None
                    else
                      let rects = text_rects t text ~from ~to_ in
                      let last = Geometry.length rects - 1 in
                      let rec find i =
                        match Geometry.get rects i with
                        | Some rect
                          when i = last
                               || (rect_height rect > 0. && rect_width rect > 0.)
                          ->
                            Some rect
                        | Some _ -> find (i + 1)
                        | None -> None
                      in
                      find 0)
          | _ -> None
        else scan rest
  in
  match Doc_view.resolve_block t.view ~pos ~side:1 with
  | Some { tile; _ } -> (
      match Tile.content tile with
      | Tile.Line _ -> scan (Tile.children tile)
      | _ -> None)
  | None -> None

let measure_visible_line_heights t ~from ~to_ =
  let space_above = ref 0. in
  let rec scan reversed bounds first = function
    | [] -> reversed
    | tile :: _ when Tile.from tile > to_ -> reversed
    | tile :: rest ->
        let reversed =
          match (Tile.content tile, Dom.as_element (tile_dom tile)) with
          | Tile.Gap _, _ | _, None -> reversed
          | content, Some element ->
              let rect = Geometry.element_box element in
              if first then
                Option.iter
                  (fun bounds ->
                    space_above :=
                      !space_above +. Geometry.top rect -. Geometry.top bounds)
                  bounds;
              let reversed =
                match content with
                | Tile.Block_wrapper _ when Tile.to_ tile >= from ->
                    scan reversed (Some rect) true (Tile.children tile)
                | (Tile.Line _ | Tile.Widget _) when Tile.from tile >= from ->
                    let space_before = max 0. !space_above in
                    let height =
                      max space_before (rect_height rect +. !space_above)
                    in
                    space_above := 0.;
                    { Heightmap.height; space_before } :: reversed
                | _ -> reversed
              in
              if rest = [] then
                Option.iter
                  (fun bounds ->
                    space_above :=
                      !space_above +. Geometry.bottom bounds
                      -. Geometry.bottom rect)
                  bounds;
              reversed
        in
        scan reversed bounds false rest
  in
  List.rev (scan [] None true (Doc_view.tiles t.view))

let set_gap_heights t ~height =
  List.iter
    (fun tile ->
      match Tile.content tile with
      | Tile.Gap _ ->
          let node = Tile.handle tile in
          Option.iter
            (fun element ->
              let value = height ~from:(Tile.from tile) ~to_:(Tile.to_ tile) in
              let value = if Float.is_finite value then max 0. value else 0. in
              if node.gap_height <> Some value then (
                Dom.set_attribute element "style" (gap_style value);
                node.gap_height <- Some value))
            (Dom.as_element node.dom)
      | _ -> ())
    (Doc_view.tiles t.view)

let destroy t =
  Hashtbl.clear t.dirty;
  t.document <- None;
  match Doc_view.destroy t.view with
  | () -> t.length <- None
  | exception exn ->
      if Doc_view.tiles t.view = [] then t.length <- None;
      raise exn
