(* DOM mutation ranges and text reading follow CodeMirror view 6.44.2
   src/domobserver.ts, src/domchange.ts, and src/domreader.ts.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT license. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Tile = View.Tile
module Retained = Editor_render.Mutation

type t = {
  observer : Dom_observer.t;
  render : Editor_render.t;
  pending : Dom_observer.batch list ref;
  mutable active : bool;
  mutable paused : int;
}

type positions = { anchor : int; head : int }

type window = {
  from : int;
  to_ : int;
  new_text : State.Utf16.t;
  selection : positions option;
  type_over : bool;
  composition_span_after : View.Input.bounds option;
}

type observation = No_change | Changed of window | Redraw

let create ~root ~render ~on_pending =
  if not (Dom.same_node (Dom.node_of_element root) (Retained.root render)) then
    invalid_arg "Dom_reader.create: root does not belong to renderer";
  let pending = ref [] in
  Option.map
    (fun observer -> { observer; render; pending; active = false; paused = 0 })
    (Dom_observer.create root (fun batch ->
         pending := batch :: !pending;
         on_pending ()))

let start t =
  if not t.active then (
    t.active <- true;
    if t.paused = 0 then Dom_observer.start t.observer)

let stop t =
  t.active <- false;
  Dom_observer.stop t.observer;
  t.pending := []

let harvest t =
  if t.active && t.paused = 0 then
    let batch = Dom_observer.take_records t.observer in
    if Dom_observer.length batch > 0 then t.pending := batch :: !(t.pending)

let has_pending t =
  harvest t;
  !(t.pending) <> []

let ignore t f =
  if t.paused = 0 && t.active then (
    harvest t;
    Dom_observer.stop t.observer);
  t.paused <- t.paused + 1;
  let resume () =
    t.paused <- t.paused - 1;
    if t.paused = 0 && t.active then Dom_observer.start t.observer
  in
  match f () with
  | result ->
      resume ();
      result
  | exception exn ->
      resume ();
      raise exn

let read_selection render (selection : Selection.snapshot) =
  match
    ( Editor_render.pos_from_dom render selection.anchor,
      Editor_render.pos_from_dom render selection.focus )
  with
  | Some anchor, Some head -> Some { anchor; head }
  | _ -> None

type target = Root | Tile of Retained.retained

let nearest render target =
  let root = Retained.root render in
  let rec find child node =
    if Dom.same_node root node then Some (node, Root, child)
    else
      match Retained.retained render node with
      | Some tile -> Some (node, Tile tile, child)
      | None -> Option.bind (Dom.parent node) (find (Some node))
  in
  find None target

let opaque = function Tile.Widget _ | Gap _ | Buffer _ -> true | _ -> false

let interval render = function
  | Root -> (0, Option.value (Retained.length render) ~default:0)
  | Tile { from; to_; _ } -> (from, to_)

let rec nearby_child render parent step = function
  | None -> None
  | Some sibling -> (
      match Retained.retained render sibling with
      | Some tile when Dom.same_node tile.parent parent -> Some tile
      | _ ->
          if Option.exists (Dom.same_node parent) (Dom.parent sibling) then
            nearby_child render parent step (step sibling)
          else None)

let between_children render retained owner ~previous ~next =
  let from, to_ = interval render owner in
  let before = nearby_child render retained Dom.previous_sibling previous in
  let after = nearby_child render retained Dom.next_sibling next in
  ( Option.fold ~none:from
      ~some:(fun (tile : Retained.retained) ->
        tile.to_ + Bool.to_int tile.break_after)
      before,
    Option.fold ~none:to_
      ~some:(fun (tile : Retained.retained) -> tile.from)
      after )

type summary = {
  mutable interval : (int * int) option;
  mutable type_over : bool;
  mutable redraw : bool;
  mutable unsafe : bool;
}

let extend summary from to_ =
  summary.interval <-
    Some
      (match summary.interval with
      | None -> (from, to_)
      | Some (low, high) -> (min from low, max to_ high))

let include_known_nodes render summary nodes =
  for index = 0 to Dom.node_list_length nodes - 1 do
    Option.iter
      (fun (tile : Retained.retained) ->
        (match tile.content with
        | Tile.Gap _ -> summary.unsafe <- true
        | _ -> ());
        extend summary tile.from (tile.to_ + Bool.to_int tile.break_after))
      (Option.bind (Dom.node_list_get nodes index) (Retained.retained render))
  done

let summarize render summary record =
  let target = Dom_observer.target record in
  match nearest render target with
  | None -> ()
  | Some (node, Tile { content = Tile.Gap _; _ }, child) -> (
      (* The gap's DOM stands for unrendered text. Its attributes are safe
         to repair, but its native descendants cannot provide editable text. *)
      match Dom_observer.change record with
      | Attributes { name; namespace } ->
          if Option.is_none child then (
            Retained.dirty_attribute render target ~name ~namespace;
            summary.redraw <- true)
      | Child_list _ | Character_data _ ->
          Retained.dirty_children render node;
          summary.unsafe <- true)
  | Some (_, Tile tile, _) when opaque tile.content -> ()
  | Some (retained, owner, child) -> (
      let foreign_interval child =
        between_children render retained owner
          ~previous:(Dom.previous_sibling child)
          ~next:(Dom.next_sibling child)
      in
      match Dom_observer.change record with
      | Attributes { name; namespace } -> (
          match owner with
          | Tile _ when Option.is_none child ->
              Retained.dirty_attribute render retained ~name ~namespace;
              summary.redraw <- true
          | _ -> ())
      | Character_data { old_value } ->
          let from, to_ =
            match child with
            | None ->
                Retained.dirty_text render retained;
                interval render owner
            | Some child ->
                Retained.dirty_children render retained;
                foreign_interval child
          in
          let same =
            match (old_value, Dom.as_text target) with
            | Some old, Some text ->
                Utf16.to_js_string old = Utf16.to_js_string (Dom.text text)
            | _ -> false
          in
          summary.type_over <- summary.type_over || same;
          if from <= to_ then extend summary from to_
          else summary.unsafe <- true
      | Child_list { previous; next; added; removed } ->
          Retained.dirty_children render retained;
          let left, right =
            match child with
            | None -> between_children render retained owner ~previous ~next
            | Some child -> foreign_interval child
          in
          if left <= right then extend summary left right
          else summary.unsafe <- true;
          include_known_nodes render summary added;
          include_known_nodes render summary removed)

let placeholder = View.Domchange.line_break_placeholder

type endpoint = { point : Dom.point; mutable position : int option }

type reader = {
  render : Editor_render.t;
  doc : State.Text.t;
  line_separator : Js.String.t option;
  points : endpoint list;
  focus : Dom.point option;
  base : int;
  mutable pieces : State.Utf16.t list;
  mutable length : int;
  mutable after_break : bool;
  mutable composition_span : View.Input.bounds option;
}

let append reader piece =
  let length = State.Utf16.length piece in
  if length > 0 then (
    reader.pieces <- piece :: reader.pieces;
    reader.length <- reader.length + length;
    reader.after_break <- false)

let line_break reader =
  append reader placeholder;
  reader.after_break <- true

let set_point reader predicate position =
  List.iter
    (fun endpoint ->
      if predicate endpoint.point then endpoint.position <- Some position)
    reader.points

let before_node reader node =
  Option.iter
    (fun parent ->
      set_point reader
        (fun (p : Dom.point) ->
          Dom.same_node p.node parent
          && Option.exists (Dom.same_node node) (Dom.child_at parent p.offset))
        reader.length)
    (Dom.parent node)

let end_of_node reader node =
  set_point reader
    (fun (p : Dom.point) ->
      Dom.same_node p.node node && p.offset = Dom.max_offset node)
    reader.length

external index_of_from : Js.String.t -> Js.String.t -> int -> int = "indexOf"
[@@mel.send]

let read_text reader node text =
  let text = Dom.text text in
  let length = Utf16.length text in
  let initial = reader.length in
  let points =
    List.filter
      (fun endpoint -> Dom.same_node node endpoint.point.node)
      reader.points
  in
  List.iter
    (fun endpoint ->
      endpoint.position <-
        Some (initial + min length (max 0 endpoint.point.offset)))
    points;
  let next_break =
    match reader.line_separator with
    | Some separator ->
        let width = Js.String.length separator in
        fun off -> (index_of_from (Utf16.to_js_string text) separator off, width)
    | None ->
        let rec search off =
          if off = length then (-1, 1)
          else
            match Utf16.get text off with
            | 0x0a -> (off, 1)
            | 0x0d ->
                ( off,
                  if off + 1 < length && Utf16.get text (off + 1) = 0x0a then 2
                  else 1 )
            | _ -> search (off + 1)
        in
        search
  in
  let rec read off =
    let next, width = next_break off in
    let stop = if next < 0 then length else next in
    if stop > off then
      append reader
        (State.Utf16.of_code_units
           (Utf16.to_code_units (Utf16.sub text off (stop - off))));
    if next >= 0 then (
      line_break reader;
      if width > 1 then
        List.iter
          (fun endpoint ->
            match endpoint.position with
            | Some pos when pos > reader.length ->
                endpoint.position <- Some (max reader.length (pos - width + 1))
            | _ -> ())
          points;
      read (next + width))
  in
  read 0;
  if
    Option.exists
      (fun (point : Dom.point) -> Dom.same_node point.node node)
      reader.focus
  then
    reader.composition_span <-
      Some { from_ = reader.base + initial; to_ = reader.base + reader.length }

let rec at_end parent (p : Dom.point) =
  p.offset >= Dom.max_offset p.node
  && (Dom.same_node parent p.node
     || Option.is_none (Dom.next_sibling p.node)
        && Option.exists
             (fun node -> at_end parent { node; offset = Dom.max_offset node })
             (Dom.parent p.node))

let read_widget reader node (tile : Retained.retained) =
  List.iter
    (fun endpoint ->
      if Dom.contains node endpoint.point.node then
        endpoint.position <-
          Some
            (reader.length
            + if at_end node endpoint.point then tile.to_ - tile.from else 0))
    reader.points;
  let cursor =
    State.Text.iter_range reader.doc ~from:tile.from ~to_:tile.to_ ()
  in
  let rec read () =
    let cursor = State.Text.Cursor.next cursor in
    if not (State.Text.Cursor.done_ cursor) then (
      if State.Text.Cursor.line_break cursor then line_break reader
      else append reader (State.Text.Cursor.value cursor);
      read ())
  in
  read ()

let browser_block node =
  match Dom.node_name node with
  | "DIV" | "P" | "LI" | "UL" | "OL" | "BLOCKQUOTE" | "DD" | "DT" | "SECTION"
  | "PRE" | "H0" | "H1" | "H2" | "H3" | "H4" | "H5" | "H6" | "H7" | "H8" | "H9"
    ->
      true
  | _ -> false

external content_editable : Dom.element -> string = "contentEditable"
[@@mel.get]

(* Follow the caret as in upstream view/src/dom.ts and src/docview.ts.
   An IME may place the caret on an element boundary instead of the text. *)
let composition_text render ~(focus : Dom.point) ~last_after_cursor =
  let root = Retained.root render in
  let rec child_index node index =
    match Dom.previous_sibling node with
    | Some previous -> child_index previous (index + 1)
    | None -> index
  in
  let rec text_near ~after node offset =
    if Dom.same_node node root then None
    else
      match (Dom.as_text node, Dom.as_element node) with
      | Some text, _
        when if after then offset < Utf16.length (Dom.text text) else offset > 0
        ->
          Some (node, text, offset)
      | _, Some element
        when if after then offset < Dom.child_count node else offset > 0 ->
          if content_editable element = "false" then None
          else
            Option.bind
              (Dom.child_at node (if after then offset else offset - 1))
              (fun child ->
                text_near ~after child
                  (if after then 0 else Dom.max_offset child))
      | _ when browser_block node -> None
      | _ ->
          Option.bind (Dom.parent node) (fun parent ->
              text_near ~after parent (child_index node (Bool.to_int after)))
  in
  let changed (node, text, _) =
    match Retained.retained render node with
    | None -> true
    | Some { content = Tile.Text before; _ } ->
        let current = Dom.text text in
        Utf16.length current <> State.Utf16.length before
        ||
        let rec compare i =
          i < Utf16.length current
          && (Utf16.get current i <> State.Utf16.get before i || compare (i + 1))
        in
        compare 0
    | Some _ -> false
  in
  let before = text_near ~after:false focus.node focus.offset in
  let after = text_near ~after:true focus.node focus.offset in
  let candidate, after_cursor =
    match (before, after) with
    | Some ((left, _, _) as earlier), Some ((right, _, _) as later)
      when (not (Dom.same_node left right))
           && (changed later || (last_after_cursor && not (changed earlier))) ->
        (after, true)
    | Some _, _ -> (before, false)
    | _ -> (after, Option.is_some after)
  in
  Option.map
    (fun (node, text, offset) ->
      (node, offset, Utf16.length (Dom.text text), after_cursor))
    candidate

let read_range reader (bounds : Retained.bounds) =
  let root = Retained.root reader.render in
  let rec enter node =
    before_node reader node;
    if Option.exists (Dom.same_node node) bounds.after then true
    else
      let retained = Retained.retained reader.render node in
      match (retained, Dom.as_text node) with
      | Some { content = Tile.Gap _; _ }, _ -> false
      | Some { content = Tile.Break; _ }, _ ->
          end_of_node reader node;
          exit node retained
      | Some ({ content = Tile.Widget _ | Buffer _; _ } as tile), _ ->
          read_widget reader node tile;
          exit node retained
      | _, Some text ->
          read_text reader node text;
          exit node retained
      | _ when Dom.node_name node = "BR" ->
          end_of_node reader node;
          if Option.is_some (Dom.next_sibling node) then line_break reader;
          exit node retained
      | _ -> (
          let block =
            match retained with
            | Some { content = Tile.Block_wrapper _; _ } -> true
            | Some _ -> false
            | None -> browser_block node
          in
          if block && not reader.after_break then line_break reader;
          match Dom.first_child node with
          | Some child -> enter child
          | None -> leave node)
  and advance node =
    match Dom.next_sibling node with
    | Some next -> enter next
    | None -> Option.fold ~none:false ~some:leave (Dom.parent node)
  and leave node =
    end_of_node reader node;
    if Dom.same_node node root then Option.is_none bounds.after
    else exit node (Retained.retained reader.render node)
  and exit node retained =
    let break_after =
      match retained with
      | Some tile -> tile.break_after
      | None -> browser_block node && Option.is_some (Dom.next_sibling node)
    in
    if break_after then line_break reader;
    advance node
  in
  match bounds.before with
  | Some before -> advance before
  | None ->
      Option.fold
        ~none:(Option.is_none bounds.after)
        ~some:enter (Dom.first_child root)

let read_window render state ?selection (bounds : Retained.bounds) ~type_over =
  let endpoints : (endpoint * endpoint) option =
    Option.map
      (fun (snapshot : Selection.snapshot) ->
        ( { point = snapshot.anchor; position = None },
          { point = snapshot.focus; position = None } ))
      selection
  in
  let reader =
    {
      render;
      doc = State.Editor_state.doc state;
      line_separator =
        (match
           State.Editor_state.facet state State.Editor_state.line_separator
         with
        | Some text when State.Utf16.length text > 0 -> (
            match Utf16.of_code_units (State.Utf16.to_code_units text) with
            | Ok separator -> Some (Utf16.to_js_string separator)
            | Error _ -> None)
        | _ -> None);
      points = Option.fold ~none:[] ~some:(fun (a, b) -> [ a; b ]) endpoints;
      focus =
        Option.map
          (fun (snapshot : Selection.snapshot) -> snapshot.focus)
          selection;
      base = bounds.from;
      pieces = [];
      length = 0;
      after_break = true;
      composition_span = None;
    }
  in
  if not (read_range reader bounds) then Redraw
  else
    let delta = reader.length - (bounds.to_ - bounds.from) in
    let resolve endpoint =
      match endpoint.position with
      | Some offset -> Some (bounds.from + offset)
      | None -> (
          match Editor_render.pos_from_dom render endpoint.point with
          | Some pos when pos >= bounds.to_ -> Some (pos + delta)
          | Some pos when pos <= bounds.from -> Some pos
          | _ -> None)
    in
    let selection =
      Option.bind endpoints (fun (anchor, head) ->
          match (resolve anchor, resolve head) with
          | Some anchor, Some head -> Some { anchor; head }
          | _ -> None)
    in
    Changed
      {
        from = bounds.from;
        to_ = bounds.to_;
        new_text = State.Utf16.concat (List.rev reader.pieces);
        selection;
        type_over;
        composition_span_after = reader.composition_span;
      }

let flush t ~state ?selection () =
  harvest t;
  let batches = !(t.pending) in
  t.pending := [];
  let summary =
    { interval = None; type_over = false; redraw = false; unsafe = false }
  in
  List.iter
    (fun batch ->
      for index = 0 to Dom_observer.length batch - 1 do
        summarize t.render summary (Dom_observer.get batch index)
      done)
    (List.rev batches);
  if summary.unsafe then Redraw
  else
    match summary.interval with
    | None -> if summary.redraw then Redraw else No_change
    | Some (from, to_) -> (
        if not (Retained.is_current t.render (State.Editor_state.doc state))
        then Redraw
        else
          match Retained.bounds t.render ~from ~to_ with
          | Some bounds when bounds.from <= from && bounds.to_ >= to_ ->
              read_window t.render state ?selection bounds
                ~type_over:summary.type_over
          | _ -> Redraw)
