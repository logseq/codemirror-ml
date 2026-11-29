(* Adapted from CodeMirror @codemirror/commands 6.11.2 at
   2d2511920a7201ba65e3a9d86e5bd941aef8dc25 (MIT, see LICENSE). *)

open Codemirror_ml_state
open Command_pure_edit
module Indent = Codemirror_ml_language.Indent

module Planner_text = struct
  type t = { doc : Text.t; mutable cached_line : Text.line option }

  let of_doc doc = { doc; cached_line = None }
  let length text = Text.length text.doc
  let line_count text = Text.lines text.doc

  (* A planner may inspect every code unit of a line. Reuse the materialized
     line across those lookups, even when that line spans many rope chunks. *)
  let remember text line =
    text.cached_line <- Some line;
    line

  let text_line text number =
    match text.cached_line with
    | Some line when line.number = number -> line
    | _ -> remember text (Text.line text.doc number)

  let text_line_at text pos =
    match text.cached_line with
    | Some line when line.from <= pos && pos <= line.to_ -> line
    | _ -> remember text (Text.line_at text.doc pos)

  let describe ~number ~from ~to_ = { number; line_span = { from; to_ } }

  let line text number =
    match text.cached_line with
    | Some line when line.number = number -> describe ~number ~from:line.from ~to_:line.to_
    | _ ->
        let bounds = Text.line_bounds text.doc number in
        describe ~number ~from:bounds.from ~to_:bounds.to_

  let line_at text pos =
    match text.cached_line with
    | Some line when line.from <= pos && pos <= line.to_ ->
        describe ~number:line.number ~from:line.from ~to_:line.to_
    | _ ->
        let bounds = Text.line_bounds_at text.doc pos in
        describe ~number:bounds.number ~from:bounds.from ~to_:bounds.to_

  let code_unit text pos =
    let line = text_line_at text pos in
    if pos = line.to_ then 10 else Utf16.get line.text (pos - line.from)

  let slice text { from; to_ } = of_doc (Text.slice text.doc ~from ~to_ ())
  let of_units units = of_doc (Text.of_lines [ units ])
  let of_code_units units = of_units (Utf16.of_code_units units)
  let concat = function
    | [] -> of_doc Text.empty
    | first :: rest ->
        of_doc (List.fold_left (fun doc next -> Text.append doc next.doc) first.doc rest)

  let empty = of_doc Text.empty
  let line_break = of_doc (Text.of_lines [ Utf16.empty; Utf16.empty ])
end

module Edit = Make (Planner_text)

type indentation_request =
  | Selected_line of { line_start : int; previous : line_start:int -> int option }
  | Simulated_break of simulated_break

type indentation_provider = Editor_state.t -> indentation_request -> int option
type bracket_gap_provider = Editor_state.t -> pos:int -> span option

let indentation_service = Facet.define_list ()
let matching_bracket_gap = Facet.define_list ()
let announce = State_effect.define ()

let indent_unit_facet =
  Facet.define
    ~combine:(function [] -> None | unit :: _ -> Some unit)
    ~compare:(Option.equal Utf16.equal) ()

let indent_unit unit =
  Edit.indentation ~tab_size:1 ~unit:(Planner_text.of_units unit)
  |> Result.map (fun _ -> Facet.of_ indent_unit_facet unit)

let state_indent_unit state =
  match Editor_state.facet state indent_unit_facet with
  | Some unit -> unit
  | None ->
      let unit = Indent.get_state_indent_unit state in
      Indent.state_indent_string state ~columns:unit

let indentation state =
  let unit = Planner_text.of_units (state_indent_unit state) in
  Edit.indentation ~unit ~tab_size:(Editor_state.tab_size state)

let indentation_width state =
  state_indent_unit state
  |> Column.count_column ~tab_size:(Editor_state.tab_size state)

let assoc_of_int assoc = if assoc < 0 then Before else if assoc > 0 then After else Neutral
let int_of_assoc = function Before -> -1 | Neutral -> 0 | After -> 1

let planner_range range =
  { anchor = Selection_range.anchor range;
    head = Selection_range.head range;
    assoc = assoc_of_int (Selection_range.assoc range) }

let selection_range { anchor; head; assoc } =
  Selection_range.range ~anchor ~assoc:(int_of_assoc assoc) head

let planner_ranges selection = List.map planner_range (Editor_selection.ranges selection)

let replace from to_ insert = Change_set.Edit { from; to_ = Some to_; insert = Some insert }

let structural_insert text = Change_set.Text text.Planner_text.doc

let string_insert ~line_separator text =
  Change_set.String (Text.slice_string text.Planner_text.doc ~line_separator ())

let spec_of_changes ?(insert_as = structural_insert) changes =
  Change_set.Specs
    (List.map
       (fun { span = { from; to_ }; insert } ->
         replace from to_ (insert_as insert))
       changes)

let range_change ?insert_as original { changes; selection } : Editor_state.range_change =
  { range = (match selection with None -> original | Some range -> selection_range range);
    changes = (match changes with [] -> None | _ -> Some (spec_of_changes ?insert_as changes));
    effects = [] }

let dispatch_spec state dispatch spec =
  dispatch (Editor_state.update state [ spec ]);
  true

let dispatch_ranges state dispatch ranges ~event ~scroll ?(effects = []) () =
  dispatch
    (Editor_state.update state
       [ ranges; Transaction.spec ~user_event:event ~scroll_into_view:scroll ~effects () ]);
  true

let dispatch_selection ?(scroll = true) state dispatch selection =
  dispatch_spec state dispatch
    (Transaction.spec ~selection ~scroll_into_view:scroll ~user_event:"select" ())

let modify_selection state dispatch ~include_assoc f =
  let original = Editor_state.selection state in
  let selection =
    Editor_selection.create ~main_index:(Editor_selection.main_index original)
      (List.map f (Editor_selection.ranges original))
  in
  not (Editor_selection.equal selection original ~include_assoc ())
  && dispatch_selection state dispatch selection

let forward = function Forward -> true | Backward -> false

let cluster_break ~direction (line : Text.line) pos =
  line.from
  + Grapheme.find_cluster_break line.text ~forward:(forward direction) (pos - line.from)

let by_char_logical direction doc range =
  let pos = Selection_range.head range in
  let line = Planner_text.text_line_at doc pos in
  let target, assoc =
    match direction with
    | Forward when pos = line.to_ -> (min (Planner_text.length doc) (pos + 1), -1)
    | Backward when pos = line.from -> (max 0 (pos - 1), 1)
    | Forward -> (cluster_break ~direction line pos, -1)
    | Backward -> (cluster_break ~direction line pos, 1)
  in
  Selection_range.cursor ~assoc target

let cursor_char_logical direction ~state ~dispatch =
  let doc = Planner_text.of_doc (Editor_state.doc state) in
  modify_selection state dispatch ~include_assoc:true (fun range ->
      if Selection_range.is_empty range then by_char_logical direction doc range
      else
        let boundary = if forward direction then Selection_range.to_ else Selection_range.from in
        Selection_range.cursor (boundary range))

let select_char_logical direction ~state ~dispatch =
  let doc = Planner_text.of_doc (Editor_state.doc state) in
  modify_selection state dispatch ~include_assoc:false (fun range ->
      let anchor = Selection_range.anchor range and head = Selection_range.head range in
      let range =
        if Selection_range.is_undirectional range && (head >= anchor) <> forward direction then
          Selection_range.range ~anchor:head anchor
        else range
      in
      let cursor = by_char_logical direction doc range in
      Selection_range.range ~anchor:(Selection_range.anchor range)
        ~assoc:(Selection_range.assoc cursor) (Selection_range.head cursor))

let cursor_char_forward_logical = cursor_char_logical Forward
let cursor_char_backward_logical = cursor_char_logical Backward
let select_char_forward_logical = select_char_logical Forward
let select_char_backward_logical = select_char_logical Backward

let doc_boundary direction ~extend ~state ~dispatch =
  let head = if forward direction then Text.length (Editor_state.doc state) else 0 in
  let anchor =
    if extend then Selection_range.anchor (Editor_selection.main (Editor_state.selection state))
    else head
  in
  dispatch_selection state dispatch (Editor_selection.single ~head anchor)

let cursor_doc_start = doc_boundary Backward ~extend:false
let cursor_doc_end = doc_boundary Forward ~extend:false
let select_doc_start = doc_boundary Backward ~extend:true
let select_doc_end = doc_boundary Forward ~extend:true

let select_all ~state ~dispatch =
  let head = Text.length (Editor_state.doc state) in
  dispatch_selection ~scroll:false state dispatch (Editor_selection.single ~head 0)

let select_line ~state ~dispatch =
  let doc = Planner_text.of_doc (Editor_state.doc state) in
  let ranges =
    Edit.selected_line_blocks doc (planner_ranges (Editor_state.selection state))
    |> List.map (fun { block_span = { from; to_ }; _ } ->
           Selection_range.undirectional ~from (min (Planner_text.length doc) (to_ + 1)))
  in
  dispatch_selection ~scroll:false state dispatch (Editor_selection.create ranges)

let selected_line_spans state =
  let doc = Planner_text.of_doc (Editor_state.doc state) in
  Edit.selected_line_blocks doc (planner_ranges (Editor_state.selection state))
  |> List.map (fun block -> block.block_span)

let simplify_selection ~state ~dispatch =
  let original = Editor_state.selection state in
  match Editor_selection.ranges original with
  | [ range ] when Selection_range.is_empty range -> false
  | [ range ] ->
      dispatch_selection state dispatch (Editor_selection.single (Selection_range.head range))
  | _ -> dispatch_selection state dispatch (Editor_selection.as_single original)

let group_services state doc at skip_atomic =
  let classify_cluster = lazy (Editor_state.char_categorizer state at) in
  (* A range always uses its starting language data. Cache classifications
     of repeated single-unit ASCII clusters within that range. *)
  let ascii = lazy (Bytes.make 128 '\000') in
  let classify text start length =
    match (Lazy.force classify_cluster) (Utf16.sub text start length) with
    | Char_category.Word -> Word
    | Char_category.Space -> Space
    | Char_category.Other -> Other
  in
  let categorize ~at:_ { from; to_ } =
    let line = Planner_text.text_line_at doc from in
    let start = from - line.from and length = to_ - from in
    let code = Utf16.get line.text start in
    if length <> 1 || code >= 128 then classify line.text start length
    else
      let cache = Lazy.force ascii in
      match Bytes.get cache code with
      | 'w' -> Word
      | 's' -> Space
      | 'o' -> Other
      | _ ->
          let category = classify line.text start length in
          Bytes.set cache code (match category with Word -> 'w' | Space -> 's' | Other -> 'o');
          category
  in
  { cluster_break = (fun ~line ~pos direction ->
        cluster_break ~direction (Planner_text.text_line doc line.number) pos);
    categorize;
    skip_atomic =
      (fun ~pos direction -> skip_atomic ~forward:(forward direction) pos);
  }

let delete_group_with ~skip_atomic ~announce_view ~forward:forward_ ~state
    ~dispatch =
  let direction = if forward_ then Forward else Backward in
  if Editor_state.read_only state then false
  else
    let doc = Planner_text.of_doc (Editor_state.doc state) in
    let event = ref "delete.selection" and changed = ref false in
    let ranges =
      Editor_state.change_by_range state (fun original ->
          let range = planner_range original in
          let services = group_services state doc range.head skip_atomic in
          let edit, positional = Edit.delete_group services direction doc range in
          (match positional with
          | Some Forward -> event := "delete.forward"
          | Some Backward -> event := "delete.backward"
          | None -> ());
          if edit.changes <> [] then changed := true;
          range_change original edit)
    in
    !changed
    &&
    let effects =
      if !event = "delete.selection" then
        let phrase = Editor_state.phrase state "Selection deleted" in
        let effects = [ State_effect.of_ announce phrase ] in
        Option.fold ~none:effects
          ~some:(fun emit -> emit phrase :: effects)
          announce_view
      else []
    in
    dispatch_ranges state dispatch ranges ~event:!event ~scroll:true ~effects ()

let delete_group ~forward =
  delete_group_with
    ~skip_atomic:(fun ~forward:_ pos -> pos)
    ~announce_view:None ~forward

let delete_group_backward = delete_group ~forward:false
let delete_group_forward = delete_group ~forward:true

let delete_trailing_whitespace ~state ~dispatch =
  if Editor_state.read_only state then false
  else
    let doc = Planner_text.of_doc (Editor_state.doc state) in
    match Edit.delete_trailing_whitespace doc with
    | [] -> false
    | changes ->
        dispatch_spec state dispatch
          (Transaction.spec ~changes:(spec_of_changes changes) ~user_event:"delete" ())

let structural_break = Change_set.Text Planner_text.line_break.doc

let split_line ~state ~dispatch =
  if Editor_state.read_only state then false
  else
    let ranges =
      Editor_state.change_by_range state (fun original ->
          let from = Selection_range.from original and to_ = Selection_range.to_ original in
          { range = Selection_range.cursor from;
            changes = Some (replace from to_ structural_break); effects = [] })
    in
    dispatch_ranges state dispatch ranges ~event:"input" ~scroll:true ()

let transpose_chars ~state ~dispatch =
  if Editor_state.read_only state then false
  else
    let doc = Editor_state.doc state in
    let cached_doc = Planner_text.of_doc doc in
    let changed = ref false in
    let ranges =
      Editor_state.change_by_range state (fun range ->
          let pos = Selection_range.from range in
          if not (Selection_range.is_empty range) || pos = 0 || pos = Text.length doc then
            { range; changes = None; effects = [] }
          else
            let line = Planner_text.text_line_at cached_doc pos in
            let from = if pos = line.from then pos - 1 else cluster_break ~direction:Backward line pos in
            let to_ = if pos = line.to_ then pos + 1 else cluster_break ~direction:Forward line pos in
            let insert =
              Text.append (Text.slice doc ~from:pos ~to_ ()) (Text.slice doc ~from ~to_:pos ())
            in
            changed := true;
            { range = Selection_range.cursor to_;
              changes = Some (replace from to_ (Change_set.Text insert)); effects = [] })
    in
    !changed && dispatch_ranges state dispatch ranges ~event:"move.character" ~scroll:true ()

let move_line direction ~state ~dispatch =
  if Editor_state.read_only state then false
  else
    let original = Editor_state.selection state in
    let doc = Planner_text.of_doc (Editor_state.doc state) in
    match Edit.move_lines direction doc (planner_ranges original) with
    | None -> false
    | Some { move_changes; selection_candidates } ->
        let ranges = List.map selection_range selection_candidates in
        (* Upstream drops ranges on an immovable block and keeps the numeric
           main index. If that index no longer exists, use the last survivor. *)
        let main_index = min (Editor_selection.main_index original) (List.length ranges - 1) in
        let selection = Editor_selection.create ~main_index ranges in
        let insert_as = string_insert ~line_separator:(Editor_state.line_break state) in
        dispatch_spec state dispatch
          (Transaction.spec ~changes:(spec_of_changes ~insert_as move_changes) ~selection
             ~user_event:"move.line" ~scroll_into_view:true ())

let move_line_up = move_line Backward
let move_line_down = move_line Forward

let copy_line direction ~state ~dispatch =
  if Editor_state.read_only state then false
  else
    let original = Editor_state.selection state in
    let doc = Planner_text.of_doc (Editor_state.doc state) in
    let separator = Editor_state.line_break state in
    let changes =
      Edit.selected_line_blocks doc (planner_ranges original)
      |> List.map (fun { block_span = { from; to_ }; _ } ->
             (* Upstream joins the copied lines with LF before string insertion.
                For a custom separator those LFs can become literal code units. *)
             let contents = Text.slice_string doc.doc ~from ~to_ () in
             let boundary, insert =
               match direction with
               | Forward -> (from, Utf16.append contents separator)
               | Backward -> (to_, Utf16.append separator contents)
             in
             replace boundary boundary (Change_set.String insert))
      |> fun edits -> Editor_state.changes state (Change_set.Specs edits)
    in
    let assoc = if forward direction then 1 else -1 in
    let selection = Editor_selection.map original ~assoc (Change_set.desc changes) in
    dispatch_spec state dispatch
      (Transaction.spec ~changes:(Change_set.Set changes) ~selection ~user_event:"input.copyline"
         ~scroll_into_view:true ())

let copy_line_up = copy_line Backward
let copy_line_down = copy_line Forward

let insert_newline ~state ~dispatch =
  dispatch_ranges state dispatch (Editor_state.replace_selection state structural_break)
    ~event:"input" ~scroll:true ()

let insert_newline_keep_indent ~state ~dispatch =
  let doc = Planner_text.of_doc (Editor_state.doc state) in
  let insert_as = string_insert ~line_separator:(Editor_state.line_break state) in
  let ranges =
    Editor_state.change_by_range state (fun original ->
        range_change ~insert_as original (Edit.insert_newline_keep_indent doc (planner_range original)))
  in
  dispatch_ranges state dispatch ranges ~event:"input" ~scroll:true ()

let with_indentation state f =
  if Editor_state.read_only state then false
  else match indentation state with Ok config -> f config | Error _ -> false

let rendered_ascii_brackets state pos =
  let text = Editor_state.slice_doc state ~from:(pos - 1) ~to_:(pos + 1) () in
  let rec scan index =
    index + 1 < Utf16.length text
    && (is_matching_ascii_pair (Utf16.get text index) (Utf16.get text (index + 1))
        || scan (index + 1))
  in
  scan 0

let newline_and_indent ~at_line_end ~state ~dispatch =
  with_indentation state (fun config ->
      let doc = Planner_text.of_doc (Editor_state.doc state) in
      let services = Editor_state.facet state indentation_service in
      let matches = Editor_state.facet state matching_bracket_gap in
      let has_custom_break =
        let separator = Editor_state.line_break state in
        Utf16.length separator <> 1 || Utf16.get separator 0 <> 10
      in
      let matching_brackets ~pos =
        (* The source checks adjacent brackets in the rendered document. A
           configured separator can itself contain part or all of the pair. *)
        if has_custom_break && rendered_ascii_brackets state pos then Some { from = pos; to_ = pos }
        else
          match List.find_map (fun service -> service state ~pos) matches with
          | Some _ as span -> span
          | None -> Command_syntax.matching_bracket_gap state ~pos
      in
      let indent_at_break break =
        match
          List.find_map
            (fun service -> service state (Simulated_break break))
            services
        with
        | Some _ as columns -> columns
        | None ->
            Indent.get_indentation
              (Indent.Indent_context.create ~simulate_break:break.pos
                 ~simulate_double_break:break.double state)
              break.pos
      in
      let ranges =
        Editor_state.change_by_range state (fun original ->
            let plan =
              Edit.newline_and_indent config ~at_line_end ~matching_brackets ~indent_at_break
                doc (planner_range original)
            in
            range_change original plan)
      in
      dispatch_ranges state dispatch ranges ~event:"input" ~scroll:true ())

let insert_newline_and_indent = newline_and_indent ~at_line_end:false
let insert_blank_line = newline_and_indent ~at_line_end:true

let selected_line_change state original plan : Editor_state.range_change =
  (* Upstream parses indentation edits as strings, then maps both endpoints
     forward through the range's own changes. Parsing can affect their length
     if the configured indentation string contains a line separator. *)
  let insert_as = string_insert ~line_separator:(Editor_state.line_break state) in
  let changes = Editor_state.changes state (spec_of_changes ~insert_as plan.changes) in
  let map pos = Change_set.map_pos changes ~assoc:1 pos in
  let range =
    Selection_range.range ~anchor:(map (Selection_range.anchor original))
      (map (Selection_range.head original))
  in
  { range; changes = Some (Change_set.Set changes); effects = [] }

let indent plan ~event ~always_dispatch ~state ~dispatch =
  with_indentation state (fun config ->
      let doc = Planner_text.of_doc (Editor_state.doc state) in
      let ranges = planner_ranges (Editor_state.selection state) in
      let edits = plan state config doc ranges in
      if always_dispatch || List.exists (fun edit -> edit.changes <> []) edits then
        let remaining = ref edits in
        let ranges =
          Editor_state.change_by_range state (fun original ->
              match !remaining with
              | [] -> assert false
              | plan :: rest ->
                  remaining := rest;
                  selected_line_change state original plan)
        in
        dispatch_ranges state dispatch ranges ~event ~scroll:false ()
      else true)

let plan_indent_selection state config doc ranges =
  let services = Editor_state.facet state indentation_service in
  let service ~line ~previous =
    let request = Selected_line { line_start = line.line_span.from; previous } in
    match List.find_map (fun service -> service state request) services with
    | Some _ as columns -> columns
    | None ->
        Indent.get_indentation
          (Indent.Indent_context.create
             ~override_indentation:(fun line_start -> previous ~line_start)
             state)
          line.line_span.from
  in
  Edit.indent_selection config service doc ranges

let indent_selection = indent plan_indent_selection ~event:"indent" ~always_dispatch:false
let indent_more = indent (fun _ -> Edit.indent_more) ~event:"input.indent" ~always_dispatch:true
let indent_less = indent (fun _ -> Edit.indent_less) ~event:"delete.dedent" ~always_dispatch:true

let tab = Change_set.String (Utf16.of_utf8 "\t")

let insert_tab ~state ~dispatch =
  if List.exists (fun range -> not (Selection_range.is_empty range))
       (Editor_selection.ranges (Editor_state.selection state))
  then indent_more ~state ~dispatch
  else
    dispatch_ranges state dispatch (Editor_state.replace_selection state tab)
      ~event:"input" ~scroll:true ()

let cursor_matching_bracket = Command_syntax.cursor_matching_bracket
let select_matching_bracket = Command_syntax.select_matching_bracket
let select_parent_syntax = Command_syntax.select_parent_syntax

let find descriptor =
  let open Command_descriptor in
  match descriptor with
  | CursorCharForwardLogical -> Some cursor_char_forward_logical
  | CursorCharBackwardLogical -> Some cursor_char_backward_logical
  | SelectCharForwardLogical -> Some select_char_forward_logical
  | SelectCharBackwardLogical -> Some select_char_backward_logical
  | CursorDocStart -> Some cursor_doc_start
  | CursorDocEnd -> Some cursor_doc_end
  | SelectDocStart -> Some select_doc_start
  | SelectDocEnd -> Some select_doc_end
  | SelectAll -> Some select_all
  | SelectLine -> Some select_line
  | SimplifySelection -> Some simplify_selection
  | DeleteGroupBackward -> Some delete_group_backward
  | DeleteGroupForward -> Some delete_group_forward
  | DeleteTrailingWhitespace -> Some delete_trailing_whitespace
  | SplitLine -> Some split_line
  | TransposeChars -> Some transpose_chars
  | MoveLineUp -> Some move_line_up
  | MoveLineDown -> Some move_line_down
  | CopyLineUp -> Some copy_line_up
  | CopyLineDown -> Some copy_line_down
  | InsertNewline -> Some insert_newline
  | InsertNewlineKeepIndent -> Some insert_newline_keep_indent
  | InsertNewlineAndIndent -> Some insert_newline_and_indent
  | InsertBlankLine -> Some insert_blank_line
  | IndentSelection -> Some indent_selection
  | IndentMore -> Some indent_more
  | IndentLess -> Some indent_less
  | InsertTab -> Some insert_tab
  | CursorMatchingBracket -> Some cursor_matching_bracket
  | SelectMatchingBracket -> Some select_matching_bracket
  | SelectParentSyntax -> Some select_parent_syntax
  | ToggleComment -> Some Comment.toggle_comment
  | ToggleLineComment -> Some Comment.toggle_line_comment
  | LineComment -> Some Comment.line_comment
  | LineUncomment -> Some Comment.line_uncomment
  | ToggleBlockComment -> Some Comment.toggle_block_comment
  | BlockComment -> Some Comment.block_comment
  | BlockUncomment -> Some Comment.block_uncomment
  | ToggleBlockCommentByLine -> Some Comment.toggle_block_comment_by_line
  | CursorCharLeft | CursorCharRight | CursorCharForward | CursorCharBackward
  | CursorGroupLeft | CursorGroupRight | CursorGroupForward
  | CursorGroupBackward | CursorGroupForwardWin | CursorSubwordForward
  | CursorSubwordBackward | CursorSyntaxLeft | CursorSyntaxRight | CursorLineUp
  | CursorLineDown | CursorPageUp | CursorPageDown | CursorLineBoundaryForward
  | CursorLineBoundaryBackward | CursorLineBoundaryLeft
  | CursorLineBoundaryRight | CursorLineStart | CursorLineEnd | SelectCharLeft
  | SelectCharRight | SelectCharForward | SelectCharBackward | SelectGroupLeft
  | SelectGroupRight | SelectGroupForward | SelectGroupBackward
  | SelectGroupForwardWin | SelectSubwordForward | SelectSubwordBackward
  | SelectSyntaxLeft | SelectSyntaxRight | SelectLineUp | SelectLineDown
  | SelectPageUp | SelectPageDown | SelectLineBoundaryForward
  | SelectLineBoundaryBackward | SelectLineBoundaryLeft
  | SelectLineBoundaryRight | SelectLineStart | SelectLineEnd | AddCursorAbove
  | AddCursorBelow | DeleteCharBackward | DeleteCharBackwardStrict
  | DeleteCharForward | DeleteGroupForwardWin | DeleteToLineEnd
  | DeleteToLineStart | DeleteLineBoundaryBackward | DeleteLineBoundaryForward
  | DeleteLine | ToggleTabFocusMode | TemporarilySetTabFocusMode
  | Undo | Redo | UndoSelection | RedoSelection -> None
