(* Based on CodeMirror view (6.44.2, 139478818ccfd18b2625d3b6a7e5449087065225),
   src/input.ts and src/extension.ts, and state (6.7.6, 651084c8a322b3a19b2bb3e00eee7d4a61d641af).
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   Distributed under the MIT license. *)

open Codemirror_ml_state

type span = { from : int; to_ : int }
type text_filter = Utf16.t -> Editor_state.t -> Utf16.t

let clipboard_input_filter : (text_filter, text_filter list) Facet.t =
  Facet.define_list ()

let clipboard_output_filter : (text_filter, text_filter list) Facet.t =
  Facet.define_list ()

let filtered state facet text =
  List.fold_left
    (fun text filter -> filter text state)
    text
    (Editor_state.facet state facet)

type marker = Utf16.t option

let empty_marker = None
let is_empty text = Utf16.length text = 0

let join separator = function
  | [] -> Utf16.empty
  | first :: rest ->
      let reversed =
        List.fold_left
          (fun parts value -> value :: separator :: parts)
          [ first ] rest
      in
      Utf16.concat (List.rev reversed)

let span_of_range range =
  { from = Selection_range.from range; to_ = Selection_range.to_ range }

let slice state { from; to_ } = Editor_state.slice_doc state ~from ~to_ ()
let edit { from; to_ } insert = Change_set.Edit { from; to_ = Some to_; insert }
let insert_text span text = edit span (Some (Change_set.Text text))
let delete span = edit span None

let dispatchable state ?selection ?scroll_into_view ~user_event changes =
  Editor_state.update state
    [ Transaction.spec ~changes ?selection ?scroll_into_view ~user_event () ]

type copy_action = Copy | Cut

type copy_result =
  | Copy_unhandled
  | Copied of { text : Utf16.t; marker : marker; cut : Transaction.t option }

let copy_lines doc ranges =
  let length = Text.length doc in
  let rec collect last_end fragments spans = function
    | [] -> (List.rev fragments, List.rev spans)
    | range :: rest ->
        let pos = Selection_range.from range in
        if pos <= last_end then collect last_end fragments spans rest
        else
          let line = Text.line_at doc pos in
          let to_ = min length (line.to_ + 1) in
          collect line.to_ (line.text :: fragments)
            ({ from = line.from; to_ } :: spans)
            rest
  in
  collect (-1) [] [] ranges

let copy state ~owns_selection action =
  if not owns_selection then Copy_unhandled
  else
    let ranges = Editor_selection.ranges (Editor_state.selection state) in
    let selected =
      List.filter_map
        (fun range ->
          if Selection_range.is_empty range then None
          else Some (span_of_range range))
        ranges
    in
    let linewise = selected = [] in
    let fragments, spans =
      if linewise then copy_lines (Editor_state.doc state) ranges
      else (List.map (slice state) selected, selected)
    in
    let text =
      join (Editor_state.line_break state) fragments
      |> filtered state clipboard_output_filter
    in
    if is_empty text && not linewise then Copy_unhandled
    else
      let marker = if linewise then Some text else None in
      let cut =
        match action with
        | Cut when not (Editor_state.read_only state) ->
            Some
              (dispatchable state ~user_event:"delete.cut"
                 ~scroll_into_view:true
                 (Change_set.Specs (List.map delete spans)))
        | Copy | Cut -> None
      in
      Copied { text; marker; cut }

type paste_payload =
  | Clipboard_unavailable
  | Clipboard_data of { plain : Utf16.t option; uri_list : Utf16.t option }

type paste_result = Paste_consumed | Capture_paste | Pasted of Transaction.t

let take_insert convert repeated = function
  | fragment :: rest -> (convert fragment, rest)
  | [] -> (Lazy.force repeated, [])

let after_paste pos = Selection_range.cursor ~assoc:(-1) pos

let shift_cursor shift range =
  if shift = 0 then range
  else
    let pos = Selection_range.from range + shift in
    if Selection_range.is_undirectional range then
      Selection_range.undirectional ~from:pos pos
    else
      Selection_range.cursor
        ~assoc:(Selection_range.assoc range)
        ?bidi_level:(Selection_range.bidi_level range)
        ?goal_column_px:(Selection_range.goal_column_px range)
        pos

(* The selection ranges and change specs are in document order. Accumulate the
   displacement of preceding edits so each cursor is mapped once. *)
let paste_ranges text fragments ranges =
  let convert fragment = Text.of_lines [ fragment ] in
  let repeated = Lazy.from_val text in
  let rec collect shift last_start last_insertion fragments edits cursors =
    function
    | [] -> (List.rev edits, List.rev cursors)
    | range :: rest ->
        let span = span_of_range range in
        let insert, fragments = take_insert convert repeated fragments in
        let width = Text.length insert in
        let shift = shift + width - (span.to_ - span.from) in
        let pos = span.to_ + shift in
        (* A backward-associated deletion cursor stays before an insertion
           that started at the same position. *)
        let pos =
          if span.from = last_start && width = 0 then pos - last_insertion
          else pos
        in
        let last_insertion = if span.from = span.to_ then width else 0 in
        collect shift span.from last_insertion fragments
          (insert_text span insert :: edits)
          (after_paste pos :: cursors)
          rest
  in
  collect 0 (-1) 0 fragments [] [] ranges

let paste_lines state input fragments ranges =
  let doc = Editor_state.doc state in
  let line_break = Editor_state.line_break state in
  let convert value =
    Editor_state.to_text state (Utf16.append value line_break)
  in
  let repeated = lazy (convert input) in
  let rec collect shift last_end fragments edits cursors = function
    | [] -> (List.rev edits, List.rev cursors)
    | range :: rest ->
        let pos = Selection_range.from range in
        if pos <= last_end then
          collect shift last_end fragments edits
            (shift_cursor shift range :: cursors)
            rest
        else
          let line = Text.line_bounds_at doc pos in
          let insert, fragments = take_insert convert repeated fragments in
          let shift = shift + Text.length insert in
          let span = { from = line.from; to_ = line.from } in
          collect shift line.to_ fragments
            (insert_text span insert :: edits)
            (after_paste (pos + shift) :: cursors)
            rest
  in
  collect 0 (-1) fragments [] [] ranges

let complete_paste state ~marker raw =
  let input = filtered state clipboard_input_filter raw in
  let text = Editor_state.to_text state input in
  let selection = Editor_state.selection state in
  let ranges = Editor_selection.ranges selection in
  let fragments =
    if Text.lines text = List.length ranges then Text.to_lines text else []
  in
  let linewise =
    match marker with
    | Some previous ->
        List.for_all Selection_range.is_empty ranges
        && Utf16.equal previous (Text.to_string text)
    | None -> false
  in
  let edits, cursors =
    if linewise then paste_lines state input fragments ranges
    else paste_ranges text fragments ranges
  in
  let selection =
    Editor_selection.create
      ~main_index:(Editor_selection.main_index selection)
      cursors
  in
  dispatchable state ~selection ~user_event:"input.paste" ~scroll_into_view:true
    (Change_set.Specs edits)

let paste state ~marker payload =
  if Editor_state.read_only state then Paste_consumed
  else
    match payload with
    | Clipboard_unavailable -> Capture_paste
    | Clipboard_data { plain; uri_list } ->
        let text =
          match plain with
          | Some text when not (is_empty text) -> text
          | _ -> Option.value uri_list ~default:Utf16.empty
        in
        Pasted (complete_paste state ~marker text)

type drag_start = { source : Selection_range.t; transfer_text : Utf16.t option }

let start_drag state ~draggable_widget ~transfer_available =
  let main = Editor_selection.main (Editor_state.selection state) in
  let source =
    match draggable_widget with
    | Some widget
      when widget.from >= Selection_range.to_ main
           || widget.to_ <= Selection_range.from main ->
        Selection_range.undirectional ~from:widget.from widget.to_
    | _ -> main
  in
  let transfer_text =
    if transfer_available then
      Some
        (slice state (span_of_range source)
        |> filtered state clipboard_output_filter)
    else None
  in
  { source; transfer_text }

let map_drag_source source changes = Selection_range.map source changes

type 'file drop_transfer =
  | No_transfer
  | Transfer of { text : Utf16.t option; files : 'file list }

type 'file drop_result =
  | Drop_unhandled
  | Drop_consumed
  | Read_files of 'file list
  | Dropped of Transaction.t

let drop_text state ~position ~move ~local_source raw =
  let text = filtered state clipboard_input_filter raw in
  if is_empty text then None
  else
    let pos = position () in
    let insertion =
      edit { from = pos; to_ = pos } (Some (Change_set.String text))
    in
    let changes, user_event =
      match local_source with
      | Some range when move () ->
          ( Change_set.Specs [ delete (span_of_range range); insertion ],
            "move.drop" )
      | _ -> (insertion, "input.drop")
    in
    let changes = Editor_state.changes state changes in
    let anchor = Change_set.map_pos changes ~assoc:(-1) pos in
    let head = Change_set.map_pos changes ~assoc:1 pos in
    let selection = Editor_selection.single ~head anchor in
    Some (dispatchable state ~selection ~user_event (Change_set.Set changes))

let drop state ~position ~local_source ~move = function
  | No_transfer -> Drop_unhandled
  | Transfer _ when Editor_state.read_only state -> Drop_consumed
  | Transfer { files = _ :: _ as files; _ } -> Read_files files
  | Transfer { text = Some text; _ } when not (is_empty text) -> (
      match drop_text state ~position ~move ~local_source text with
      | Some transaction -> Dropped transaction
      | None -> Drop_consumed)
  | Transfer _ -> Drop_unhandled

let looks_binary text =
  let is_control unit = unit <= 0x08 || (unit >= 0x0e && unit <= 0x1f) in
  let rec scan index previous =
    if index = Utf16.length text then false
    else
      let current = is_control (Utf16.get text index) in
      if current && previous then true else scan (index + 1) current
  in
  scan 0 false

let complete_file_drop state ~position files =
  let text =
    List.filter_map
      (function
        | Some text when not (looks_binary text) -> Some text | _ -> None)
      files
    |> join (Editor_state.line_break state)
  in
  drop_text state ~position ~move:(fun () -> false) ~local_source:None text
