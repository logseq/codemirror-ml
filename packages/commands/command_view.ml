(* Adapted from CodeMirror @codemirror/commands 6.11.2 at
   2d2511920a7201ba65e3a9d86e5bd941aef8dc25 (MIT, see LICENSE). *)

open Codemirror_ml_state
module View = Codemirror_ml_view.Editor_view
module Keymap = Codemirror_ml_view.Keymap
module Layout = Codemirror_ml_view.View_state
module Range = Selection_range
module Selection = Editor_selection
module Descriptor = Command_descriptor

let dispatch view tr = ignore (View.dispatch view tr)

let of_state command view =
  command ~state:(View.state view) ~dispatch:(dispatch view)

let update_selection original how =
  Selection.create
    ~main_index:(Selection.main_index original)
    (List.map how (Selection.ranges original))

let set_selection view state ?(effects = []) selection =
  dispatch view
    (Editor_state.update state
       [
         Transaction.spec ~user_event:"select" ~scroll_into_view:true ~selection
           ~effects ();
       ]);
  true

let change_selection ?(include_assoc = true) view how =
  let state = View.state view in
  let original = Editor_state.selection state in
  let selection = update_selection original how in
  (not (Selection.equal selection original ~include_assoc ()))
  && set_selection view state selection

let extend_selection view ~forward how =
  change_selection ~include_assoc:false view (fun range ->
      let range =
        if
          Range.is_undirectional range
          && Range.head range >= Range.anchor range <> forward
        then Range.range ~anchor:(Range.head range) (Range.anchor range)
        else range
      in
      let moved = how range in
      let bidi_level =
        match Range.bidi_level moved with Some 0 -> None | level -> level
      in
      Range.range ~anchor:(Range.anchor range) ~assoc:(Range.assoc moved)
        ?goal_column_px:(Range.goal_column_px moved)
        ?bidi_level (Range.head moved))

let range_end ~forward range =
  Range.cursor (if forward then Range.to_ range else Range.from range)

let cursor_by how forward view =
  change_selection view (fun start ->
      if Range.is_empty start then how view ~start ~forward
      else range_end ~forward start)

let select_by how forward view =
  extend_selection view ~forward (fun start -> how view ~start ~forward)

let direction_at_cursor view =
  let main = Selection.main (Editor_state.selection (View.state view)) in
  View.text_direction_at view (Range.head main)

let toward_left view = direction_at_cursor view = Codemirror_ml_view.Bidi.Rtl
let left command view = command (toward_left view) view
let right command view = command (not (toward_left view)) view
let move_char view ~start ~forward = View.move_by_char view ~start ~forward
let cursor_char_left = left (cursor_by move_char)
let cursor_char_right = right (cursor_by move_char)
let cursor_char_forward = cursor_by move_char true
let cursor_char_backward = cursor_by move_char false
let select_char_left = left (select_by move_char)
let select_char_right = right (select_by move_char)
let select_char_forward = select_by move_char true
let select_char_backward = select_by move_char false
let cursor_group_left = left (cursor_by View.move_by_group)
let cursor_group_right = right (cursor_by View.move_by_group)
let cursor_group_forward = cursor_by View.move_by_group true
let cursor_group_backward = cursor_by View.move_by_group false
let select_group_left = left (select_by View.move_by_group)
let select_group_right = right (select_by View.move_by_group)
let select_group_forward = select_by View.move_by_group true
let select_group_backward = select_by View.move_by_group false

let move_group_start view ~start ~forward =
  let categorize =
    Editor_state.char_categorizer (View.state view) (Range.head start)
  in
  let by initial =
    let category = categorize initial in
    let in_group = ref (category <> Char_category.Space) in
    fun next ->
      let next_category = categorize next in
      if next_category <> Char_category.Space then
        !in_group && next_category = category
      else (
        in_group := false;
        true)
  in
  View.move_by_char view ~start ~forward ~by

let cursor_group_forward_win = cursor_by move_group_start true
let select_group_forward_win = select_by move_group_start true

let is_ascii_word code =
  (48 <= code && code <= 57)
  || (65 <= code && code <= 90)
  || (97 <= code && code <= 122)

let lowercase text =
  Utf16.equal text (Codemirror_unicode.Case.to_lowercase text)

type subword_category = Category of Char_category.t | Word_punctuation

let move_subword view ~start ~forward =
  let state = View.state view in
  let categorize = Editor_state.char_categorizer state (Range.from start) in
  let category = ref (Category Space) and pos = ref (Range.from start) in
  let steps = ref 0
  and done_ = ref false
  and saw_upper = ref false
  and saw_lower = ref false in
  let advance next =
    if !done_ then false
    else
      let n = Utf16.length next in
      pos := !pos + if forward then n else -n;
      let next_category =
        let classified = categorize next in
        if
          classified = Word
          && Utf16.get next 0 < 128
          && not
               (let rec scan i =
                  i = n || (is_ascii_word (Utf16.get next i) && scan (i + 1))
                in
                scan 0)
        then Word_punctuation
        else Category classified
      in
      if !category = Category Space then category := next_category;
      let within =
        if !category <> next_category then false
        else if !category <> Category Word then true
        else if lowercase next then
          if (not forward) && !saw_upper then false
          else (
            saw_lower := true;
            true)
        else if !saw_lower then
          if forward then false
          else (
            done_ := true;
            true)
        else if
          !saw_upper && forward
          &&
          let ahead =
            Editor_state.slice_doc state ~from:!pos ~to_:(!pos + 1) ()
          in
          categorize ahead = Word && lowercase ahead
        then false
        else (
          saw_upper := true;
          true)
      in
      if within then incr steps;
      within
  in
  let moved =
    View.move_by_char view ~start ~forward ~by:(fun first ->
        ignore (advance first);
        advance)
  in
  if
    !category <> Category Word
    || (Range.from moved
       <> Range.from start + (!steps * if forward then 1 else -1))
    || !steps < 2
  then moved
  else
    let from = min (Range.head start) (Range.head moved) in
    let to_ = max (Range.head start) (Range.head moved) in
    let skipped = Editor_state.slice_doc state ~from ~to_ () in
    let rec has_segmented_character i =
      i < Utf16.length skipped
      && (Utf16.get skipped i >= 0x4e00 || has_segmented_character (i + 1))
    in
    if not (has_segmented_character 0) then moved
    else
      match View.word_boundaries view skipped with
      | Some (_ :: first :: rest) ->
          if forward then Range.cursor ~assoc:(-1) (Range.head start + first)
          else
            let last = List.fold_left (fun _ index -> index) first rest in
            Range.cursor ~assoc:1 (Range.head moved + last)
      | _ -> moved

let cursor_subword_forward = cursor_by move_subword true
let cursor_subword_backward = cursor_by move_subword false
let select_subword_forward = select_by move_subword true
let select_subword_backward = select_by move_subword false

let move_line view ~start ~forward =
  let moved = View.move_vertically view ~start ~forward in
  if Range.head moved <> Range.head start then moved
  else View.move_to_line_boundary view ~start ~forward

let move_vertically view ~start ~forward =
  View.move_vertically view ~start ~forward

let cursor_line_up = cursor_by move_line false
let cursor_line_down = cursor_by move_line true
let select_line_up = select_by move_vertically false
let select_line_down = select_by move_vertically true

type page = { height : float; self_scroll : bool; top : float; bottom : float }

let page_info view =
  let geometry = View.motion_geometry view in
  let self_scroll =
    geometry.scroll_client_height < geometry.scroll_height -. 2.
  in
  let margin_top, margin_bottom =
    if self_scroll then
      List.fold_left
        (fun ((top, bottom) as margins) get ->
          match get view with
          | None -> margins
          | Some (margin : View.scroll_margins) ->
              (max top margin.top, max bottom margin.bottom))
        (0., 0.)
        (Editor_state.facet (View.state view) View.scroll_margins)
    else (0., 0.)
  in
  let height =
    if self_scroll then
      geometry.scroll_client_height -. margin_top -. margin_bottom
    else geometry.window_inner_height
  in
  {
    height = max (View.default_line_height view) (height -. 5.);
    self_scroll;
    top = geometry.scroll_rect.top +. margin_top;
    bottom = geometry.scroll_rect.bottom -. margin_bottom;
  }

let cursor_page forward view =
  let page = page_info view in
  let state = View.state view in
  let original = Editor_state.selection state in
  let selection =
    update_selection original (fun start ->
        if Range.is_empty start then
          View.move_vertically ~distance:page.height view ~start ~forward
        else range_end ~forward start)
  in
  if Selection.equal selection original () then false
  else
    let effects =
      if not page.self_scroll then []
      else
        match
          View.coords_at_pos view (Range.head (Selection.main original))
        with
        | Some rect when rect.top > page.top && rect.bottom < page.bottom ->
            [
              View.scroll_into_view ~y:Start ~y_margin:(rect.top -. page.top)
                (Range.cursor (Range.head (Selection.main selection)));
            ]
        | _ -> []
    in
    set_selection view state ~effects selection

let select_page forward view =
  extend_selection view ~forward (fun start ->
      View.move_vertically ~distance:(page_info view).height view ~start
        ~forward)

let cursor_page_up = cursor_page false
let cursor_page_down = cursor_page true
let select_page_up = select_page false
let select_page_down = select_page true

let line_bound forward block =
  if forward then Layout.block_end block else block.Layout.from

let move_line_boundary view ~start ~forward =
  let head = Range.head start in
  let line = View.line_block_at view head in
  let moved = View.move_to_line_boundary view ~start ~forward in
  let moved =
    if Range.head moved = head && head <> line_bound forward line then
      View.move_to_line_boundary ~include_wrap:false view ~start ~forward
    else moved
  in
  if forward || Range.head moved <> line.from || line.length = 0 then moved
  else
    let prefix =
      Editor_state.slice_doc (View.state view) ~from:line.from
        ~to_:(line.from + min 100 line.length)
        ()
    in
    let rec first_nonspace index =
      if
        index < Utf16.length prefix
        && Command_pure_edit.is_space (Utf16.get prefix index)
      then first_nonspace (index + 1)
      else index
    in
    let indent = first_nonspace 0 in
    if indent > 0 && head <> line.from + indent then
      Range.cursor (line.from + indent)
    else moved

let cursor_boundary forward view =
  change_selection view (fun start -> move_line_boundary view ~start ~forward)

let cursor_line_boundary_forward = cursor_boundary true
let cursor_line_boundary_backward = cursor_boundary false
let cursor_line_boundary_left = left cursor_boundary
let cursor_line_boundary_right = right cursor_boundary
let select_line_boundary_forward = select_by move_line_boundary true
let select_line_boundary_backward = select_by move_line_boundary false
let select_line_boundary_left = left (select_by move_line_boundary)
let select_line_boundary_right = right (select_by move_line_boundary)

let cursor_line_edge forward view =
  change_selection view (fun start ->
      View.move_to_line_boundary ~include_wrap:false view ~start ~forward)

let select_line_edge forward view =
  extend_selection view ~forward (fun range ->
      Range.cursor
        (line_bound forward (View.line_block_at view (Range.head range))))

let cursor_line_start = cursor_line_edge false
let cursor_line_end = cursor_line_edge true
let select_line_start = select_line_edge false
let select_line_end = select_line_edge true

let add_cursor_vertically forward view =
  let state = View.state view in
  let doc = Editor_state.doc state in
  let ranges = Selection.ranges (Editor_state.selection state) in
  let seen = Hashtbl.create (List.length ranges) in
  List.iter (fun range -> Hashtbl.replace seen (Range.head range) ()) ranges;
  let add range =
    let line = Text.line_bounds_at doc (Range.head range) in
    let rec seek current =
      let next = View.move_vertically view ~start:current ~forward in
      let pos = Range.head next in
      if pos < line.from || pos > line.to_ then
        if Hashtbl.mem seen pos then None
        else (
          Hashtbl.replace seen pos ();
          Some next)
      else if pos = Range.head current then None
      else seek next
    in
    if if forward then line.to_ < Text.length doc else line.from > 0 then
      seek range
    else None
  in
  match List.filter_map add ranges with
  | [] -> false
  | added ->
      let ranges = ranges @ added in
      set_selection view state
        (Selection.create ~main_index:(List.length ranges - 1) ranges)

let add_cursor_above = add_cursor_vertically false
let add_cursor_below = add_cursor_vertically true

let delete_change from to_ =
  Change_set.Edit { from; to_ = Some to_; insert = None }

let announce phrase = State_effect.of_ View.announce (Utf16.of_utf8 phrase)

let delete_by view target =
  let state = View.state view in
  if Editor_state.read_only state then false
  else
    let skip = View.skip_atomic_for_deletion view in
    let event = ref "delete.selection" and changed = ref false in
    let ranges =
      Editor_state.change_by_range state (fun range ->
          let from = Range.from range and to_ = Range.to_ range in
          let from, to_ =
            if from <> to_ then
              (skip ~forward:false from, skip ~forward:true to_)
            else
              let towards = target state range in
              if towards < from then (
                event := "delete.backward";
                (skip ~forward:false towards, to_))
              else if towards > from then (
                event := "delete.forward";
                (from, skip ~forward:true towards))
              else (from, to_)
          in
          if from = to_ then { range; changes = None; effects = [] }
          else (
            changed := true;
            {
              range =
                Range.cursor
                  ~assoc:(if from < Range.head range then -1 else 1)
                  from;
              changes = Some (delete_change from to_);
              effects = [];
            }))
    in
    !changed
    &&
    let effects =
      if !event = "delete.selection" then
        [ announce (Editor_state.phrase state "Selection deleted") ]
      else []
    in
    dispatch view
      (Editor_state.update state
         [
           ranges;
           Transaction.spec ~scroll_into_view:true ~user_event:!event ~effects
             ();
         ]);
    true

let delete_group forward view =
  of_state
    (Command_state.delete_group_with
       ~skip_atomic:(View.skip_atomic_for_deletion view)
       ~announce_view:(Some announce) ~forward)
    view

let delete_group_backward = delete_group false
let delete_group_forward = delete_group true

let delete_group_forward_win view =
  delete_by view (fun _ start ->
      Range.head (move_group_start view ~start ~forward:true))

let delete_char ~forward ~by_indent view =
  delete_by view (fun state range ->
      let doc = Editor_state.doc state in
      let pos = Range.from range in
      let line = Text.line_at doc pos in
      let point = pos - line.from in
      let rec only_indent i =
        i = point
        || (let unit = Utf16.get line.text i in
            unit = 9 || unit = 32)
           && only_indent (i + 1)
      in
      if by_indent && point > 0 && point < 200 && only_indent 0 then
        if Utf16.get line.text (point - 1) = 9 then pos - 1
        else
          let column =
            Column.count_column ~to_:point
              ~tab_size:(Editor_state.tab_size state)
              line.text
          in
          let unit = Command_state.indentation_width state in
          let remainder = column mod unit in
          let rec drop i count =
            if i > 0 && count > 0 && Utf16.get line.text (i - 1) = 32 then
              drop (i - 1) (count - 1)
            else i + line.from
          in
          drop point (if remainder = 0 then unit else remainder)
      else
        let target =
          Grapheme.find_cluster_break line.text ~forward
            ~include_extending:forward point
        in
        let rec contains_variation i =
          i < point
          && ((let code = Utf16.get line.text i in
               0xfe00 <= code && code <= 0xfe0f)
             || contains_variation (i + 1))
        in
        if
          target = point && line.number <> if forward then Text.lines doc else 1
        then pos + if forward then 1 else -1
        else if (not forward) && contains_variation target then
          line.from
          + Grapheme.find_cluster_break line.text ~forward:false
              ~include_extending:false target
        else line.from + target)

let delete_char_backward = delete_char ~forward:false ~by_indent:true
let delete_char_backward_strict = delete_char ~forward:false ~by_indent:false
let delete_char_forward = delete_char ~forward:true ~by_indent:false

let delete_to_edge ~include_wrap forward view =
  delete_by view (fun state range ->
      let head = Range.head range in
      let boundary =
        if include_wrap then
          Range.head (View.move_to_line_boundary view ~start:range ~forward)
        else line_bound forward (View.line_block_at view head)
      in
      if forward then
        if head < boundary then boundary
        else min (Text.length (Editor_state.doc state)) (head + 1)
      else if head > boundary then boundary
      else max 0 (head - 1))

let delete_to_line_end = delete_to_edge ~include_wrap:false true
let delete_to_line_start = delete_to_edge ~include_wrap:false false
let delete_line_boundary_backward = delete_to_edge ~include_wrap:true false
let delete_line_boundary_forward = delete_to_edge ~include_wrap:true true

let delete_line view =
  let state = View.state view in
  if Editor_state.read_only state then false
  else
    let length = Text.length (Editor_state.doc state) in
    let changes =
      List.map
        (fun ({ from; to_ } : Command_pure_edit.span) ->
          if from > 0 then delete_change (from - 1) to_
          else delete_change from (min length (to_ + 1)))
        (Command_state.selected_line_spans state)
      |> fun specs -> Editor_state.changes state (Change_set.Specs specs)
    in
    let selection =
      update_selection (Editor_state.selection state) (fun start ->
          let distance =
            if not (View.wrapping view) then None
            else
              let head = Range.head start and assoc = Range.assoc start in
              let block = View.line_block_at view head in
              View.coords_at_pos
                ~assoc:(if assoc = 0 then 1 else assoc)
                view head
              |> Option.map (fun (rect : Codemirror_ml_view.View_host.rect) ->
                  Layout.block_bottom block +. View.document_top view
                  -. rect.bottom
                  +. (View.default_line_height view /. 2.))
          in
          View.move_vertically ?distance view ~start ~forward:true)
    in
    let selection = Selection.map selection (Change_set.desc changes) in
    dispatch view
      (Editor_state.update state
         [
           Transaction.spec ~changes:(Change_set.Set changes) ~selection
             ~scroll_into_view:true ~user_event:"delete.line" ();
         ]);
    true

let toggle_tab_focus_mode view =
  View.set_tab_focus_mode view `Toggle;
  true

let temporarily_set_tab_focus_mode view =
  View.set_tab_focus_mode view (`For_ms 2000.);
  true

let cursor_syntax forward view =
  change_selection view (fun start ->
      Command_syntax.move (View.state view) start ~forward)

let select_syntax forward view =
  extend_selection view ~forward (fun start ->
      Command_syntax.move (View.state view) start ~forward)

let cursor_syntax_left = left cursor_syntax
let cursor_syntax_right = right cursor_syntax
let select_syntax_left = left select_syntax
let select_syntax_right = right select_syntax

let resolve = function
  | Descriptor.CursorCharLeft -> cursor_char_left
  | CursorCharRight -> cursor_char_right
  | CursorCharForward -> cursor_char_forward
  | CursorCharBackward -> cursor_char_backward
  | CursorGroupLeft -> cursor_group_left
  | CursorGroupRight -> cursor_group_right
  | CursorGroupForward -> cursor_group_forward
  | CursorGroupBackward -> cursor_group_backward
  | CursorGroupForwardWin -> cursor_group_forward_win
  | CursorSubwordForward -> cursor_subword_forward
  | CursorSubwordBackward -> cursor_subword_backward
  | CursorSyntaxLeft -> cursor_syntax_left
  | CursorSyntaxRight -> cursor_syntax_right
  | CursorLineUp -> cursor_line_up
  | CursorLineDown -> cursor_line_down
  | CursorPageUp -> cursor_page_up
  | CursorPageDown -> cursor_page_down
  | CursorLineBoundaryForward -> cursor_line_boundary_forward
  | CursorLineBoundaryBackward -> cursor_line_boundary_backward
  | CursorLineBoundaryLeft -> cursor_line_boundary_left
  | CursorLineBoundaryRight -> cursor_line_boundary_right
  | CursorLineStart -> cursor_line_start
  | CursorLineEnd -> cursor_line_end
  | SelectCharLeft -> select_char_left
  | SelectCharRight -> select_char_right
  | SelectCharForward -> select_char_forward
  | SelectCharBackward -> select_char_backward
  | SelectGroupLeft -> select_group_left
  | SelectGroupRight -> select_group_right
  | SelectGroupForward -> select_group_forward
  | SelectGroupBackward -> select_group_backward
  | SelectGroupForwardWin -> select_group_forward_win
  | SelectSubwordForward -> select_subword_forward
  | SelectSubwordBackward -> select_subword_backward
  | SelectSyntaxLeft -> select_syntax_left
  | SelectSyntaxRight -> select_syntax_right
  | SelectLineUp -> select_line_up
  | SelectLineDown -> select_line_down
  | SelectPageUp -> select_page_up
  | SelectPageDown -> select_page_down
  | SelectLineBoundaryForward -> select_line_boundary_forward
  | SelectLineBoundaryBackward -> select_line_boundary_backward
  | SelectLineBoundaryLeft -> select_line_boundary_left
  | SelectLineBoundaryRight -> select_line_boundary_right
  | SelectLineStart -> select_line_start
  | SelectLineEnd -> select_line_end
  | AddCursorAbove -> add_cursor_above
  | AddCursorBelow -> add_cursor_below
  | DeleteCharBackward -> delete_char_backward
  | DeleteCharBackwardStrict -> delete_char_backward_strict
  | DeleteCharForward -> delete_char_forward
  | DeleteGroupBackward -> delete_group_backward
  | DeleteGroupForward -> delete_group_forward
  | DeleteGroupForwardWin -> delete_group_forward_win
  | DeleteToLineEnd -> delete_to_line_end
  | DeleteToLineStart -> delete_to_line_start
  | DeleteLineBoundaryBackward -> delete_line_boundary_backward
  | DeleteLineBoundaryForward -> delete_line_boundary_forward
  | DeleteLine -> delete_line
  | ToggleTabFocusMode -> toggle_tab_focus_mode
  | TemporarilySetTabFocusMode -> temporarily_set_tab_focus_mode
  | Undo -> of_state History.undo
  | Redo -> of_state History.redo
  | UndoSelection -> of_state History.undo_selection
  | RedoSelection -> of_state History.redo_selection
  | descriptor -> of_state (Option.get (Command_state.find descriptor))

let commands =
  List.map (fun descriptor -> (descriptor, resolve descriptor)) Descriptor.all

let find descriptor = List.assoc descriptor commands

let binding (binding : Descriptor.binding) =
  let parse name =
    match Keymap.parse_shortcut name with
    | Ok key -> key
    | Error _ -> invalid_arg ("Invalid shortcut " ^ name)
  in
  View.key_binding
    ?key:(Option.map parse binding.key)
    ?mac:(Option.map parse binding.mac)
    ?windows:(Option.map parse binding.win)
    ?linux:(Option.map parse binding.linux)
    ~run:(find binding.run)
    ?shift:(Option.map find binding.shift)
    ~scopes:[ binding.scope ] ~prevent_default:binding.prevent_default
    ~stop_propagation:binding.stop_propagation ()

let emacs_style_keymap = List.map binding Descriptor.emacs_style_keymap
let standard_keymap = List.map binding Descriptor.standard_keymap
let default_keymap = List.map binding Descriptor.default_keymap
let history_keymap = List.map binding Descriptor.history_keymap
let indent_with_tab = binding Descriptor.indent_with_tab
