(* Adapted from @codemirror/merge src/deco.ts at d206cc871bf9f.
   Copyright (C) 2018-2022 by Marijn Haverbeke and others (MIT). *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
open State
open View

let changed_line = Decoration.line ~class_name:"cm-changedLine" ()
let changed_text = Decoration.mark ~class_name:"cm-changedText" ()
let inserted = Decoration.mark ~tag_name:"ins" ~class_name:"cm-insertedLine" ()
let deleted = Decoration.mark ~tag_name:"del" ~class_name:"cm-deletedLine" ()
let changed_gutter = Gutter.marker ~element_class:"cm-changedLineGutter" ()

let changes_on_line side ~base ~from ~to_ changes decos =
  let rec visit decos = function
    | [] -> ([], decos)
    | (change : Diff.change) :: rest as changes ->
        let low, high =
          match side with
          | Merge_state.A -> (base + change.from_a, base + change.to_a)
          | B -> (base + change.from_b, base + change.to_b)
        in
        if low >= to_ then (changes, decos)
        else
          let start = max from low and stop = min to_ high in
          let decos =
            if start < stop then
              Decoration.range changed_text ~from:start ~to_:stop :: decos
            else decos
          in
          if high >= to_ then (changes, decos) else visit decos rest
  in
  visit decos changes

let add_chunk doc viewport (config : Merge_state.config) chunk decos markers =
  let from, to_ = Merge_state.bounds config.side chunk in
  if from = to_ then (decos, markers)
  else
    let semantic = if config.side = A then deleted else inserted in
    let decos = Decoration.range semantic ~from ~to_ :: decos in
    let first_visible = max from viewport.View_host.from in
    let last_visible = min (to_ - 1) viewport.to_ in
    let first = Text.line_bounds_at doc first_visible in
    let last = Text.line_bounds_at doc last_visible in
    let rec lines number changes decos markers =
      if number > last.number then (decos, markers)
      else
        let line = Text.line_bounds doc number in
        let decos =
          Decoration.range changed_line ~from:line.from ~to_:line.from :: decos
        in
        let markers =
          if config.mark_gutter then
            Gutter.at line.from changed_gutter :: markers
          else markers
        in
        let changes, decos =
          if config.highlight_changes then
            changes_on_line config.side ~base:from ~from:line.from ~to_:line.to_
              changes decos
          else (changes, decos)
        in
        lines (number + 1) changes decos markers
    in
    lines first.number chunk.Chunk.changes decos markers

type decoration_state = {
  mutable decos : Decoration.set;
  mutable gutter : unit Gutter.marker Range_set.t option;
}

let get_chunk_deco view =
  let state = Editor_view.state view in
  let doc = Editor_state.doc state in
  let viewport = Editor_view.viewport view in
  match
    (Merge_state.get_chunks state, Editor_state.facet state Merge_state.config)
  with
  | Some (chunks, _), Some config ->
      let rec visit decos markers = function
        | [] -> (decos, markers)
        | chunk :: rest ->
            let from, to_ = Merge_state.bounds config.side chunk in
            if from >= viewport.to_ then (decos, markers)
            else if to_ <= viewport.from then visit decos markers rest
            else
              let custom =
                match config.override_chunk with
                | None -> None
                | Some override -> override state chunk
              in
              let decos, markers =
                match custom with
                | None -> add_chunk doc viewport config chunk decos markers
                | Some (ranges, extra) ->
                    (List.rev_append ranges decos, List.rev_append extra markers)
              in
              visit decos markers rest
      in
      let decos, markers = visit [] [] chunks in
      let decos = Decoration.set (List.rev decos) in
      let gutter =
        if config.mark_gutter then
          Some (Range_set.of_ranges ~sort:true (List.rev markers))
        else None
      in
      { decos; gutter }
  | _ -> { decos = Decoration.none; gutter = None }

let chunk_value state =
  Option.join (Editor_state.field_opt state Merge_state.chunks)

let changed update =
  let before = View_update.start_state update
  and after = View_update.state update in
  View_update.doc_changed update
  || View_update.viewport_changed update
  || chunk_value before != chunk_value after
  || Editor_state.facet before Merge_state.config
     != Editor_state.facet after Merge_state.config

let decoration_plugin =
  let update current update =
    if changed update then (
      let { decos; gutter } = get_chunk_deco (View_update.view update) in
      current.decos <- decos;
      current.gutter <- gutter)
  in
  Editor_view.Plugin.define
    ~spec:{ View_plugin.default_spec with update }
    ~decorations:(fun state -> state.decos)
    (fun view () -> get_chunk_deco view)

let decorate_chunks =
  Precedence.low (Editor_view.Plugin.extension decoration_plugin)

let gutter view =
  Option.bind (Editor_view.plugin view decoration_plugin) (fun state ->
      state.gutter)

type collapse_config = { margin : int; min_size : int }

let collapse_config ?(margin = 3) ?(min_size = 4) () = { margin; min_size }

let uncollapse_unchanged =
  State_effect.define
    ~map:(fun pos desc -> Some (Change_desc.map_pos desc pos))
    ()

let map_to_sibling side chunks position =
  let other_side =
    if side = Merge_state.A then Merge_state.B else Merge_state.A
  in
  let rec find offset = function
    | chunk :: rest ->
        let from, to_ = Merge_state.bounds side chunk in
        if from >= position then position + offset
        else find (snd (Merge_state.bounds other_side chunk) - to_) rest
    | [] -> position + offset
  in
  find 0 chunks

let expand view ~pos =
  let dispatch view pos =
    let expand = State_effect.of_ uncollapse_unchanged pos in
    Editor_view.dispatch_specs view [ Transaction.spec ~effects:[ expand ] () ]
  in
  match dispatch view pos with
  | Error _ -> false
  | Ok () ->
      let state = Editor_view.state view in
      (match
         ( Merge_state.get_chunks state,
           Editor_state.facet state Merge_state.config )
       with
      | Some (chunks, _), Some { side; sibling = Some sibling; _ } ->
          let position = map_to_sibling side chunks pos in
          ignore (dispatch (sibling ()) position)
      | _ -> ());
      true

let collapse_widget state count =
  let text =
    Editor_state.phrase state
      ~insert:[ string_of_int count ]
      "$ unchanged lines"
  in
  let node =
    Merge_widget.element "div"
      ~attributes:[ ("role", "button"); ("class", "cm-collapsedLines") ]
      ~on_click:expand
      [ Text (Utf16.of_utf8 text) ]
  in
  Merge_widget.widget ~estimated_height:27. node

let initial_folds state { margin; min_size } =
  match Merge_state.get_chunks state with
  | Some (chunks, Some side) ->
      let doc = Editor_state.doc state in
      let length = Text.length doc in
      let add from_line to_line acc =
        let count = to_line - from_line + 1 in
        if count < min_size || count <= 0 then acc
        else
          let from = (Text.line_bounds doc from_line).from in
          let to_ = (Text.line_bounds doc to_line).to_ in
          let widget = collapse_widget state count in
          Decoration.range
            (Decoration.replace ~block:true ~widget ())
            ~from ~to_
          :: acc
      in
      let rec build from_line acc = function
        | [] -> add from_line (Text.lines doc) acc
        | chunk :: rest ->
            let from, to_ = Merge_state.bounds side chunk in
            let end_line = (Text.line_bounds_at doc from).number - 1 - margin in
            let next_line =
              (Text.line_bounds_at doc (min length to_)).number + margin
            in
            build next_line (add from_line end_line acc) rest
      in
      Decoration.set (List.rev (build 1 [] chunks))
  | _ -> Decoration.none

module Positions = Set.Make (Int)

let invalidate_folds before after folds =
  let index = Decoration.indexed_ranges folds in
  if Range_set.is_empty index || chunk_value before == chunk_value after then
    folds
  else
    match Merge_state.get_chunks after with
    | Some (chunks, Some side) ->
        let removed = ref Positions.empty in
        List.iter
          (fun chunk ->
            let from, to_ = Merge_state.bounds side chunk in
            Range_set.between index ~from ~to_ (fun from _ _ ->
                removed := Positions.add from !removed;
                true))
          chunks;
        if Positions.is_empty !removed then folds
        else
          Decoration.filter
            (fun from _ _ -> not (Positions.mem from !removed))
            folds
    | _ -> folds

let collapsed_ranges =
  State_field.define
    ~create:(fun _ -> Decoration.none)
    ~update:(fun folds tr ->
      let folds =
        Decoration.map folds (Change_set.desc (Transaction.changes tr))
      in
      let folds =
        List.fold_left
          (fun folds value ->
            match State_effect.get uncollapse_unchanged value with
            | None -> folds
            | Some pos ->
                Decoration.filter ~from:pos ~to_:pos
                  (fun from _ _ -> from <> pos)
                  folds)
          folds (Transaction.effects tr)
      in
      invalidate_folds (Transaction.start_state tr) (Transaction.state tr) folds)
    ~provide:(fun field ->
      Facet.from_map Editor_view.decorations field (fun folds -> Static folds))
    ()

let collapse_unchanged config =
  State_field.init collapsed_ranges (fun state -> initial_folds state config)
