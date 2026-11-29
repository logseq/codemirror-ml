(* Port of @codemirror/merge src/unified.ts at d206cc871bf9f8bdaaa46e1030265da8bce468b5.
   Copyright (C) 2018-2022 Marijn Haverbeke and others. MIT license. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Language = Codemirror_ml_language.Language
module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Lezer = Lezer_common
module Merge_theme = Theme
open State
open View

type action = Accept | Reject

type control_element =
  | Text of Utf16.t
  | Element of {
      tag : string;
      attributes : (string * string) list;
      children : control_element list;
      on_press : (unit -> unit) option;
    }

type control_renderer = action -> (unit -> unit) -> control_element
type merge_controls = Show | Hide | Custom of control_renderer
type original_doc_update = { doc : Text.t; changes : Change_set.t }

let update_original_doc = State_effect.define ()

let original_doc =
  State_field.define
    ~create:(fun _ -> Text.empty)
    ~update:(fun doc tr ->
      List.fold_left
        (fun doc eff ->
          match State_effect.get update_original_doc eff with
          | Some update -> update.doc
          | None -> doc)
        doc (Transaction.effects tr))
    ()

let get_original_doc state = Editor_state.field state original_doc

let original_doc_change_effect state changes =
  let doc = Change_set.apply changes (get_original_doc state) in
  State_effect.of_ update_original_doc { doc; changes }

let split_original text =
  let len = Utf16.length text in
  let rec split acc start at =
    if at = len then
      Text.of_lines (List.rev (Utf16.sub text start (at - start) :: acc))
    else if Utf16.get text at = 0x0A then
      let stop =
        if at > start && Utf16.get text (at - 1) = 0x0D then at - 1 else at
      in
      split (Utf16.sub text start (stop - start) :: acc) (at + 1) (at + 1)
    else split acc start (at + 1)
  in
  split [] 0 0

let chunk_at state pos =
  let at =
    match pos with
    | Some at -> at
    | None ->
        Editor_state.selection state
        |> Editor_selection.main |> Selection_range.head
  in
  match Editor_state.field_opt state original_doc with
  | None -> None
  | Some _ ->
      let chunks = Editor_state.field state Merge.chunks_field in
      Merge.changed_chunk_at Merge.B chunks at

let copy_spec state ~source_from ~source_to ~dest_from ~dest_to ~dest_length
    insert =
  let insert =
    if source_from <> source_to && dest_to <= dest_length then
      Utf16.append insert (Editor_state.line_break state)
    else insert
  in
  Change_set.Edit
    {
      from = dest_from;
      to_ = Some (min dest_length dest_to);
      insert = Some (String insert);
    }

let accept_chunk ?pos view =
  let state = Editor_view.state view in
  match chunk_at state pos with
  | None -> false
  | Some chunk ->
      let length = Text.length (get_original_doc state) in
      let insert =
        Editor_state.slice_doc state ~from:chunk.from_b ~to_:(Chunk.end_b chunk)
          ()
      in
      let changes =
        copy_spec state ~source_from:chunk.from_b ~source_to:chunk.to_b
          ~dest_from:chunk.from_a ~dest_to:chunk.to_a ~dest_length:length insert
        |> Change_set.of_spec ~length
      in
      let effects = [ original_doc_change_effect state changes ] in
      let spec = Transaction.spec ~effects ~user_event:"accept" () in
      Result.is_ok (Editor_view.dispatch_specs view [ spec ])

let reject_chunk ?pos view =
  let state = Editor_view.state view in
  match chunk_at state pos with
  | None -> false
  | Some chunk ->
      let insert =
        Text.slice_string (get_original_doc state) ~from:chunk.from_a
          ~to_:(Chunk.end_a chunk) ()
      in
      let changes =
        copy_spec state ~source_from:chunk.from_a ~source_to:chunk.to_a
          ~dest_from:chunk.from_b ~dest_to:chunk.to_b
          ~dest_length:(Text.length (Editor_state.doc state))
          insert
      in
      let spec = Transaction.spec ~changes ~user_event:"revert" () in
      Result.is_ok (Editor_view.dispatch_specs view [ spec ])

let first = function [] -> None | value :: _ -> Some value

type deletion_style = Highlight.Tag.t list -> string option

let same_first a b = Option.equal ( == ) a b
let deletion_highlighter = Facet.define ~combine:first ~compare:same_first ()

type config = {
  highlight_changes : bool;
  allow_inline_diffs : bool;
  syntax_highlight_deletions : bool;
  merge_controls : merge_controls;
}

let config : (config, config option) Facet.t =
  Facet.define ~combine:first ~compare:same_first ()

let control_renderer state =
  match Editor_state.facet state config with
  | Some { merge_controls = Custom render; _ } -> Some render
  | Some { merge_controls = Show | Hide; _ } | None -> None

module Block =
  Decoration.Widget.Make
    (struct
      type t = int

      let equal = Int.equal
    end)
    ()

module Inline =
  Decoration.Widget.Make
    (struct
      type t = Utf16.t

      let equal = Utf16.equal
    end)
    ()

let is_deletion widget = Option.is_some (Block.content widget)
let inline_deletion = Inline.content
let next_block = Atomic.make 0
let inline_changed_line = Decoration.line ~class_name:"cm-inlineChangedLine" ()
let inline_gutter = Gutter.marker ~element_class:"cm-inlineChangedLineGutter" ()

type relative_range = { from : int; to_ : int; value : Decoration.t }

let line_count doc from to_ =
  (Text.line_bounds_at doc to_).number - (Text.line_bounds_at doc from).number
  + 1

let next_lf text from =
  let length = Utf16.length text in
  let rec seek at =
    if at = length || Utf16.get text at = 0x0A then at else seek (at + 1)
  in
  seek from

let is_single_line doc ~from ~to_ =
  let cursor = Text.iter_range doc ~from ~to_ () in
  let rec check () =
    ignore (Text.Cursor.next cursor);
    Text.Cursor.done_ cursor
    ||
    let text = Text.Cursor.value cursor in
    next_lf text 0 = Utf16.length text && check ()
  in
  check ()

let inline_changes original doc (chunk : Chunk.t) =
  let end_a = Chunk.end_a chunk in
  let lines_a = line_count original chunk.from_a end_a in
  let limit = end_a - chunk.from_a - (lines_a * 2) in
  let rec build deletion_length acc = function
    | [] -> Some (List.rev acc)
    | (change : Diff.change) :: rest ->
        let length = change.to_a - change.from_a in
        let deletion_length = deletion_length + length in
        let from = change.from_b in
        let acc =
          if deletion_length >= limit then None
          else if length = 0 then Some acc
          else
            let from_a = chunk.from_a + change.from_a
            and to_a = chunk.from_a + change.to_a in
            if is_single_line original ~from:from_a ~to_:to_a then
              let text =
                Text.slice_string original ~from:from_a ~to_:to_a ()
                |> Utf16.compact
              in
              let value = Decoration.widget ~side:(-1) (Inline.create text) in
              Some ({ from; to_ = from; value } :: acc)
            else None
        in
        Option.bind acc (fun acc ->
            let acc =
              if from < change.to_b then
                { from; to_ = change.to_b; value = Deco.changed_text } :: acc
              else acc
            in
            build deletion_length acc rest)
  in
  if
    lines_a < 10 && limit > 0
    && lines_a = line_count doc chunk.from_b (Chunk.end_b chunk)
  then build 0 [] chunk.changes
  else None

type slot = {
  id : int;
  block : Decoration.t;
  chunk : Chunk.t;
  inline : relative_range list option;
}

type deleted_chunks = {
  slots : slot list;
  by_id : (int, slot) Hashtbl.t;
  inline_by_start : (int, slot list) Hashtbl.t;
  decorations : Decoration.set;
}

let make_slot config original doc chunk =
  let id = Atomic.fetch_and_add next_block 1 in
  let inline =
    if config.allow_inline_diffs then inline_changes original doc chunk
    else None
  in
  let block = Decoration.widget ~block:true ~side:(-1) (Block.create id) in
  { id; block; chunk; inline }

(* Reuse active slots with the same relative changes, including relocated
   chunks. A widget holds no document or editor state. *)
let build_deleted state ~map_pos previous =
  let by_id = Hashtbl.create 16 and inline_by_start = Hashtbl.create 0 in
  let rec reuse (chunk : Chunk.t) = function
    | slot :: rest as slots ->
        let at = map_pos slot.chunk.from_b in
        if at > chunk.from_b then (None, slots)
        else if at = chunk.from_b && slot.chunk.changes == chunk.changes then
          (Some slot, rest)
        else reuse chunk rest
    | [] -> (None, [])
  in
  let slots, decorations =
    match
      ( Editor_state.facet state config,
        Editor_state.field_opt state Merge.chunks_field )
    with
    | Some config, Some chunks ->
        let original = get_original_doc state
        and doc = Editor_state.doc state in
        let rec build previous slots ranges = function
          | [] -> (List.rev slots, Decoration.set (List.rev ranges))
          | (chunk : Chunk.t) :: rest ->
              let known, remaining = reuse chunk previous in
              let slot =
                match known with
                | Some slot ->
                    if slot.chunk == chunk then slot else { slot with chunk }
                | None -> make_slot config original doc chunk
              in
              let pos = chunk.from_b in
              Hashtbl.add by_id slot.id slot;
              (if Option.is_some slot.inline then
                 let same_start =
                   Option.value
                     (Hashtbl.find_opt inline_by_start pos)
                     ~default:[]
                 in
                 Hashtbl.replace inline_by_start pos (slot :: same_start));
              let range = Decoration.range slot.block ~from:pos ~to_:pos in
              build remaining (slot :: slots) (range :: ranges) rest
        in
        build previous [] [] chunks
    | _ -> ([], Decoration.none)
  in
  { slots; by_id; inline_by_start; decorations }

let deleted_chunks =
  State_field.define
    ~create:(fun state -> build_deleted state ~map_pos:Fun.id [])
    ~update:(fun deleted tr ->
      let before = Transaction.start_state tr
      and after = Transaction.state tr in
      let config_changed =
        Editor_state.facet before config != Editor_state.facet after config
        || Editor_state.facet before Language.language
           != Editor_state.facet after Language.language
        || Editor_state.facet before deletion_highlighter
           != Editor_state.facet after deletion_highlighter
        || Editor_state.facet before Editor_state.phrases
           != Editor_state.facet after Editor_state.phrases
      in
      if config_changed then build_deleted after ~map_pos:Fun.id []
      else if
        Editor_state.field before Merge.chunks_field
        == Editor_state.field after Merge.chunks_field
      then deleted
      else
        let map_pos = Change_set.map_pos (Transaction.changes tr) ~assoc:1 in
        build_deleted after ~map_pos deleted.slots)
    ~provide:(fun field ->
      Facet.from_map Editor_view.decorations field (fun value ->
          Editor_view.Static value.decorations))
    ()

let override_inline ~gutter state (chunk : Chunk.t) =
  let deleted = Editor_state.field state deleted_chunks in
  let inline =
    Option.bind
      (Hashtbl.find_opt deleted.inline_by_start chunk.from_b)
      (List.find_map (fun slot ->
           if slot.chunk == chunk then slot.inline else None))
  in
  Option.map
    (fun inline ->
      let doc = Editor_state.doc state in
      let last_line = (Text.line_bounds_at doc (Chunk.end_b chunk)).number in
      let rec add_parts line_end ranges = function
        | part :: rest when chunk.from_b + part.to_ <= line_end ->
            let range =
              Decoration.range part.value ~from:(chunk.from_b + part.from)
                ~to_:(chunk.from_b + part.to_)
            in
            add_parts line_end (range :: ranges) rest
        | remaining -> (ranges, remaining)
      in
      let rec lines line_number ranges gutters parts =
        if line_number > last_line then
          ({ decorations = List.rev ranges; gutter = List.rev gutters }
            : Merge.chunk_decoration)
        else
          let line = Text.line_bounds doc line_number in
          let from = line.from in
          let range = Decoration.range inline_changed_line ~from ~to_:from in
          let gutters =
            if gutter then Gutter.at from inline_gutter :: gutters else gutters
          in
          let ranges, parts = add_parts line.to_ (range :: ranges) parts in
          lines (line_number + 1) ranges gutters parts
      in
      lines (Text.line_bounds_at doc chunk.from_b).number [] [] inline)
    inline

type segment = { text : Utf16.t; classes : string }

type deletion = {
  lines_before : segment list list;
  hidden : (int * (unit -> segment list list)) option;
  lines_after : segment list list;
  controls : bool;
}

type 'a span = { start : int; stop : int; value : 'a }

let deleted_spans changes =
  List.filter_map
    (fun (change : Diff.change) ->
      let start = max 0 change.from_a in
      if start < change.to_a then
        Some { start; stop = change.to_a; value = true }
      else None)
    changes

let syntax_spans state config (chunk : Chunk.t) text =
  if (not config.syntax_highlight_deletions) || chunk.to_a - chunk.from_a > 3000
  then []
  else
    match
      ( Editor_state.facet state Language.language,
        Editor_state.facet state deletion_highlighter )
    with
    | Some language, Some style ->
        let tree =
          Lezer.Parser.parse (Language.parser language)
            (Lezer.Input.of_text text)
        in
        let spans = ref [] in
        Highlight.highlight_tree tree
          ~put_style:(fun start stop value ->
            spans := { start; stop; value } :: !spans)
          [ Highlight.Highlighter.make ~style () ];
        List.rev !spans
    | _ -> []

let rec span_at spans at limit default =
  match spans with
  | span :: rest when span.stop <= at -> span_at rest at limit default
  | span :: _ when span.start <= at -> (spans, span.value, min limit span.stop)
  | span :: _ -> (spans, default, min limit span.start)
  | [] -> ([], default, limit)

let render_lines text ~offset deleted syntax =
  let length = Utf16.length text in
  let rec render at line_end deleted syntax line lines =
    if at = length then List.rev (List.rev line :: lines)
    else if at = line_end then
      let start = at + 1 in
      render start (next_lf text start) deleted syntax []
        (List.rev line :: lines)
    else
      let pos = offset + at and limit = offset + line_end in
      let deleted, changed, stop_deleted = span_at deleted pos limit false in
      let syntax, classes, stop_syntax = span_at syntax pos limit "" in
      let stop = min stop_deleted stop_syntax - offset in
      let classes = if changed then classes ^ " cm-deletedText" else classes in
      let segment = { text = Utf16.sub text at (stop - at); classes } in
      render stop line_end deleted syntax (segment :: line) lines
  in
  render 0 (next_lf text 0) deleted syntax [] []

let describe_deletion state config slot =
  let controls = match config.merge_controls with Hide -> false | _ -> true in
  let chunk = slot.chunk in
  if Option.is_some slot.inline || chunk.from_a >= chunk.to_a then
    { lines_before = []; hidden = None; lines_after = []; controls }
  else
    let original = get_original_doc state in
    let end_a = Chunk.end_a chunk in
    let start_line = (Text.line_bounds_at original chunk.from_a).number in
    let end_line = (Text.line_bounds_at original end_a).number in
    let deleted =
      if config.highlight_changes then deleted_spans chunk.changes else []
    in
    let slice from to_ =
      Text.slice_string original ~from:(chunk.from_a + from)
        ~to_:(chunk.from_a + to_) ()
      |> Utf16.compact
    in
    let length = end_a - chunk.from_a in
    if end_line - start_line <= 2000 then
      let text = slice 0 length in
      let syntax = syntax_spans state config chunk text in
      let lines_before = render_lines text ~offset:0 deleted syntax in
      { lines_before; hidden = None; lines_after = []; controls }
    else
      let half = (2000 / 2) - 1 in
      (* The pinned implementation uses these absolute line bounds as
         fragment offsets. Clip out-of-fragment endpoints for safe slicing. *)
      let gap_start = (Text.line_bounds original (start_line + half)).to_ in
      let gap_end = (Text.line_bounds original (end_line - half)).from in
      let render from to_ =
        let from = min length from and to_ = min length to_ in
        render_lines (slice from to_) ~offset:from deleted []
      in
      let lines_before = render 0 gap_start in
      let lines_after = render gap_end length in
      let hidden_from = min length (gap_start + 1) in
      let hidden_to = min length (gap_end - 1) in
      let hidden_text =
        Text.slice original
          ~from:(chunk.from_a + hidden_from)
          ~to_:(chunk.from_a + hidden_to) ()
      in
      let middle =
        lazy
          (render_lines
             (Text.to_string hidden_text)
             ~offset:hidden_from deleted [])
      in
      let hidden =
        Some (end_line - start_line - (half * 2), fun () -> Lazy.force middle)
      in
      { lines_before; hidden; lines_after; controls }

let deletion ~view widget =
  let state = Editor_view.state view in
  match
    ( Block.content widget,
      Editor_state.field_opt state deleted_chunks,
      Editor_state.facet state config )
  with
  | Some id, Some deleted, Some config ->
      Option.map
        (describe_deletion state config)
        (Hashtbl.find_opt deleted.by_id id)
  | _ -> None

let unified_merge_view ?(highlight_changes = true) ?(gutter = true)
    ?(syntax_highlight_deletions = true) ?(allow_inline_diffs = false)
    ?syntax_highlight_deletions_max_length:_ ?deleted_chunk_max_lines:_
    ?(merge_controls = Show) ?(diff_config = Merge.default_diff_config)
    ?collapse_unchanged ~original () =
  let original =
    match original with
    | Change_set.Text original -> original
    | String text -> split_original text
  in
  let compute chunks tr =
    let update =
      List.find_map
        (State_effect.get update_original_doc)
        (Transaction.effects tr)
    in
    let chunks =
      match update with
      | None -> chunks
      | Some { doc; changes } ->
          Chunk.update_a ~config:diff_config chunks ~a:doc
            ~b:(Editor_state.doc (Transaction.start_state tr))
            ~changes:(Change_set.desc changes)
    in
    if Transaction.doc_changed tr then
      Chunk.update_b ~config:diff_config chunks
        ~a:(get_original_doc (Transaction.state tr))
        ~b:(Transaction.new_doc tr)
        ~changes:(Change_set.desc (Transaction.changes tr))
    else chunks
  in
  State.Extension.group
    [
      Precedence.low Deco.decorate_chunks;
      State_field.extension deleted_chunks;
      Merge_theme.base;
      Facet.of_ Editor_view.editor_attributes
        (Editor_view.Static_attributes [ ("class", "cm-merge-b") ]);
      Facet.of_ Merge.compute_chunks compute;
      Facet.of_ Merge.config
        {
          side = B;
          sibling = None;
          highlight_changes;
          mark_gutter = gutter;
          override_chunk =
            (if allow_inline_diffs then Some (override_inline ~gutter) else None);
        };
      Facet.of_ config
        {
          highlight_changes;
          allow_inline_diffs;
          syntax_highlight_deletions;
          merge_controls;
        };
      State_field.init original_doc (fun _ -> original);
      (match collapse_unchanged with
      | Some options -> Deco.collapse_unchanged options
      | None -> State.Extension.empty);
      State_field.init Merge.chunks_field (fun state ->
          Chunk.build ~config:diff_config original (Editor_state.doc state));
    ]
