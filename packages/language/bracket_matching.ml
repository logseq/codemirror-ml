(* Ported from @codemirror/language src/matchbrackets.ts at
   21a38068286652eceb17d8e02da88cbed52f8263.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT license. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Editor = View.Editor_view
module Decoration = View.Decoration
module Update = View.View_update
module Tree = Lezer_common.Tree
module Node = Tree.Syntax_node
module Cursor = Tree.Tree_cursor
module Node_type = Lezer_common.Node_type
module Node_prop = Lezer_common.Node_prop
module Range = Lezer_common.Range

type direction = Forward | Backward
type match_result = { start : Range.t; finish : Range.t option; matched : bool }

let brackets = "()[]{}"
let max_scan_distance = 10_000
let is_opening index = index mod 2 = 0

let index_of_unit code =
  if code > 127 then -1
  else
    match String.index_opt brackets (Char.chr code) with
    | None -> -1
    | Some index -> index

let matching_nodes direction node_type =
  let prop, offset =
    match direction with
    | Forward -> (Node_prop.closed_by, 1)
    | Backward -> (Node_prop.opened_by, -1)
  in
  match Node_type.prop node_type prop with
  | Some _ as matching -> matching
  | None ->
      let name = Node_type.name node_type in
      if String.length name <> 1 then None
      else
        let index = index_of_unit (Char.code name.[0]) in
        if index < 0 || is_opening index <> (direction = Forward) then None
        else Some [ String.make 1 brackets.[index + offset] ]

let handle node =
  match Node.prop node Language.bracket_matching_handle with
  | None -> Some node
  | Some select -> select node

let node_range node = Range.make ~from:(Node.from node) ~to_:(Node.to_ node)
let nonempty node = Node.from node < Node.to_ node

let match_marked direction token start names =
  let token_from = Node.from token and token_to = Node.to_ token in
  let opposite, first, step, past_token =
    match direction with
    | Forward ->
        ( Backward,
          (fun cursor -> Cursor.child_after cursor token_to),
          Cursor.next_sibling,
          fun cursor -> token_to <= Cursor.from cursor )
    | Backward ->
        ( Forward,
          (fun cursor -> Cursor.child_before cursor token_from),
          Cursor.prev_sibling,
          fun cursor -> Cursor.to_ cursor <= token_from )
  in
  let unmatched = { start; finish = None; matched = false } in
  let rec scan cursor depth =
    let next depth = if step cursor then scan cursor depth else unmatched in
    if not (past_token cursor) then next depth
    else
      let node_type = Cursor.node_type cursor in
      if
        depth = 0
        && Cursor.from cursor < Cursor.to_ cursor
        && List.mem (Node_type.name node_type) names
      then
        {
          start;
          finish = Option.map node_range (handle (Cursor.node cursor));
          matched = true;
        }
      else if Option.is_some (matching_nodes direction node_type) then
        next (depth + 1)
      else if Option.is_none (matching_nodes opposite node_type) then next depth
      else if depth > 0 then next (depth - 1)
      else
        {
          unmatched with
          finish =
            (match handle (Cursor.node cursor) with
            | Some node when nonempty node -> Some (node_range node)
            | _ -> None);
        }
  in
  match Node.parent token with
  | None -> unmatched
  | Some parent ->
      let cursor = Node.cursor parent in
      if first cursor then scan cursor 0 else unmatched

let match_plain doc tree token_type pos direction =
  let length = State.Text.length doc in
  let forward = direction = Forward in
  if (forward && pos = length) || ((not forward) && pos = 0) then None
  else
    let at = if forward then pos else pos - 1 in
    let chunk_start, chunk = State.Text.chunk_at doc at in
    let bracket = index_of_unit (State.Utf16.get chunk (at - chunk_start)) in
    if bracket < 0 || is_opening bracket <> forward then None
    else
      let start = Range.make ~from:at ~to_:(at + 1) in
      let unmatched = Some { start; finish = None; matched = false } in
      let cursor =
        State.Text.iter_range doc ~from:pos
          ~to_:(if forward then length else 0)
          ()
      in
      let no_syntax = tree == Tree.empty in
      let increment = if forward then 1 else -1 in
      (* The upstream scan limit is checked between text chunks. *)
      let rec chunks distance depth =
        let cursor = State.Text.Cursor.next cursor in
        if State.Text.Cursor.done_ cursor then unmatched
        else if distance > max_scan_distance then None
        else
          let text = State.Text.Cursor.value cursor in
          let size = State.Utf16.length text in
          let base =
            if forward then pos + distance else pos - distance - size
          in
          let stop = if forward then size else -1 in
          let rec scan index depth =
            if index = stop then chunks (distance + size) depth
            else
              let found = index_of_unit (State.Utf16.get text index) in
              let at = base + index in
              if
                found < 0
                || (not no_syntax)
                   && Node.node_type (Tree.resolve_inner tree ~side:Right at)
                      != token_type
              then scan (index + increment) depth
              else if is_opening found = forward then
                scan (index + increment) (depth + 1)
              else if depth = 1 then
                Some
                  {
                    start;
                    finish = Some (Range.make ~from:at ~to_:(at + 1));
                    matched = found / 2 = bracket / 2;
                  }
              else scan (index + increment) (depth - 1)
          in
          scan (if forward then 0 else size - 1) depth
      in
      chunks 0 0

let match_at ~structural_only doc tree pos direction =
  let fallback node_type =
    if structural_only then None else match_plain doc tree node_type pos direction
  in
  if tree == Tree.empty then fallback Node_type.none
  else
    let side =
      match direction with Forward -> Tree.Right | Backward -> Left
    in
    let inner = Tree.resolve_inner tree ~side pos in
    let within_handle node =
      match direction with
      | Forward -> Node.from node <= pos && pos < Node.to_ node
      | Backward -> Node.from node < pos && pos <= Node.to_ node
    in
    let rec ancestors = function
      | None -> fallback (Node.node_type inner)
      | Some node -> (
          match matching_nodes direction (Node.node_type node) with
          | Some names when nonempty node -> (
              match handle node with
              | Some selected when within_handle selected ->
                  Some (match_marked direction node (node_range selected) names)
              | _ -> ancestors (Node.parent node))
          | _ -> ancestors (Node.parent node))
    in
    ancestors (Some inner)

let match_cursor ~structural_only doc tree head =
  let length = State.Text.length doc in
  let match_at = match_at ~structural_only doc tree in
  let or_else result next =
    match result with Some _ -> result | None -> next ()
  in
  let before =
    or_else (match_at head Backward) (fun () ->
        if head > 0 then match_at (head - 1) Forward else None)
  in
  or_else before (fun () ->
      or_else (match_at head Forward) (fun () ->
          if head < length then match_at (head + 1) Backward else None))

let match_mark = Decoration.mark ~class_name:"cm-matchingBracket" ()
let mismatch_mark = Decoration.mark ~class_name:"cm-nonmatchingBracket" ()

let decorations state =
  let doc = State.Editor_state.doc state in
  let tree = Language.syntax_tree state in
  let structural_only =
    match State.Editor_state.facet state Language.language with
    | None -> false
    | Some language ->
        (match
           State.Editor_state.facet state (Language.data language)
           |> Language.Data.get_all Language.Data.bracket_matching_structural_only
         with
        | value :: _ -> value
        | [] -> false)
  in
  let ranges =
    State.Editor_selection.ranges (State.Editor_state.selection state)
  in
  let add acc selection =
    if not (State.Selection_range.is_empty selection) then acc
    else
      match
        match_cursor ~structural_only doc tree (State.Selection_range.head selection)
      with
      | None -> acc
      | Some { start; finish; matched } -> (
          let mark = if matched then match_mark else mismatch_mark in
          let range r = Decoration.range mark ~from:r.Range.from ~to_:r.to_ in
          let acc = range start :: acc in
          match finish with None -> acc | Some finish -> range finish :: acc)
  in
  Decoration.set (List.rev (List.fold_left add [] ranges))

type plugin = { mutable decorations : Decoration.set; mutable paused : bool }

let matcher =
  let create view () =
    { decorations = decorations (Editor.state view); paused = false }
  in
  let update model update =
    if Update.doc_changed update || Update.selection_set update || model.paused
       || List.exists State.Transaction.reconfigured (Update.transactions update)
       || Language.syntax_tree (Update.start_state update)
          != Language.syntax_tree (Update.state update)
    then
      if Editor.composing (Update.view update) then (
        let changes = State.Change_set.desc (Update.changes update) in
        model.decorations <- Decoration.map model.decorations changes;
        model.paused <- true)
      else (
        model.decorations <- decorations (Update.state update);
        model.paused <- false)
  in
  Editor.Plugin.define create
    ~spec:{ View.View_plugin.default_spec with update }
    ~decorations:(fun model -> model.decorations)

let base_theme =
  Editor.base_theme
    [
      ( "&.cm-focused .cm-matchingBracket",
        Some [ ("background-color", Style_mod.Value "#328c8252") ] );
      ( "&.cm-focused .cm-nonmatchingBracket",
        Some [ ("background-color", Style_mod.Value "#bb555544") ] );
    ]
  |> Result.get_ok

let enabled =
  State.Extension.group [ Editor.Plugin.extension matcher; base_theme ]

let extension () = enabled
