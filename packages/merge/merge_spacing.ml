(* Adapted from @codemirror/merge src/deco.ts at d206cc871bf9f.
   Copyright (C) 2018-2022 by Marijn Haverbeke and others (MIT). *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Editor = View.Editor_view
module Decoration = View.Decoration
module Range_set = State.Range_set
module Cursor = Range_set.Cursor

let adjust =
  State.State_effect.define
    ~map:(fun value changes -> Some (Decoration.map value changes))
    ()

let adjusted tr =
  List.exists (State.State_effect.is adjust) (State.Transaction.effects tr)

let field =
  State.State_field.define
    ~create:(fun _ -> Decoration.none)
    ~update:(fun old tr ->
      match
        List.find_map
          (State.State_effect.get adjust)
          (State.Transaction.effects tr)
      with
      | Some next -> next
      | None ->
          Decoration.map old
            (State.Change_set.desc (State.Transaction.changes tr)))
    ~provide:(fun field ->
      State.Facet.from_map Editor.decorations field (fun set ->
          Editor.Static set))
    ()

let extension = State.State_field.extension field

let spacer ~side ~pos height =
  let node =
    Merge_widget.element "div"
      ~attributes:
        [
          ("class", "cm-mergeSpacer");
          ("style", Printf.sprintf "height:%.17gpx" height);
        ]
      []
  in
  let widget = Merge_widget.widget ~estimated_height:height node in
  Decoration.range
    (Decoration.widget ~side ~block:true widget)
    ~from:pos ~to_:pos

let spacer_height range =
  let deco = State.Range_value.payload range.State.Range.value in
  match Decoration.widget_of deco with
  | Some widget -> Decoration.Widget.estimated_height widget
  | None -> assert false

let same a b =
  let a = Decoration.indexed_ranges a and b = Decoration.indexed_ranges b in
  let rec compare i j =
    match (Cursor.current i, Cursor.current j) with
    | None, None -> true
    | Some a, Some b ->
        a.from = b.from
        && Float.abs (spacer_height a -. spacer_height b) <= 1.
        &&
        (Cursor.next i;
         Cursor.next j;
         compare i j)
    | _ -> false
  in
  Range_set.size a = Range_set.size b
  && compare (Range_set.iter a) (Range_set.iter b)

type column = {
  view : Editor.t;
  viewport_from : int;
  length : int;
  previous : Decoration.set;
  remaining : Decoration.t Cursor.t;
  mutable offset : float;
  mutable spacers : Decoration.range list;
}

let column view =
  let state = Editor.state view in
  let previous = State.Editor_state.field state field in
  {
    view;
    viewport_from = (Editor.viewport view).from;
    length = State.Text.length (State.Editor_state.doc state);
    previous;
    remaining = Range_set.iter (Decoration.indexed_ranges previous);
    offset = 0.;
    spacers = [];
  }

let add column ~side ~pos height =
  column.spacers <- spacer ~side ~pos height :: column.spacers

let rec consume column before =
  match Cursor.current column.remaining with
  | Some range when range.from < before ->
      column.offset <- column.offset -. spacer_height range;
      Cursor.next column.remaining;
      consume column before
  | _ -> ()

let dispatch column =
  let next = Decoration.set (List.rev column.spacers) in
  if not (same next column.previous) then
    let adjustment = State.State_effect.of_ adjust next in
    ignore
      (Editor.dispatch_specs column.view
         [ State.Transaction.spec ~effects:[ adjustment ] () ])

let epsilon = 0.01

let update ~a ~b ~document_top_a ~document_top_b chunks =
  let a = column a and b = column b in
  let top = document_top_b -. document_top_a in
  if top > 0.5 then add a ~side:(-1) ~pos:0 top
  else if top < -0.5 then add b ~side:(-1) ~pos:0 (-.top);
  let rec align pos_a pos_b chunks =
    let end_a, end_b =
      match chunks with
      | [] -> (a.length, b.length)
      | chunk :: _ -> (chunk.Chunk.from_a, chunk.from_b)
    in
    (if pos_a < end_a then
       let height_a = (Editor.line_block_at a.view pos_a).top +. a.offset
       and height_b = (Editor.line_block_at b.view pos_b).top +. b.offset in
       let diff = height_a -. height_b in
       if diff < -.epsilon then (
         a.offset <- a.offset -. diff;
         add a ~side:(-1) ~pos:pos_a (-.diff))
       else if diff > epsilon then (
         b.offset <- b.offset +. diff;
         add b ~side:(-1) ~pos:pos_b diff));
    let advance pos_a pos_b rest =
      consume a pos_a;
      consume b pos_b;
      align pos_a pos_b rest
    in
    if
      end_a > pos_a + 1000
      && pos_a < a.viewport_from && a.viewport_from < end_a
      && pos_b < b.viewport_from && b.viewport_from < end_b
    then
      let shift = max (a.viewport_from - pos_a) (b.viewport_from - pos_b) in
      advance (pos_a + shift) (pos_b + shift) chunks
    else
      match chunks with
      | chunk :: rest -> advance chunk.to_a chunk.to_b rest
      | [] -> ()
  in
  align 0 0 chunks;
  consume a max_int;
  consume b max_int;
  let diff =
    Editor.content_height a.view
    +. a.offset
    -. (Editor.content_height b.view +. b.offset)
  in
  (* The pinned implementation uses the positive epsilon on the A side. *)
  if diff < epsilon then add a ~side:1 ~pos:a.length (-.diff)
  else if diff > epsilon then add b ~side:1 ~pos:b.length diff;
  dispatch a;
  dispatch b
