(* Based on CodeMirror view input.ts (8a90c7f7cd110aab365568221c37a3faa12794b8)
   and CodeMirror state (651084c8a322b3a19b2bb3e00eee7d4a61d641af).
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   Distributed under the MIT license. *)

module Text = struct
  type t = int array
  type error = Invalid_code_unit of { index : int; value : int }

  let of_utf16 units =
    let rec check index =
      if index = Array.length units then Ok (Array.copy units)
      else
        let value = units.(index) in
        if value < 0 || value > 0xffff then
          Error (Invalid_code_unit { index; value })
        else check (index + 1)
    in
    check 0

  let to_utf16 = Array.copy
  let length = Array.length
end

type span = { from : int; to_ : int }
type selection = { ranges : span list; main_index : int }
type line = { span : span; text : Text.t }

type document = {
  length : int;
  line_at : int -> line;
  slice : separator:Text.t -> from:int -> to_:int -> Text.t;
}

type editor = {
  document : document;
  selection : selection;
  line_separator : Text.t option;
  read_only : bool;
  input_filters : (Text.t -> Text.t) list;
  output_filters : (Text.t -> Text.t) list;
}

type insertion = { lines : Text.t list; length : int }
type edit = { span : span; insert : insertion }

type cursor =
  | After_paste of int
  | Mapped_cursor of { pos : int; source_index : int }
  | Merged_cursor of int

type selection_intent =
  | Map_existing
  | Set_cursors of { cursors : cursor list; main_index : int }
  | Select_drop of { anchor : int; head : int }

type user_event = Delete_cut | Input_paste | Input_drop | Move_drop

let user_event_name = function
  | Delete_cut -> "delete.cut"
  | Input_paste -> "input.paste"
  | Input_drop -> "input.drop"
  | Move_drop -> "move.drop"

type transaction = {
  edits : edit list;
  selection : selection_intent;
  user_event : user_event;
  scroll_into_view : bool;
  focus_before_dispatch : bool;
}

type marker = Text.t option

let empty_marker = None
let empty_text = [||]
let lf = [| 0x0a |]
let is_empty text = Text.length text = 0
let is_cursor span = span.from = span.to_

let filtered filters text =
  List.fold_left (fun text filter -> filter text) text filters

let configured_separator editor =
  match editor.line_separator with
  | Some separator when not (is_empty separator) -> Some separator
  | _ -> None

let line_break editor = Option.value (configured_separator editor) ~default:lf

let insertion lines =
  let length =
    List.fold_left (fun length line -> length + Text.length line + 1) (-1) lines
  in
  { lines; length }

let join separator = function
  | [] -> empty_text
  | [ text ] -> text
  | first :: rest ->
      let separator_length = Text.length separator in
      let total =
        List.fold_left
          (fun length text -> length + separator_length + Text.length text)
          (Text.length first) rest
      in
      let joined = Array.make total 0 in
      let append offset text =
        let length = Text.length text in
        Array.blit text 0 joined offset length;
        offset + length
      in
      let append_fragment offset text = append (append offset separator) text in
      let _ = List.fold_left append_fragment (append 0 first) rest in
      joined

let to_insertion separator text =
  let length = Text.length text in
  let break_width =
    match separator with
    | None ->
        fun index ->
          if text.(index) = 0x0a then 1
          else if text.(index) <> 0x0d then 0
          else if index + 1 < length && text.(index + 1) = 0x0a then 2
          else 1
    | Some separator ->
        let width = Text.length separator in
        let rec matches start index =
          index = width
          || text.(start + index) = separator.(index)
             && matches start (index + 1)
        in
        fun index ->
          if width <= length - index && matches index 0 then width else 0
  in
  let rec split start index lines =
    if index = length then
      List.rev (Array.sub text start (length - start) :: lines)
    else
      let width = break_width index in
      if width = 0 then split start (index + 1) lines
      else
        let next = index + width in
        split next next (Array.sub text start (index - start) :: lines)
  in
  insertion (split 0 0 [])

let slice editor ~separator span =
  editor.document.slice ~separator ~from:span.from ~to_:span.to_

let add_edit span insert edits =
  if is_cursor span && insert.length = 0 then edits
  else { span; insert } :: edits

type copy_action = Copy | Cut

type copy_result =
  | Copy_unhandled
  | Copied of { text : Text.t; marker : marker; cut : transaction option }

let copy_lines document ranges =
  let rec collect last fragments spans = function
    | [] -> (List.rev fragments, List.rev spans)
    | range :: rest ->
        let line = document.line_at range.from in
        let from = line.span.from in
        if last = from then collect last fragments spans rest
        else
          let to_ = min document.length (line.span.to_ + 1) in
          collect from (line.text :: fragments) ({ from; to_ } :: spans) rest
  in
  collect (-1) [] [] ranges

let copy editor ~owns_selection action =
  if not owns_selection then Copy_unhandled
  else
    let separator = line_break editor in
    let selected =
      List.filter (fun range -> not (is_cursor range)) editor.selection.ranges
    in
    let linewise = selected = [] in
    let fragments, ranges =
      if linewise then copy_lines editor.document editor.selection.ranges
      else (List.map (slice editor ~separator) selected, selected)
    in
    let text = filtered editor.output_filters (join separator fragments) in
    if is_empty text && not linewise then Copy_unhandled
    else
      let marker = if linewise then Some text else None in
      let cut =
        match action with
        | Cut when not editor.read_only ->
            let empty = insertion [ empty_text ] in
            let edits =
              List.fold_left
                (fun edits span -> add_edit span empty edits)
                [] ranges
              |> List.rev
            in
            Some
              {
                edits;
                selection = Map_existing;
                user_event = Delete_cut;
                scroll_into_view = true;
                focus_before_dispatch = false;
              }
        | Copy | Cut -> None
      in
      Copied { text; marker; cut }

type paste_payload =
  | Clipboard_unavailable
  | Clipboard_data of { plain : Text.t option; uri_list : Text.t option }

type paste_result = Paste_consumed | Capture_paste | Pasted of transaction

let cursor_pos = function
  | After_paste pos | Mapped_cursor { pos; _ } | Merged_cursor pos -> pos

let set_cursors ~main_index cursors =
  let ordered =
    cursors
    |> List.mapi (fun index cursor -> (index, cursor))
    |> List.stable_sort (fun (_, a) (_, b) ->
        compare (cursor_pos a) (cursor_pos b))
  in
  let rec collect count main reversed = function
    | [] -> Set_cursors { cursors = List.rev reversed; main_index = main }
    | (index, cursor) :: rest ->
        let pos = cursor_pos cursor in
        let count, reversed =
          match reversed with
          | previous :: tail when cursor_pos previous = pos ->
              (count, Merged_cursor pos :: tail)
          | _ -> (count + 1, cursor :: reversed)
        in
        let main = if index = main_index then count - 1 else main in
        collect count main reversed rest
  in
  collect 0 0 [] ordered

let complete_paste editor ~marker raw =
  let input = filtered editor.input_filters raw in
  let separator = configured_separator editor in
  let text = to_insertion separator input in
  let { ranges; main_index } = editor.selection in
  let per_line = List.length text.lines = List.length ranges in
  let linewise =
    match marker with
    | Some previous when List.for_all is_cursor ranges ->
        previous = join lf text.lines
    | _ -> false
  in
  let separator_text = line_break editor in
  let linewise_insert text =
    to_insertion separator (join empty_text [ text; separator_text ])
  in
  let repeated =
    if linewise && not per_line then linewise_insert input else text
  in
  let rec distribute index shift last_start previous_width fragments edits
      cursors = function
    | [] -> (List.rev edits, set_cursors ~main_index (List.rev cursors))
    | range :: rest ->
        let target =
          if linewise then
            let from = (editor.document.line_at range.from).span.from in
            { from; to_ = from }
          else range
        in
        if linewise && target.from = last_start then
          let cursor =
            Mapped_cursor { pos = range.from + shift; source_index = index }
          in
          distribute (index + 1) shift last_start previous_width fragments edits
            (cursor :: cursors) rest
        else
          let insert, fragments =
            match fragments with
            | fragment :: remaining ->
                let insert =
                  if linewise then linewise_insert fragment
                  else insertion [ fragment ]
                in
                (insert, remaining)
            | [] -> (repeated, [])
          in
          let shift = shift + insert.length - (target.to_ - target.from) in
          (* A deletion's own backward-associated cursor remains before an
             earlier insertion at the same start when changeByRange maps it. *)
          let pos = range.to_ + shift in
          let pos =
            if (not linewise) && target.from = last_start && insert.length = 0
            then pos - previous_width
            else pos
          in
          let cursor = After_paste pos in
          let edits = add_edit target insert edits in
          let width = if is_cursor target then insert.length else 0 in
          distribute (index + 1) shift target.from width fragments edits
            (cursor :: cursors) rest
  in
  let fragments = if per_line then text.lines else [] in
  let edits, selection = distribute 0 0 (-1) 0 fragments [] [] ranges in
  {
    edits;
    selection;
    user_event = Input_paste;
    scroll_into_view = true;
    focus_before_dispatch = false;
  }

let paste editor ~marker payload =
  if editor.read_only then Paste_consumed
  else
    match payload with
    | Clipboard_unavailable -> Capture_paste
    | Clipboard_data { plain; uri_list } ->
        let text =
          match plain with
          | Some text when not (is_empty text) -> text
          | _ -> Option.value uri_list ~default:empty_text
        in
        Pasted (complete_paste editor ~marker text)

type drag_start = { source : span; transfer_text : Text.t option }

let start_drag (editor : editor) ~draggable_widget ~transfer_available =
  let { ranges; main_index } = editor.selection in
  let main = List.nth ranges main_index in
  let source =
    match draggable_widget with
    | Some widget when widget.from >= main.to_ || widget.to_ <= main.from ->
        widget
    | _ -> main
  in
  let transfer_text =
    if transfer_available then
      Some
        (filtered editor.output_filters
           (slice editor ~separator:(line_break editor) source))
    else None
  in
  { source; transfer_text }

type 'file drop_transfer =
  | No_transfer
  | Transfer of { text : Text.t option; files : 'file list }

type 'file drop_result =
  | Drop_unhandled
  | Drop_consumed
  | Read_files of 'file list
  | Dropped of transaction

let insert_at pos insert = { span = { from = pos; to_ = pos }; insert }

let drop_changes pos insert = function
  | None -> ([ insert_at pos insert ], pos, pos + insert.length, Input_drop)
  | Some source when is_cursor source ->
      ([ insert_at pos insert ], pos, pos + insert.length, Move_drop)
  | Some source ->
      let deletion = { span = source; insert = insertion [ empty_text ] } in
      let inside = source.from <= pos && pos < source.to_ in
      let insertion = insert_at (if inside then source.to_ else pos) insert in
      let edits, anchor =
        if pos < source.from then ([ insertion; deletion ], pos)
        else
          ( [ deletion; insertion ],
            max source.from (pos - (source.to_ - source.from)) )
      in
      (* The deletion precedes the insertion in the upstream ChangeSet. At a
         point inside the deletion (including its start), both associations
         map to its start. At its end they bracket the inserted text. *)
      let head = if inside then anchor else anchor + insert.length in
      (edits, anchor, head, Move_drop)

let drop_text editor ~position ~move ~local_source raw =
  let text = filtered editor.input_filters raw in
  if is_empty text then None
  else
    let pos = position () in
    let source =
      match local_source with Some _ when move () -> local_source | _ -> None
    in
    let insert = to_insertion (configured_separator editor) text in
    let edits, anchor, head, user_event = drop_changes pos insert source in
    Some
      {
        edits;
        selection = Select_drop { anchor; head };
        user_event;
        scroll_into_view = false;
        focus_before_dispatch = true;
      }

let drop editor ~position ~local_source ~move = function
  | No_transfer -> Drop_unhandled
  | Transfer _ when editor.read_only -> Drop_consumed
  | Transfer { files = _ :: _ as files; _ } -> Read_files files
  | Transfer { text = Some text; _ } when not (is_empty text) -> (
      match drop_text editor ~position ~move ~local_source text with
      | Some transaction -> Dropped transaction
      | None -> Drop_consumed)
  | Transfer _ -> Drop_unhandled

let looks_binary text =
  let is_control unit = unit <= 0x08 || (unit >= 0x0e && unit <= 0x1f) in
  let rec scan index previous =
    if index = Text.length text then false
    else
      let current = is_control text.(index) in
      if current && previous then true else scan (index + 1) current
  in
  scan 0 false

let complete_file_drop editor ~position files =
  let text =
    List.filter_map
      (function
        | Some text when not (looks_binary text) -> Some text | _ -> None)
      files
    |> join (line_break editor)
  in
  drop_text editor ~position ~move:(fun () -> false) ~local_source:None text
