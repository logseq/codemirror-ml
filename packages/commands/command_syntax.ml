(* Adapted from CodeMirror Commands 6.11.2 (2d2511920a72) and Language 6.13.1
   (21a380682866), commands.ts and matchbrackets.ts (MIT, see LICENSE). *)

open Codemirror_ml_state
open Lezer_common
module Node = Tree.Syntax_node
module Language = Codemirror_ml_language.Language
module Range = Selection_range
module Selection = Editor_selection

type span = Command_pure_edit.span = { from : int; to_ : int }
type bracket_match = { start : span; end_ : span option; matched : bool }

let bracket_units = "()[]{}"

let bracket_index unit =
  if unit < 128 then String.index_opt bracket_units (Stdlib.Char.chr unit)
  else None

let direction forward = if forward then Tree.Right else Tree.Left

let bracket_prop forward =
  if forward then Node_prop.closed_by else Node_prop.opened_by

let child_in_direction forward =
  if forward then Node.child_after else Node.child_before

let matching_nodes forward node =
  match Node.prop node (bracket_prop forward) with
  | Some _ as names -> names
  | None -> (
      let name = Node.name node in
      if String.length name <> 1 then None
      else
        match String.index_opt bracket_units name.[0] with
        | Some index when index mod 2 = 0 = forward ->
            Some
              [
                String.make 1 bracket_units.[index + if forward then 1 else -1];
              ]
        | _ -> None)

let node_span node = { from = Node.from node; to_ = Node.to_ node }

let handle node =
  match Node.prop node Language.bracket_matching_handle with
  | Some get -> Option.map node_span (get node)
  | None -> Some (node_span node)

let match_marked forward token start matching =
  let next = if forward then Node.next_sibling else Node.prev_sibling in
  let rec scan depth = function
    | None -> { start; end_ = None; matched = false }
    | Some node ->
        if
          if forward then Node.from node >= Node.to_ token
          else Node.to_ node <= Node.from token
        then
          if
            depth = 0
            && Node.from node < Node.to_ node
            && List.mem (Node.name node) matching
          then { start; end_ = handle node; matched = true }
          else if Option.is_some (matching_nodes forward node) then
            scan (depth + 1) (next node)
          else if Option.is_some (matching_nodes (not forward) node) then
            if depth > 0 then scan (depth - 1) (next node)
            else
              let end_ =
                match handle node with
                | Some span when span.from < span.to_ -> Some span
                | _ -> None
              in
              { start; end_; matched = false }
          else scan depth (next node)
        else scan depth (next node)
  in
  let pos = if forward then Node.to_ token else Node.from token in
  scan 0
    (Option.bind (Node.parent token) (fun parent ->
         child_in_direction forward parent pos))

let match_plain state tree token_type pos forward =
  let doc = Editor_state.doc state in
  let length = Text.length doc in
  if if forward then pos = length else pos = 0 then None
  else
    let from = if forward then pos else pos - 1 in
    let start = { from; to_ = from + 1 } in
    let first = Editor_state.slice_doc state ~from ~to_:start.to_ () in
    let first =
      if Utf16.length first = 0 then None else bracket_index (Utf16.get first 0)
    in
    match first with
    | Some bracket when bracket mod 2 = 0 = forward ->
        let chunks =
          Text.iter_range doc ~from:pos ~to_:(if forward then length else 0) ()
        in
        let step = if forward then 1 else -1 in
        let rec next_chunk depth distance =
          ignore (Text.Cursor.next chunks);
          if Text.Cursor.done_ chunks then
            Some { start; end_ = None; matched = false }
          else if distance > 10_000 then None
          else
            let text = Text.Cursor.value chunks in
            let n = Utf16.length text in
            let base = if forward then pos + distance else pos - distance - n in
            let end_index = if forward then n else -1 in
            let rec scan depth i =
              if i = end_index then next_chunk depth (distance + n)
              else
                let from = base + i in
                match bracket_index (Utf16.get text i) with
                | Some found
                  when Node.node_type (Tree.resolve_inner ~side:Right tree from)
                       == token_type ->
                    if found mod 2 = 0 = forward then scan (depth + 1) (i + step)
                    else if depth = 1 then
                      Some
                        {
                          start;
                          end_ = Some { from; to_ = from + 1 };
                          matched = found / 2 = bracket / 2;
                        }
                    else scan (depth - 1) (i + step)
                | _ -> scan depth (i + step)
            in
            scan depth (if forward then 0 else n - 1)
        in
        next_chunk 0 0
    | _ -> None

let match_brackets state pos forward =
  let tree = Language.syntax_tree state in
  let node = Tree.resolve_inner ~side:(direction forward) tree pos in
  let rec find cur =
    match (matching_nodes forward cur, handle cur) with
    | Some matching, Some start
      when Node.from cur < Node.to_ cur
           &&
           if forward then pos >= start.from && pos < start.to_
           else pos > start.from && pos <= start.to_ ->
        match_marked forward cur start matching |> Option.some
    | _ -> (
        match Node.parent cur with
        | Some parent -> find parent
        | None -> match_plain state tree (Node.node_type node) pos forward)
  in
  find node

let interesting state node prop =
  let from = Node.from node and to_ = Node.to_ node in
  Option.is_some (Node.prop node prop)
  || to_ - from > 2
  || (to_ > from
     &&
     let text = Editor_state.slice_doc state ~from ~to_ () in
     let rec scan i =
       i < Utf16.length text
       &&
       match Utf16.get text i with
       | 44 | 46 | 59 | 58 -> scan (i + 1)
       | code -> (not (Command_pure_edit.is_space code)) || scan (i + 1)
     in
     scan 0)
  || Option.is_some (Node.first_child node)

let move state start ~forward =
  let head = Range.head start in
  let prop = bracket_prop forward in
  let rec scan node at =
    match child_in_direction forward node at with
    | Some next when interesting state next prop -> scan next at
    | Some next ->
        let boundary = if forward then Node.to_ next else Node.from next in
        if if forward then boundary > at else boundary < at then
          scan node boundary
        else node
    | None -> node
  in
  let node = scan (Tree.resolve_inner (Language.syntax_tree state) head) head in
  let from = Node.from node and to_ = Node.to_ node in
  let matching =
    if Option.is_none (Node.prop node prop) then None
    else
      match match_brackets state (if forward then from else to_) forward with
      | Some { matched = true; end_; _ } -> end_
      | _ -> None
  in
  let head =
    match matching with
    | Some span -> if forward then span.to_ else span.from
    | None -> if forward then to_ else from
  in
  Range.cursor ~assoc:(if forward then -1 else 1) head

let dispatch_selection ~state ~dispatch selection =
  dispatch
    (Editor_state.update state
       [
         Transaction.spec ~selection ~user_event:"select" ~scroll_into_view:true
           ();
       ]);
  true

let update_selection original how =
  Selection.create
    ~main_index:(Selection.main_index original)
    (List.map how (Selection.ranges original))

let to_matching_bracket extend ~state ~dispatch =
  let length = Text.length (Editor_state.doc state) in
  let found = ref false in
  let selected =
    update_selection (Editor_state.selection state) (fun range ->
        let head = Range.head range in
        let positions =
          [ (head, false); (head, true); (head - 1, true); (head + 1, false) ]
        in
        let matching =
          List.find_map
            (fun (pos, forward) ->
              if 0 <= pos && pos <= length then match_brackets state pos forward
              else None)
            positions
        in
        match matching with
        | Some { start; end_ = Some ending; _ } ->
            found := true;
            let head = if start.from = head then ending.to_ else ending.from in
            if extend then Range.range ~anchor:(Range.anchor range) head
            else Range.cursor head
        | _ -> range)
  in
  !found && dispatch_selection ~state ~dispatch selected

let cursor_matching_bracket = to_matching_bracket false
let select_matching_bracket = to_matching_bracket true

let select_parent_syntax ~state ~dispatch =
  let original = Editor_state.selection state in
  let tree = Language.syntax_tree state in
  let selection =
    update_selection original (fun range ->
        let from = Range.from range and to_ = Range.to_ range in
        let stack = Tree.resolve_stack ~side:Right tree from in
        let stack =
          if from <> to_ then stack
          else
            let before = Tree.resolve_stack ~side:Left tree from in
            if
              Node.from before.node >= Node.from stack.node
              && Node.to_ before.node <= Node.to_ stack.node
            then before
            else stack
        in
        let rec find (stack : Tree.node_iterator) =
          match stack.next () with
          | None -> range
          | Some next ->
              let left = Node.from stack.node and right = Node.to_ stack.node in
              if (left < from && right >= to_) || (right > to_ && left <= from)
              then Range.undirectional ~from:left right
              else find next
        in
        find stack)
  in
  (not (Selection.equal original selection ()))
  && dispatch_selection ~state ~dispatch selection

let matching_bracket_gap state ~pos =
  let node = Tree.resolve_inner (Language.syntax_tree state) pos in
  match (Node.child_before node pos, Node.child_after node pos) with
  | Some before, Some after
    when Node.to_ before <= pos && Node.from after >= pos ->
      let from = Node.to_ before and to_ = Node.from after in
      let doc = Editor_state.doc state in
      if
        (Text.line_bounds_at doc from).from
        <> (Text.line_bounds_at doc to_).from
        || not
             (Option.exists
                (List.mem (Node.name after))
                (Node.prop before Node_prop.closed_by))
      then None
      else
        let text = Editor_state.slice_doc state ~from ~to_ () in
        let rec blank i =
          i = Utf16.length text
          || (Command_pure_edit.is_space (Utf16.get text i) && blank (i + 1))
        in
        if blank 0 then Some { from; to_ } else None
  | _ -> None
