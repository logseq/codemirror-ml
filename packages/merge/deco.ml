(* Ported from CodeMirror Merge 6.13.0 src/deco.ts, copyright Marijn
   Haverbeke and contributors, released under the MIT license. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
open State
open View

type collapse_config = { margin : int; min_size : int }

let changed_line = Decoration.line ~class_name:"cm-changedLine" ()
let changed_text = Decoration.mark ~class_name:"cm-changedText" ()
let inserted = Decoration.mark ~tag_name:"ins" ~class_name:"cm-insertedLine" ()
let deleted = Decoration.mark ~tag_name:"del" ~class_name:"cm-deletedLine" ()
let changed_line_marker = Gutter.marker ~element_class:"cm-changedLineGutter" ()

let chunk_bounds side (change : Diff.change) =
  match side with
  | Merge.A -> (change.from_a, change.to_a)
  | Merge.B -> (change.from_b, change.to_b)

let build_chunk_deco ~add_deco ~add_gutter doc (config : Merge.config) chunk
    ~from ~to_ =
  let line_start pos =
    add_deco (Decoration.range changed_line ~from:pos ~to_:pos);
    if config.mark_gutter then add_gutter (Gutter.at pos changed_line_marker)
  in
  if from <> to_ then (
    line_start from;
    let mark =
      match config.side with Merge.A -> deleted | Merge.B -> inserted
    in
    add_deco (Decoration.range mark ~from ~to_);
    let rec highlight changes line_from line_to =
      match changes with
      | change :: rest ->
          let change_from, change_to = chunk_bounds config.side change in
          let change_to = from + change_to in
          let lo = max line_from (from + change_from) in
          let hi = min line_to change_to in
          if lo < hi then
            add_deco (Decoration.range changed_text ~from:lo ~to_:hi);
          if change_to < line_to then highlight rest line_from line_to
          else changes
      | [] -> []
    in
    let changes =
      if config.highlight_changes then chunk.Chunk.changes else []
    in
    let iter = Text.iter_range doc ~from ~to_:(to_ - 1) () in
    (* One State rope line can span several cursor items. Clip the character
       marks at structural line boundaries, including within long lines. *)
    let rec read changes line_from pos =
      let item = Text.Cursor.next iter in
      if Text.Cursor.done_ item then ignore (highlight changes line_from pos)
      else if Text.Cursor.line_break item then (
        let changes = highlight changes line_from pos in
        let next = pos + 1 in
        line_start next;
        read changes next next)
      else read changes line_from (pos + Utf16.length (Text.Cursor.value item))
    in
    read changes from from)

type chunk_deco = { decorations : Decoration.set; gutter : Merge.markers }

let empty_chunk_deco =
  { decorations = Decoration.none; gutter = Range_set.empty }

let chunks state = Editor_state.field_opt state Merge.chunks_field
let config state = Editor_state.facet state Merge.config

let get_chunk_deco view =
  let state = Editor_view.state view in
  match (chunks state, config state) with
  | Some chunks, Some config ->
      let doc = Editor_state.doc state in
      let viewport = Editor_view.viewport view in
      let decorations = ref [] and gutter = ref [] in
      let add_deco range = decorations := range :: !decorations in
      let add_gutter range = gutter := range :: !gutter in
      let rec add_chunks = function
        | [] -> ()
        | chunk :: rest ->
            let from, to_ = Merge.bounds config.side chunk in
            if from < viewport.to_ then (
              (if to_ > viewport.from then
                 match
                   Option.bind config.override_chunk (fun override ->
                       override state chunk)
                 with
                 | Some override ->
                     List.iter add_deco override.decorations;
                     if config.mark_gutter then
                       List.iter add_gutter override.gutter
                 | None ->
                     build_chunk_deco ~add_deco ~add_gutter doc config chunk
                       ~from ~to_);
              add_chunks rest)
      in
      add_chunks chunks;
      {
        decorations = Decoration.set (List.rev !decorations);
        gutter = Range_set.of_ranges ~sort:true (List.rev !gutter);
      }
  | _ -> empty_chunk_deco

let chunk_plugin =
  let changed get before after =
    not (Option.equal ( == ) (get before) (get after))
  in
  let update current update =
    let before = View_update.start_state update in
    let after = View_update.state update in
    if
      View_update.doc_changed update
      || View_update.viewport_changed update
      || changed chunks before after
      || changed config before after
    then current := get_chunk_deco (View_update.view update)
  in
  Editor_view.Plugin.define
    ~spec:{ View_plugin.default_spec with update }
    ~decorations:(fun current -> !current.decorations)
    (fun view () -> ref (get_chunk_deco view))

let decorate_chunks = Editor_view.Plugin.extension chunk_plugin

let gutter_markers view =
  match Editor_view.plugin view chunk_plugin with
  | Some current -> !current.gutter
  | None -> Range_set.empty

module Spacer =
  Decoration.Widget.Make
    (struct
      type t = float

      let equal = Float.equal
    end)
    ()

let spacer_height = Spacer.content

let spacer ~pos ~height ~side =
  let widget = Spacer.create ~estimated_height:height height in
  Decoration.range
    (Decoration.widget ~side ~block:true widget)
    ~from:pos ~to_:pos

let adjust_spacers =
  State_effect.define
    ~map:(fun deco changes -> Some (Decoration.map deco changes))
    ()

let provide_decorations field =
  Facet.from_map Editor_view.decorations field (fun deco ->
      Editor_view.Static deco)

let spacers_field =
  let update deco tr =
    match
      List.find_map (State_effect.get adjust_spacers) (Transaction.effects tr)
    with
    | Some deco -> deco
    | None -> Decoration.map deco (Change_set.desc (Transaction.changes tr))
  in
  State_field.define
    ~create:(fun _ -> Decoration.none)
    ~update ~provide:provide_decorations ()

let spacers = State_field.extension spacers_field
let epsilon = 0.01

let range_spacer_height (range : Decoration.t Range.t) =
  Option.bind
    (Decoration.widget_of (Range_value.payload range.value))
    spacer_height

let compare_spacers a b =
  let a = Decoration.indexed_ranges a and b = Decoration.indexed_ranges b in
  a == b
  || Range_set.size a = Range_set.size b
     &&
     let a = Range_set.iter a and b = Range_set.iter b in
     let rec compare () =
       match (Range_set.Cursor.current a, Range_set.Cursor.current b) with
       | None, None -> true
       | Some first, Some second
         when first.from = second.from
              &&
              match (range_spacer_height first, range_spacer_height second) with
              | Some x, Some y -> abs_float (x -. y) <= 1.
              | _ -> false ->
           Range_set.Cursor.next a;
           Range_set.Cursor.next b;
           compare ()
       | _ -> false
     in
     compare ()

type alignment = {
  view : Editor_view.t;
  viewport_start : int;
  length : int;
  previous : Decoration.set;
  old_spacers : Decoration.t Range_set.Cursor.t;
  mutable additions : Decoration.range list;
  mutable offset : float;
}

let add_spacer alignment ~pos ~height ~side =
  alignment.additions <- spacer ~pos ~height ~side :: alignment.additions

let rec remove_old_spacers alignment ~before =
  match Range_set.Cursor.current alignment.old_spacers with
  | Some range when range.from < before ->
      Option.iter
        (fun height -> alignment.offset <- alignment.offset -. height)
        (range_spacer_height range);
      Range_set.Cursor.next alignment.old_spacers;
      remove_old_spacers alignment ~before
  | _ -> ()

let dispatch_effect view state_effect =
  Editor_view.dispatch_specs view
    [ Transaction.spec ~effects:[ state_effect ] () ]

let update_spacers a b chunks =
  let start view previous =
    let state = Editor_view.state view in
    {
      view;
      viewport_start = (Editor_view.viewport view).from;
      length = Text.length (Editor_state.doc state);
      previous;
      old_spacers = Range_set.iter (Decoration.indexed_ranges previous);
      additions = [];
      offset = 0.;
    }
  in
  let height_at alignment pos =
    (Editor_view.line_block_at alignment.view pos).top +. alignment.offset
  in
  let adjust alignment pos diff =
    alignment.offset <- alignment.offset +. diff;
    add_spacer alignment ~pos ~height:diff ~side:(-1)
  in
  let finish alignment =
    let next = Decoration.set (List.rev alignment.additions) in
    if not (compare_spacers next alignment.previous) then
      ignore
        (dispatch_effect alignment.view (State_effect.of_ adjust_spacers next))
  in
  match
    ( Editor_state.field_opt (Editor_view.state a) spacers_field,
      Editor_state.field_opt (Editor_view.state b) spacers_field )
  with
  | Some previous_a, Some previous_b ->
      let a = start a previous_a and b = start b previous_b in
      let diff_top =
        Editor_view.document_top b.view -. Editor_view.document_top a.view
      in
      if diff_top > 0.5 then add_spacer a ~pos:0 ~height:diff_top ~side:(-1)
      else if diff_top < -0.5 then
        add_spacer b ~pos:0 ~height:(-.diff_top) ~side:(-1);
      let rec align pos_a pos_b chunks =
        let end_a, end_b =
          match chunks with
          | chunk :: _ -> (chunk.Chunk.from_a, chunk.from_b)
          | [] -> (a.length, b.length)
        in
        (if pos_a < end_a then
           let diff = height_at a pos_a -. height_at b pos_b in
           if diff < -.epsilon then adjust a pos_a (-.diff)
           else if diff > epsilon then adjust b pos_b diff);
        if
          end_a > pos_a + 1000
          && pos_a < a.viewport_start && a.viewport_start < end_a
          && pos_b < b.viewport_start && b.viewport_start < end_b
        then
          let offset =
            max (a.viewport_start - pos_a) (b.viewport_start - pos_b)
          in
          advance (pos_a + offset) (pos_b + offset) chunks
        else
          match chunks with
          | chunk :: rest -> advance chunk.to_a chunk.to_b rest
          | [] -> ()
      and advance next_a next_b rest =
        remove_old_spacers a ~before:next_a;
        remove_old_spacers b ~before:next_b;
        align next_a next_b rest
      in
      align 0 0 chunks;
      remove_old_spacers a ~before:max_int;
      remove_old_spacers b ~before:max_int;
      let content_height alignment =
        Editor_view.content_height alignment.view +. alignment.offset
      in
      let diff = content_height a -. content_height b in
      if diff < epsilon then add_spacer a ~pos:a.length ~height:(-.diff) ~side:1
      else if diff > epsilon then
        add_spacer b ~pos:b.length ~height:diff ~side:1;
      finish a;
      finish b
  | _ -> ()

let uncollapse_unchanged =
  State_effect.define
    ~map:(fun pos changes -> Some (Change_desc.map_pos changes pos))
    ()

let merge_view_siblings view =
  Option.bind
    (config (Editor_view.state view))
    (fun config ->
      Option.bind config.sibling (fun sibling ->
          Option.map
            (fun other ->
              match config.side with
              | Merge.A -> (view, other)
              | Merge.B -> (other, view))
            (sibling ())))

let map_sibling_pos side pos =
  let other_side = match side with Merge.A -> Merge.B | Merge.B -> Merge.A in
  let rec loop our_start other_start = function
    | chunk :: rest ->
        let from, to_ = Merge.bounds side chunk in
        if from >= pos then other_start + (pos - our_start)
        else
          let _, other_to = Merge.bounds other_side chunk in
          loop to_ other_to rest
    | [] -> other_start + (pos - our_start)
  in
  loop 0 0

let expand_unchanged view pos =
  let dispatch view pos =
    dispatch_effect view (State_effect.of_ uncollapse_unchanged pos)
  in
  match dispatch view pos with
  | Error _ -> ()
  | Ok () -> (
      let state = Editor_view.state view in
      match (chunks state, config state) with
      | Some chunks, Some { side; sibling = Some sibling; _ } ->
          Option.iter
            (fun other ->
              ignore (dispatch other (map_sibling_pos side pos chunks)))
            (sibling ())
      | _ -> ())

module Collapsed =
  Decoration.Widget.Make
    (struct
      type t = int

      let equal = Int.equal
    end)
    ()

let collapsed_lines = Collapsed.content

let build_collapsed_ranges collapse state =
  match (chunks state, config state) with
  | Some chunks, Some config ->
      let doc = Editor_state.doc state in
      let length = Text.length doc in
      let rec build collapse_from ranges chunks =
        let collapse_to =
          match chunks with
          | chunk :: _ ->
              let from, _ = Merge.bounds config.side chunk in
              (Text.line_bounds_at doc from).number - 1 - collapse.margin
          | [] -> Text.lines doc
        in
        let lines = collapse_to - collapse_from + 1 in
        let ranges =
          if lines >= collapse.min_size then
            let from = (Text.line_bounds doc collapse_from).from in
            let to_ = (Text.line_bounds doc collapse_to).to_ in
            let widget = Collapsed.create ~estimated_height:27. lines in
            Decoration.range
              (Decoration.replace ~block:true ~widget ())
              ~from ~to_
            :: ranges
          else ranges
        in
        match chunks with
        | chunk :: rest ->
            let _, to_ = Merge.bounds config.side chunk in
            let previous_line =
              (Text.line_bounds_at doc (min length to_)).number
            in
            build (previous_line + collapse.margin) ranges rest
        | [] -> Decoration.set (List.rev ranges)
      in
      build 1 [] chunks
  | _ -> Decoration.none

module Position_set = Set.Make (Int)

let remove_at pos deco =
  let found = ref false in
  Range_set.between (Decoration.indexed_ranges deco) ~from:pos ~to_:pos
    (fun from _ _ ->
      if from = pos then (
        found := true;
        false)
      else true);
  if !found then
    Decoration.filter ~filter_from:pos ~filter_to:pos
      (fun from _ _ -> from <> pos)
      deco
  else deco

let remove_touched side chunks deco =
  let index = Decoration.indexed_ranges deco in
  let touching = ref Position_set.empty in
  List.iter
    (fun chunk ->
      let from, to_ = Merge.bounds side chunk in
      Range_set.between index ~from ~to_ (fun from _ _ ->
          touching := Position_set.add from !touching;
          true))
    chunks;
  match Position_set.min_elt_opt !touching with
  | None -> deco
  | Some first ->
      let last = Position_set.max_elt !touching in
      Decoration.filter ~filter_from:first ~filter_to:last
        (fun from _ _ -> not (Position_set.mem from !touching))
        deco

let collapsed_field =
  let update deco tr =
    let deco = Decoration.map deco (Change_set.desc (Transaction.changes tr)) in
    let deco =
      List.fold_left
        (fun deco state_effect ->
          match State_effect.get uncollapse_unchanged state_effect with
          | Some pos -> remove_at pos deco
          | None -> deco)
        deco (Transaction.effects tr)
    in
    if Range_set.is_empty (Decoration.indexed_ranges deco) then deco
    else
      let state = Transaction.state tr in
      match (chunks state, config state) with
      | Some next, Some config
        when not
               (Option.equal ( == ) (Some next)
                  (chunks (Transaction.start_state tr))) ->
          remove_touched config.side next deco
      | _ -> deco
  in
  State_field.define
    ~create:(fun _ -> Decoration.none)
    ~update ~provide:provide_decorations ()

let collapse_unchanged collapse =
  State_field.init collapsed_field (build_collapsed_ranges collapse)
