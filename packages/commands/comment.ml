(* Adapted from CodeMirror @codemirror/commands 6.11.2 at
   2d2511920a7201ba65e3a9d86e5bd941aef8dc25 (MIT, see LICENSE). *)

open Codemirror_ml_state

type block_tokens = Editor_state.Language_data.block_comment = {
  opening : Utf16.t;
  closing : Utf16.t;
}
type tokens = Editor_state.Language_data.comment_tokens = {
  line : Utf16.t option;
  block : block_tokens option;
}

let tokens = Editor_state.Language_data.comment_tokens
let no_tokens = { line = None; block = None }

let config state pos =
  match Editor_state.language_data_at state ~side:After tokens pos with
  | first :: _ -> first
  | [] -> no_tokens

let line_token config =
  match config.line with Some text when Utf16.length text > 0 -> Some text | _ -> None
let space = Utf16.of_utf8 " "

type mode = Toggle | Comment | Uncomment
type span = Command_pure_edit.span = { from : int; to_ : int }

let bounds range = { from = Selection_range.from range; to_ = Selection_range.to_ range }

let selection_ranges state = Editor_selection.ranges (Editor_state.selection state)

let matches source start token =
  let length = Utf16.length token in
  start >= 0 && start + length <= Utf16.length source &&
  let rec check index =
    index = length ||
    (Utf16.get source (start + index) = Utf16.get token index && check (index + 1))
  in
  check 0

let space_at text offset =
  offset >= 0 && offset < Utf16.length text
  && Command_pure_edit.is_space (Utf16.get text offset)

let leading_space text =
  let rec scan offset = if space_at text offset then scan (offset + 1) else offset in
  scan 0

let trailing_space text =
  let rec scan offset = if space_at text (offset - 1) then scan (offset - 1) else offset in
  let length = Utf16.length text in
  length - scan length

let insert from text =
  Change_set.Edit { from; to_ = None; insert = Some (Change_set.String text) }

let delete from to_ = Change_set.Edit { from; to_ = Some to_; insert = None }

type delimiters = { opening : span; closing : span }

let find_block_comment state (tokens : block_tokens) { from; to_ } =
  let margin = 50 in
  let open_length = Utf16.length tokens.opening and close_length = Utf16.length tokens.closing in
  let slice from to_ = Editor_state.slice_doc state ~from ~to_ () in
  let before = slice (from - margin) from and after = slice to_ (to_ + margin) in
  let space_before = trailing_space before and space_after = leading_space after in
  let open_at = Utf16.length before - space_before - open_length in
  if matches before open_at tokens.opening && matches after space_after tokens.closing then
    let opening_end = from - space_before and closing_start = to_ + space_after in
    Some
      { opening = { from = opening_end - open_length; to_ = opening_end + min space_before 1 };
        closing = { from = closing_start - min space_after 1; to_ = closing_start + close_length } }
  else
    let start, finish =
      if to_ - from <= 2 * margin then let text = slice from to_ in (text, text)
      else (slice from (from + margin), slice (to_ - margin) to_)
    in
    let open_at = leading_space start and space_end = trailing_space finish in
    let close_at = Utf16.length finish - space_end - close_length in
    if matches start open_at tokens.opening && matches finish close_at tokens.closing then
      let opening_start = from + open_at and closing_end = to_ - space_end in
      let open_margin = if space_at start (open_at + open_length) then 1 else 0 in
      let close_margin = if space_at finish (close_at - 1) then 1 else 0 in
      Some
        { opening = { from = opening_start; to_ = opening_start + open_length + open_margin };
          closing = { from = closing_end - close_length - close_margin; to_ = closing_end } }
    else None

let selected_line_ranges state =
  let doc = Editor_state.doc state in
  let collect ranges range =
    let { from; to_ } = bounds range in
    let first = Text.line_bounds_at doc from in
    let last = if to_ <= first.to_ then first else Text.line_bounds_at doc to_ in
    let last =
      if last.from > first.from && last.from = to_ then Text.line_bounds doc (last.number - 1)
      else last
    in
    match ranges with
    | prior :: tail when prior.to_ > first.from -> { prior with to_ = last.to_ } :: tail
    | _ ->
        let line = Text.line doc first.number in
        { from = first.from + leading_space line.text; to_ = last.to_ } :: ranges
  in
  List.rev (List.fold_left collect [] (selection_ranges state))

let block_changes mode state ranges =
  let rec collect acc = function
    | [] -> Some (List.rev acc)
    | range :: rest ->
        match (config state range.from).block with
        | None -> None
        | Some tokens -> collect ((range, tokens, find_block_comment state tokens range) :: acc) rest
  in
  match collect [] ranges with
  | None -> None
  | Some ranges ->
      let changes =
        if mode <> Uncomment && List.exists (fun (_, _, existing) -> Option.is_none existing) ranges
        then
          List.concat_map
            (function
              | { from; to_ }, (tokens : block_tokens), None ->
                  [ insert from (Utf16.append tokens.opening space);
                    insert to_ (Utf16.append space tokens.closing) ]
              | _ -> [])
            ranges
        else if mode <> Comment then
          List.concat_map
            (function
              | _, _, Some { opening; closing } ->
                  [ delete opening.from opening.to_; delete closing.from closing.to_ ]
              | _ -> [])
            ranges
        else []
      in
      match changes with [] -> None | _ -> Some (Transaction.spec ~changes:(Change_set.Specs changes) ())

type line_comment = { line_start : int; indent : int; empty : bool; comment_end : int option }

let line_changes mode state =
  let doc = Editor_state.doc state in
  let last_start = ref (-1) in
  let collect range =
    let { from; to_ } = bounds range in
    let first = Text.line_at doc from in
    match line_token (config state first.from) with
    | None -> []
    | Some token ->
        let token_length = Utf16.length token in
        let insertion = Utf16.append token space in
        let rec walk (line : Text.line) min_indent reversed =
          let min_indent, reversed =
            if line.from > !last_start && (from = to_ || to_ > line.from) then (
              last_start := line.from;
              let indent = leading_space line.text in
              let empty = indent = Text.line_length line in
              let min_indent = if empty then min_indent else min min_indent indent in
              let comment_end =
                if matches line.text indent token then
                  let after_token = indent + token_length in
                  let extra =
                    if after_token < Text.line_length line
                       && Utf16.get line.text after_token = 32 then 1 else 0
                  in
                  Some (line.from + after_token + extra)
                else None
              in
              let entry = { line_start = line.from; indent; empty; comment_end } in
              (min_indent, entry :: reversed))
            else (min_indent, reversed)
          in
          if line.to_ < to_ then walk (Text.line doc (line.number + 1)) min_indent reversed
          else
            let single = match reversed with [ _ ] -> true | _ -> false in
            List.rev_map
              (fun entry ->
                let target = if entry.empty then entry.indent else min_indent in
                (entry, target, insertion, single || not entry.empty))
              reversed
        in
        walk first max_int []
  in
  let lines = List.concat_map collect (selection_ranges state) in
  if mode <> Uncomment
     && List.exists (fun (line, _, _, eligible) -> eligible && Option.is_none line.comment_end) lines
  then
    let edits =
      List.filter_map
        (fun (entry, target, insertion, eligible) ->
          if eligible then Some (insert (entry.line_start + target) insertion)
          else None)
        lines
    in
    let changes = Editor_state.changes state (Change_set.Specs edits) in
    let selection = Editor_selection.map (Editor_state.selection state) ~assoc:1 (Change_set.desc changes) in
    Some (Transaction.spec ~changes:(Change_set.Set changes) ~selection ())
  else if mode <> Comment then
    let changes =
      List.filter_map
        (fun (entry, _, _, _) ->
          Option.map (delete (entry.line_start + entry.indent)) entry.comment_end)
        lines
    in
    match changes with [] -> None | _ -> Some (Transaction.spec ~changes:(Change_set.Specs changes) ())
  else None

let command plan ~state ~dispatch =
  not (Editor_state.read_only state)
  && match plan state with
     | None -> false
     | Some spec -> dispatch (Editor_state.update state [ spec ]); true

let toggle_line_comment = command (line_changes Toggle)
let line_comment = command (line_changes Comment)
let line_uncomment = command (line_changes Uncomment)

let block mode = command (fun state -> block_changes mode state (List.map bounds (selection_ranges state)))
let toggle_block_comment = block Toggle
let block_comment = block Comment
let block_uncomment = block Uncomment

let toggle_block_comment_by_line =
  command (fun state -> block_changes Toggle state (selected_line_ranges state))

let toggle_comment ~state ~dispatch =
  let main = Editor_selection.main (Editor_state.selection state) in
  let line = Text.line_bounds_at (Editor_state.doc state) (Selection_range.from main) in
  let tokens = config state line.from in
  match line_token tokens, tokens.block with
  | Some _, _ -> toggle_line_comment ~state ~dispatch
  | None, Some _ -> toggle_block_comment_by_line ~state ~dispatch
  | None, None -> false
