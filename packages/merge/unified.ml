(* Adapted from @codemirror/merge src/unified.ts at d206cc871bf9f8.
   Copyright (C) 2018-2022 by Marijn Haverbeke and others (MIT). *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Language = Codemirror_ml_language.Language
module Highlight = Codemirror_ml_lezer_highlight.Highlight
open State
open View

type control = Accept | Reject

type merge_controls =
  | Show
  | Hide
  | Custom of (control -> Merge_widget.action -> Merge_widget.node)

type original_doc_update = { doc : Text.t; changes : Change_set.t }

let update_original_doc = State_effect.define ()

let original_doc =
  State_field.define
    ~create:(fun _ -> Text.empty)
    ~update:(fun doc tr ->
      List.fold_left
        (fun doc item ->
          match State_effect.get update_original_doc item with
          | Some update -> update.doc
          | None -> doc)
        doc (Transaction.effects tr))
    ()

let get_original_doc state = Editor_state.field state original_doc

let original_doc_change_effect state changes =
  let doc = Change_set.apply changes (get_original_doc state) in
  State_effect.of_ update_original_doc { doc; changes }

let split_original text =
  let length = Utf16.length text in
  let rec lines acc start pos =
    if pos = length then List.rev (Utf16.sub text start (pos - start) :: acc)
    else if Utf16.get text pos = 0x0A then
      let stop =
        if pos > start && Utf16.get text (pos - 1) = 0x0D then pos - 1 else pos
      in
      lines (Utf16.sub text start (stop - start) :: acc) (pos + 1) (pos + 1)
    else lines acc start (pos + 1)
  in
  Text.of_lines (lines [] 0 0)

let chunk_at state pos =
  let at =
    match pos with
    | Some at -> at
    | None ->
        Selection_range.head
          (Editor_selection.main (Editor_state.selection state))
  in
  match Merge_state.get_chunks state with
  | Some (chunks, Some Merge_state.B)
    when Option.is_some (Editor_state.field_opt state original_doc) ->
      List.find_opt
        (fun chunk -> chunk.Chunk.from_b <= at && Chunk.end_b chunk >= at)
        chunks
  | _ -> None

let edit_chunk ~from ~to_ ~length insert =
  Change_set.Edit
    { from; to_ = Some (min length to_); insert = Some (String insert) }

let accept_chunk ?pos view =
  let state = Editor_view.state view in
  match chunk_at state pos with
  | None -> false
  | Some chunk ->
      let original = get_original_doc state in
      let length = Text.length original in
      let insert =
        Editor_state.slice_doc state ~from:chunk.from_b ~to_:(Chunk.end_b chunk)
          ()
      in
      let insert =
        if chunk.from_b <> chunk.to_b && chunk.to_a <= length then
          Utf16.append insert (Editor_state.line_break state)
        else insert
      in
      let changes =
        Change_set.of_spec ~length
          (edit_chunk ~length ~from:chunk.from_a ~to_:chunk.to_a insert)
      in
      let effects = [ original_doc_change_effect state changes ] in
      ignore
        (Editor_view.dispatch_specs view
           [ Transaction.spec ~effects ~user_event:"accept" () ]);
      true

let reject_chunk ?pos view =
  let state = Editor_view.state view in
  match chunk_at state pos with
  | None -> false
  | Some chunk ->
      let length = Text.length (Editor_state.doc state) in
      let insert =
        Text.slice_string (get_original_doc state) ~from:chunk.from_a
          ~to_:(Chunk.end_a chunk) ()
      in
      let insert =
        if chunk.from_a <> chunk.to_a && chunk.to_b <= length then
          Utf16.append insert (Editor_state.line_break state)
        else insert
      in
      let changes =
        edit_chunk ~length ~from:chunk.from_b ~to_:chunk.to_b insert
      in
      ignore
        (Editor_view.dispatch_specs view
           [ Transaction.spec ~changes ~user_event:"revert" () ]);
      true

let first_provider = function first :: _ -> Some first | [] -> None

let same_optional a b =
  match (a, b) with Some a, Some b -> a == b | None, None -> true | _ -> false

type deletion_style = Highlight.Tag.t list -> string option

let deletion_highlighter =
  Facet.define ~combine:first_provider ~compare:same_optional ()

type config = {
  allow_inline_diffs : bool;
  highlight_changes : bool;
  gutter : bool;
  syntax_highlight_deletions : bool;
  merge_controls : merge_controls;
}

let config = Facet.define ~combine:first_provider ~compare:same_optional ()
let element = Merge_widget.element
let text value = Merge_widget.Text value

let phrase state ?insert key =
  text (Utf16.of_utf8 (Editor_state.phrase state ?insert key))

let class_name name = [ ("class", name) ]
let class_element tag name = element ~attributes:(class_name name) tag

let buttons (accept_label, reject_label) = function
  | Hide -> []
  | (Show | Custom _) as controls ->
      let button control name label
          (command : ?pos:int -> Editor_view.t -> bool) =
        let action view ~pos =
          ignore (command ~pos view);
          true
        in
        match controls with
        | Custom render -> render control action
        | _ ->
            element
              ~attributes:[ ("name", name) ]
              ~on_mouse_down:action "button" [ label ]
      in
      [
        class_element "div" "cm-chunkButtons"
          [
            button Accept "accept" accept_label accept_chunk;
            button Reject "reject" reject_label reject_chunk;
          ];
      ]

type 'a span = { from : int; to_ : int; value : 'a }

(* Both sources are ordered, nonoverlapping ranges within the original
   document. Seek at each output boundary and combine their active classes. *)
let span_at spans pos limit default =
  let rec seek = function
    | span :: rest when span.to_ <= pos -> seek rest
    | span :: _ as spans when span.from <= pos ->
        (spans, span.value, min limit span.to_)
    | span :: _ as spans -> (spans, default, min limit span.from)
    | [] -> ([], default, limit)
  in
  seek spans

let deleted_spans (chunk : Chunk.t) =
  List.filter_map
    (fun (change : Diff.change) ->
      if change.from_a >= change.to_a then None
      else
        Some
          {
            from = chunk.from_a + max 0 change.from_a;
            to_ = chunk.from_a + change.to_a;
            value = true;
          })
    chunk.changes

let syntax_spans syntax (chunk : Chunk.t) text =
  if chunk.to_a - chunk.from_a > 3000 then []
  else
    match syntax with
    | Some (parser, style) ->
        let tree =
          Lezer_common.Parser.parse parser (Lezer_common.Input.of_text text)
        in
        let spans = ref [] in
        let put_style from to_ value =
          spans :=
            { from = chunk.from_a + from; to_ = chunk.from_a + to_; value }
            :: !spans
        in
        Highlight.highlight_tree tree ~put_style
          [ Highlight.Highlighter.make ~style () ];
        List.rev !spans
    | None -> []

let deleted_line = function
  | [] ->
      class_element "div" "cm-deletedLine" [ element "del" [ element "br" [] ] ]
  | nodes ->
      class_element "div" "cm-deletedLine" [ element "del" (List.rev nodes) ]

let render_deleted_lines ~from contents deleted syntax =
  let limit = Utf16.length contents in
  let rec newline pos =
    if pos = limit || Utf16.get contents pos = 0x0A then pos
    else newline (pos + 1)
  in
  let rec line_segments deleted syntax pos stop nodes =
    if pos = stop then (deleted, syntax, nodes)
    else
      let deleted, inside, bound =
        span_at deleted (from + pos) (from + stop) false
      in
      let syntax, cls, bound = span_at syntax (from + pos) bound "" in
      let next = bound - from in
      let node = text (Utf16.sub contents pos (next - pos)) in
      let cls =
        if inside then
          if cls = "" then "cm-deletedText" else cls ^ " cm-deletedText"
        else cls
      in
      let node = if cls = "" then node else class_element "span" cls [ node ] in
      line_segments deleted syntax next stop (node :: nodes)
  in
  let rec lines deleted syntax pos acc =
    let stop = newline pos in
    let deleted, syntax, segments = line_segments deleted syntax pos stop [] in
    let acc = deleted_line segments :: acc in
    if stop = limit then List.rev acc else lines deleted syntax (stop + 1) acc
  in
  lines deleted syntax 0 []

type body =
  | Empty
  | Whole
  | Split of { head_end : int; tail_start : int; label : Merge_widget.node }

let body_layout state doc (chunk : Chunk.t) =
  let first = Text.line_bounds_at doc chunk.from_a in
  let last = Text.line_bounds_at doc (Chunk.end_a chunk) in
  let max_lines = 2000 in
  if last.number - first.number <= max_lines then Whole
  else
    let half = (max_lines / 2) - 1 in
    let head = Text.line_bounds doc (first.number + half) in
    let tail = Text.line_bounds doc (last.number - half) in
    let label =
      phrase state
        ~insert:[ string_of_int (last.number - first.number - (half * 2)) ]
        "$ more lines"
    in
    Split { head_end = head.to_; tail_start = tail.from; label }

let deleted_body doc ~highlight_changes ~syntax (chunk : Chunk.t) layout =
  let deleted =
    if highlight_changes then lazy (deleted_spans chunk) else lazy []
  in
  let slice from to_ = Text.slice_string doc ~from ~to_ () in
  match layout with
  | Empty -> []
  | Whole ->
      let contents = slice chunk.from_a (Chunk.end_a chunk) in
      render_deleted_lines ~from:chunk.from_a contents (Lazy.force deleted)
        (syntax_spans syntax chunk contents)
  | Split { head_end; tail_start; label } ->
      let render from to_ =
        render_deleted_lines ~from (slice from to_) (Lazy.force deleted) []
      in
      let placeholder =
        element
          ~attributes:[ ("role", "button"); ("class", "cm-collapsedLines") ]
          "div" [ label ]
      in
      let reveal =
        Merge_widget.Reveal
          {
            placeholder;
            content =
              (fun () ->
                [ element "div" (render (head_end + 1) (tail_start - 1)) ]);
          }
      in
      List.concat
        [
          render chunk.from_a head_end;
          [ reveal ];
          render tail_start (Chunk.end_a chunk);
        ]

let deleted_widget state config doc labels syntax (chunk : Chunk.t)
    ~hide_content =
  let layout =
    if hide_content || chunk.from_a >= chunk.to_a then Empty
    else body_layout state doc chunk
  in
  let build () =
    let controls = buttons labels config.merge_controls in
    let body =
      deleted_body doc ~highlight_changes:config.highlight_changes ~syntax chunk
        layout
    in
    class_element "div" "cm-deletedChunk" (controls @ body)
  in
  let gutter_class =
    if config.gutter then Some "cm-deletedLineGutter" else None
  in
  Decoration.widget ~block:true ~side:(-1)
    (Merge_widget.lazy_widget ?gutter_class build)

let changed_text = Decoration.mark ~class_name:"cm-changedText" ()
let inline_changed_line = Decoration.line ~class_name:"cm-inlineChangedLine" ()
let inline_gutter = Gutter.marker ~element_class:"cm-inlineChangedLineGutter" ()

let line_count doc from to_ =
  (Text.line_bounds_at doc to_).number - (Text.line_bounds_at doc from).number
  + 1

let contains_lf doc ~from ~to_ =
  let cursor = Text.iter_range doc ~from ~to_ () in
  let rec segment_contains_lf text length i =
    i < length
    && (Utf16.get text i = 0x0A || segment_contains_lf text length (i + 1))
  in
  let rec seek () =
    let _ = Text.Cursor.next cursor in
    (not (Text.Cursor.done_ cursor))
    &&
    let text = Text.Cursor.value cursor in
    segment_contains_lf text (Utf16.length text) 0 || seek ()
  in
  seek ()

let inline_chunk state (chunk : Chunk.t) =
  let a = get_original_doc state and b = Editor_state.doc state in
  let lines_a = line_count a chunk.from_a (Chunk.end_a chunk) in
  let lines_b = line_count b chunk.from_b (Chunk.end_b chunk) in
  let limit = Chunk.end_a chunk - chunk.from_a - (lines_a * 2) in
  let rec build deleted acc = function
    | _ when deleted >= limit -> None
    | [] -> Some (List.rev acc)
    | (change : Diff.change) :: rest -> (
        let length = change.to_a - change.from_a in
        let deleted = deleted + length in
        if deleted >= limit then None
        else
          let from = change.from_b and to_ = change.to_b in
          let acc =
            if length = 0 then Some acc
            else
              let from_a = chunk.from_a + change.from_a in
              let to_a = chunk.from_a + change.to_a in
              if contains_lf a ~from:from_a ~to_:to_a then None
              else
                let build () =
                  let contents =
                    Text.slice_string a ~from:from_a ~to_:to_a ()
                  in
                  class_element "del" "cm-deletedText" [ text contents ]
                in
                let value =
                  Decoration.widget ~side:(-1) (Merge_widget.lazy_widget build)
                in
                Some ({ from; to_ = from; value } :: acc)
          in
          match acc with
          | None -> None
          | Some acc ->
              let acc =
                if from < to_ then { from; to_; value = changed_text } :: acc
                else acc
              in
              build deleted acc rest)
  in
  if lines_a = lines_b && lines_a < 10 then build 0 [] chunk.changes else None

type slot = {
  chunk : Chunk.t;
  block : Decoration.t;
  inline : Decoration.t span list option;
}

type deleted_chunks = {
  slots : slot list;
  at : (int, slot list) Hashtbl.t;
  decorations : Decoration.set;
}

let empty_deleted =
  { slots = []; at = Hashtbl.create 0; decorations = Decoration.none }

let chunks state = Option.join (Editor_state.field_opt state Merge_state.chunks)

let build_deleted state ?(map_pos = Fun.id) previous =
  match (Editor_state.facet state config, chunks state) with
  | Some config, Some chunks ->
      let doc = get_original_doc state in
      let labels = (phrase state "Accept", phrase state "Reject") in
      let syntax =
        if config.syntax_highlight_deletions then
          match
            ( Editor_state.facet state Language.language,
              Editor_state.facet state deletion_highlighter )
          with
          | Some language, Some style -> Some (Language.parser language, style)
          | _ -> None
        else None
      in
      let rec reuse (chunk : Chunk.t) = function
        | slot :: rest as slots ->
            let at = map_pos slot.chunk.from_b in
            if at < chunk.from_b then reuse chunk rest
            else if at > chunk.from_b then (None, slots)
            else if slot.chunk.changes == chunk.changes then (Some slot, rest)
            else (None, rest)
        | [] -> (None, [])
      in
      let at = Hashtbl.create 16 in
      let rec build old slots ranges = function
        | [] ->
            {
              slots = List.rev slots;
              at;
              decorations = Decoration.set (List.rev ranges);
            }
        | (chunk : Chunk.t) :: rest ->
            let known, remaining = reuse chunk old in
            let slot =
              match known with
              | Some slot ->
                  if slot.chunk == chunk then slot else { slot with chunk }
              | None ->
                  let inline =
                    if config.allow_inline_diffs then inline_chunk state chunk
                    else None
                  in
                  let block =
                    deleted_widget state config doc labels syntax chunk
                      ~hide_content:(Option.is_some inline)
                  in
                  { chunk; block; inline }
            in
            (if Option.is_some slot.inline then
               let same_start =
                 Option.value (Hashtbl.find_opt at chunk.from_b) ~default:[]
               in
               Hashtbl.replace at chunk.from_b (slot :: same_start));
            let range =
              Decoration.range slot.block ~from:chunk.from_b ~to_:chunk.from_b
            in
            build remaining (slot :: slots) (range :: ranges) rest
      in
      build previous [] [] chunks
  | _ -> empty_deleted

let deleted_chunks =
  State_field.define
    ~create:(fun state -> build_deleted state [])
    ~update:(fun deleted tr ->
      let before = Transaction.start_state tr
      and after = Transaction.state tr in
      if
        Editor_state.facet before config != Editor_state.facet after config
        || Editor_state.facet before Language.language
           != Editor_state.facet after Language.language
        || Editor_state.facet before deletion_highlighter
           != Editor_state.facet after deletion_highlighter
        || Editor_state.facet before Editor_state.phrases
           != Editor_state.facet after Editor_state.phrases
      then build_deleted after []
      else if chunks before == chunks after then deleted
      else
        build_deleted after deleted.slots
          ~map_pos:(Change_set.map_pos (Transaction.changes tr)))
    ~provide:(fun field ->
      Facet.from_map Editor_view.decorations field (fun deleted ->
          Editor_view.Static deleted.decorations))
    ()

let override_inline ~gutter state (chunk : Chunk.t) =
  let deleted = Editor_state.field state deleted_chunks in
  let slot = Hashtbl.find_opt deleted.at chunk.from_b in
  let parts =
    Option.bind slot
      (List.find_map (fun slot ->
           if slot.chunk == chunk then slot.inline else None))
  in
  Option.map
    (fun parts ->
      let doc = Editor_state.doc state in
      let first = Text.line_bounds_at doc chunk.from_b in
      let last = Text.line_bounds_at doc (Chunk.end_b chunk) in
      let base = chunk.from_b in
      let part_ranges =
        List.map
          (fun span ->
            Decoration.range span.value ~from:(base + span.from)
              ~to_:(base + span.to_))
          parts
      in
      let rec lines line ranges gutters =
        if line > last.number then (List.rev ranges, List.rev gutters)
        else
          let at = (Text.line_bounds doc line).from in
          let range = Decoration.range inline_changed_line ~from:at ~to_:at in
          let gutters =
            if gutter then Gutter.at at inline_gutter :: gutters else gutters
          in
          lines (line + 1) (range :: ranges) gutters
      in
      lines first.number (List.rev part_ranges) [])
    parts

let unified_merge_view ?(highlight_changes = true) ?(gutter = true)
    ?(syntax_highlight_deletions = true) ?(allow_inline_diffs = false)
    ?syntax_highlight_deletions_max_length:_ ?deleted_chunk_max_lines:_
    ?(merge_controls = Show) ?(diff_config = Merge_state.default_diff_config)
    ?collapse_unchanged ~original () =
  let original =
    match original with
    | Change_set.Text original -> original
    | String text -> split_original text
  in
  let compute chunks tr =
    let original_change =
      List.find_map
        (State_effect.get update_original_doc)
        (Transaction.effects tr)
    in
    let chunks =
      match original_change with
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
  let override_chunk =
    if allow_inline_diffs then Some (override_inline ~gutter) else None
  in
  State.Extension.group
    [
      Merge_deco.decorate_chunks;
      State_field.extension deleted_chunks;
      Facet.of_ Editor_view.editor_attributes
        (Editor_view.Static_attributes (class_name "cm-merge-b"));
      Facet.of_ Merge_state.compute_chunks compute;
      Facet.of_ Merge_state.config
        {
          side = B;
          sibling = None;
          highlight_changes;
          mark_gutter = gutter;
          override_chunk;
        };
      Facet.of_ config
        {
          allow_inline_diffs;
          highlight_changes;
          gutter;
          syntax_highlight_deletions;
          merge_controls;
        };
      State_field.init original_doc (fun _ -> original);
      (match collapse_unchanged with
      | Some options -> Merge_deco.collapse_unchanged options
      | None -> State.Extension.empty);
      State_field.init Merge_state.chunks (fun state ->
          Some
            (Chunk.build ~config:diff_config original (Editor_state.doc state)));
    ]
