(* Ported from @codemirror/language src/stream-parser.ts at
   21a38068286652eceb17d8e02da88cbed52f8263.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module State = Codemirror_ml_state
module Editor = State.Editor_state
module Doc = State.Text
module Parser = Codemirror_ml_streamparser.Stream_parser
module Stream = Stream_parser.String_stream
module Chunks = Map.Make (Int)

type metadata = Editor.Language_data.value list
type token = { from : int; to_ : int; style : string }
type range = { from : int; to_ : int }
type error = Failed_to_advance of { position : int } | Invalid_ranges
type 'state chunk = { tokens : token list; after : 'state }
type widths = { tab : int; unit : int }

type 'state parsed = {
  parser : ('state, metadata) Parser.t;
  doc : Doc.t;
  widths : widths;
  chunks : 'state chunk Chunks.t;
  skipped : range list;
}

type 'state active_parse = {
  viewport : range option;
  result : ('state parsed, error) result;
}

type 'state t = {
  parser : ('state, metadata) Parser.t;
  extension : State.Extension.t;
  field : 'state active_parse option State.State_field.t;
  data : (metadata, metadata list) State.Facet.t;
}

let chunk_size = 512
let fragment_margin = 25
let initial_viewport_size = 3_000
let max_viewport_distance = 100_000
let max_line_length = 10_000
let max_indent_scan = 10_000

let read_token parser state ~line_from stream =
  match Stream_parser.read_token parser stream state with
  | Error Failed_to_advance ->
      Error (Failed_to_advance { position = line_from + Stream.start stream })
  | Ok _ as result -> result

let scan_line parser widths state ~from ~line ~length ?override ~limit emit =
  if Stream.Text.length line = 0 then (
    parser.Parser.blank_line state widths.unit;
    Ok ())
  else
    let stream =
      Stream.create ?override_indent:override ~tab_size:widths.tab
        ~indent_unit:widths.unit line
    in
    let rec loop () =
      if Stream.pos stream >= length then Ok ()
      else
        match read_token parser state ~line_from:from stream with
        | Error _ as error -> error
        | Ok style ->
            let start = Stream.start stream in
            emit start (Stream.pos stream) style;
            if start > limit then Ok () else loop ()
    in
    loop ()

type line = { text : Stream.Text.t; end_ : int }
type input = {
  read_line : int -> line;
  advance : int -> unit;
  project : (int -> int -> int -> int * int) option;
  stop : int;
}

let whole_input doc from =
  let first = Doc.line_at doc from in
  let lines = Doc.iter_lines doc ~from:first.number () in
  let read_line position =
    let text = Doc.Cursor.value (Doc.Cursor.next lines) in
    if position = from && from <> first.from then
      { text = Stream.Text.sub text (from - first.from) (first.to_ - from);
        end_ = first.to_ }
    else { text; end_ = position + Stream.Text.length text }
  in
  { read_line; advance = (fun _ -> ()); project = None; stop = Doc.length doc }

let ranged_input doc ranges =
  let stop = ranges.(Array.length ranges - 1).to_ in
  let range_index = ref 0 and offset = ref 0 in
  let line_after from =
    let line = Doc.line_at doc from in
    let end_ = min stop line.to_ in
    Stream.Text.sub line.text (from - line.from) (end_ - from), end_
  in
  let rec truncate pieces drop =
    if drop <= 0 then pieces else
      match pieces with
      | [] -> []
      | piece :: rest ->
          let length = Stream.Text.length piece in
          if drop >= length then truncate rest (drop - length)
          else Stream.Text.sub piece 0 (length - drop) :: rest
  in
  let read_line from =
    offset := 0;
    let rec collect index pieces length end_ =
      let range_end = ranges.(index).to_ in
      if range_end >= end_ then
        { text = Stream.Text.concat (List.rev pieces); end_ }
      else
        let cut = length + range_end - end_ in
        let keep = if cut < 0 then max 0 (length + cut) else cut in
        let pieces = truncate pieces (length - keep) in
        let next = index + 1 in
        if next = Array.length ranges then
          { text = Stream.Text.concat (List.rev pieces); end_ }
        else
          let piece, end_ = line_after ranges.(next).from in
          collect next (piece :: pieces) (keep + Stream.Text.length piece) end_
    in
    let text, end_ = line_after from in
    collect !range_index [text] (Stream.Text.length text) end_
  in
  let advance position =
    while !range_index < Array.length ranges - 1
          && ranges.(!range_index).to_ < position do
      incr range_index
    done
  in
  let rec skip_gaps position right =
    let end_ = ranges.(!range_index).to_ in
    let off_position = position + !offset in
    if !range_index = Array.length ranges - 1
       || end_ > off_position || end_ = off_position && not right then
      off_position
    else (
      incr range_index;
      offset := !offset + ranges.(!range_index).from - end_;
      skip_gaps position right)
  in
  let project position from to_ =
    let from = skip_gaps (position + from) true in
    let to_ = skip_gaps (position + to_) false in
    (from, to_)
  in
  { read_line; advance; project = Some project; stop }

let scan_document parser doc widths ~initial_width ~chunks ~skipped ~from
    ?viewport_end input =
  let stop = Option.value viewport_end ~default:input.stop in
  let state =
    match Chunks.max_binding_opt chunks with
    | Some (position, chunk) when position = from -> parser.Parser.copy_state chunk.after
    | _ -> parser.start_state initial_width
  in
  let chunk_start = ref from and chunks = ref chunks in
  let tokens : token list ref = ref [] in
  let emit line_from start stop = function
    | None | Some "" -> ()
    | Some style ->
        let from, to_ = match input.project with
          | None -> (line_from + start, line_from + stop)
          | Some project -> project line_from start stop
        in
        (match !tokens with
        | last :: rest
          when parser.merge_tokens && last.to_ = from && last.style = style ->
            tokens := { last with to_ } :: rest
        | _ -> tokens := { from; to_; style } :: !tokens)
  in
  let finish_chunk position =
    let chunk = { tokens = List.rev !tokens; after = parser.copy_state state } in
    chunks := Chunks.add position chunk !chunks;
    tokens := [];
    chunk_start := position
  in
  let rec loop position =
    if position >= stop then Ok { parser; doc; widths; chunks = !chunks; skipped }
    else
      let { text = line; end_ } = input.read_line position in
      let length = Stream.Text.length line in
      match
        scan_line parser widths state ~from:position ~line ~length
          ~limit:max_line_length (emit position)
      with
      | Error _ as error -> error
      | Ok () ->
          input.advance end_;
          let next = min input.stop (end_ + 1) in
          if next >= stop || next - !chunk_start >= chunk_size then
            finish_chunk next;
          loop next
  in
  loop from

let direct_widths tab_size unit_width =
  let widths = { tab = tab_size; unit = Option.value unit_width ~default:2 } in
  let initial_width = Option.value unit_width ~default:4 in
  (widths, initial_width)

let parse ?(tab_size = 4) ?unit_width language doc =
  let widths, initial_width = direct_widths tab_size unit_width in
  scan_document language.parser doc widths ~initial_width ~chunks:Chunks.empty
    ~skipped:[] ~from:0 (whole_input doc 0)

let active_language =
  State.Facet.define ~static:true
    ~combine:(function [] -> None | id :: _ -> Some id)
    ()

let is_active id state =
  match Editor.facet state active_language with
  | Some active -> active == id
  | None -> false

let state_widths state =
  { tab = Editor.tab_size state; unit = Indent.state_indent_unit state }

let prefix_through chunks through =
  let prefix, at, _ = Chunks.split through chunks in
  match at with None -> prefix | Some chunk -> Chunks.add through chunk prefix

let frontier chunks =
  match Chunks.max_binding_opt chunks with None -> 0 | Some (position, _) -> position

let reuse_prefix chunks changes =
  let first = ref (State.Change_set.length changes) in
  State.Change_desc.iter_changed_ranges (State.Change_set.desc changes)
    (fun from _ _ _ -> first := min !first from);
  prefix_through chunks (!first - fragment_margin)

let map_viewport (viewport : range) changes =
  { from = State.Change_desc.map_pos changes ~assoc:(-1) viewport.from;
    to_ = State.Change_desc.map_pos changes ~assoc:1 viewport.to_ }

let set_viewport = State.State_effect.define ~map:(fun viewport changes ->
  Some (map_viewport viewport changes)) ()

let newly_visible viewport skipped =
  match viewport with
  | None -> []
  | Some viewport ->
      List.filter (fun (gap : range) -> gap.from < viewport.to_ && viewport.from < gap.to_) skipped

let define parser =
  let id = ref () in
  let parse_state state widths chunks skipped viewport =
    let doc = Editor.doc state in
    let prefix_end = frontier chunks in
    let skipped = List.filter (fun (gap : range) -> gap.to_ <= prefix_end) skipped in
    let from, skipped =
      match viewport with
      | Some viewport when viewport.from - prefix_end > max_viewport_distance
                           && viewport.from < viewport.to_ ->
          (viewport.from, { from = prefix_end; to_ = viewport.from } :: skipped)
      | _ -> (prefix_end, skipped)
    in
    let viewport_end = Option.map (fun (viewport : range) -> viewport.to_) viewport in
    let result =
      scan_document parser doc widths ~initial_width:widths.unit ~chunks
        ~skipped ~from ?viewport_end (whole_input doc from)
    in
    Some { viewport; result }
  in
  let create state =
    if is_active id state then
      let viewport = { from = 0; to_ = min initial_viewport_size (Doc.length (Editor.doc state)) } in
      parse_state state (state_widths state) Chunks.empty [] (Some viewport)
    else None
  in
  let update previous transaction =
    let state = State.Transaction.state transaction in
    if not (is_active id state) then None
    else
      let widths = state_widths state in
      let changes = State.Transaction.changes transaction in
      let doc_changed = State.Transaction.doc_changed transaction in
      let viewport = Option.bind previous (fun parsed -> parsed.viewport) in
      let viewport =
        if doc_changed then Option.map (fun viewport -> map_viewport viewport
          (State.Change_set.desc changes)) viewport
        else viewport
      in
      let length = Doc.length (Editor.doc state) in
      let viewport = List.fold_left (fun viewport update ->
        match State.State_effect.get set_viewport update with
        | Some range when range.from >= 0 && range.from <= range.to_ && range.to_ <= length ->
            Some range
        | _ -> viewport
      ) viewport (State.Transaction.effects transaction) in
      match previous with
      | Some ({ result = Ok parsed; _ } as old) when parsed.widths = widths ->
          if not doc_changed && old.viewport = viewport then previous
          else
            let chunks = if doc_changed then reuse_prefix parsed.chunks changes else parsed.chunks in
            let visible = newly_visible viewport parsed.skipped in
            let chunks = List.fold_left (fun chunks (gap : range) ->
              prefix_through chunks gap.from) chunks visible in
            if doc_changed || visible <> [] ||
                Option.fold ~none:false ~some:(fun (range : range) -> range.to_ > frontier chunks) viewport
            then parse_state state widths chunks parsed.skipped viewport
            else Some { old with viewport }
      | _ -> parse_state state widths Chunks.empty [] viewport
  in
  let field = State.State_field.define ~create ~update () in
  let data =
    match parser.Parser.language_data with
    | None | Some [] -> State.Facet.define_list ()
    | Some base ->
        State.Facet.define ~combine:(fun values -> values @ [ base ]) ()
  in
  let metadata =
    State.Facet.of_ Editor.language_data
      (fun state _ _ -> if is_active id state then Editor.facet state data else [])
  in
  let extension =
    State.Extension.group
      [ State.Facet.of_ active_language id; State.State_field.extension field; metadata ]
  in
  { parser; extension; field; data }

let name language = language.parser.name
let allows_nesting _ = false
let extension language = language.extension
let parsed language state =
  Option.map (fun parsed -> parsed.result) (Option.join (Editor.field_opt state language.field))
let data language = language.data

let tokens (parsed : 'state parsed) =
  Chunks.to_seq parsed.chunks
  |> Seq.flat_map (fun (_, chunk) -> List.to_seq chunk.tokens)

let parse_ranges ?(tab_size = 4) ?unit_width language doc ranges =
  let length = Doc.length doc in
  let rec valid previous = function
    | [] -> true
    | range :: rest ->
        range.from >= previous && range.to_ >= range.from && range.to_ <= length
        && valid range.to_ rest
  in
  match ranges with
  | first :: _ when valid 0 ranges ->
      let widths, initial_width = direct_widths tab_size unit_width in
      let input = ranged_input doc (Array.of_list ranges) in
      scan_document language.parser doc widths ~initial_width ~chunks:Chunks.empty
        ~skipped:[] ~from:first.from input
      |> Result.map tokens
  | _ -> Error Invalid_ranges

let text_after_indent line =
  let length = Stream.Text.length line in
  let rec leading i =
    if i < length && Stream.is_whitespace_code_unit (Stream.Text.get line i)
    then leading (i + 1) else i
  in
  let rec content_end i =
    if i = length then i
    else match Stream.Text.get line i with
      | 0x0a | 0x0d | 0x2028 | 0x2029 -> i
      | _ -> content_end (i + 1)
  in
  let from = leading 0 in
  Stream.Text.sub line from (content_end from - from)

let indent ?override_indentation (parsed : 'state parsed) position =
  let target = Doc.line_at parsed.doc position in
  let parser = parsed.parser and widths = parsed.widths in
  let checkpoint = Chunks.find_last_opt (fun end_ -> end_ <= position) parsed.chunks in
  let from = match checkpoint with None -> 0 | Some (end_, _) -> end_ + 1 in
  if position - from > max_indent_scan then Ok None
  else
    let state = match checkpoint with
      | None -> parser.start_state widths.unit
      | Some (_, chunk) -> parser.copy_state chunk.after
    in
    let rec replay pos =
      if pos >= position then
        Ok (parser.indent state (text_after_indent target.text) ~unit_width:widths.unit)
      else
        let line = Doc.line_at parsed.doc pos in
        let end_ = min position line.to_ in
        let length = end_ - line.from in
        let override = match override_indentation with
          | None -> None
          | Some get -> (
              match get line.from with
              | Some n when n >= 0 -> Some n
              | _ -> None)
        in
        match scan_line parser widths state ~from:line.from ~line:line.text ~length
                ?override ~limit:max_int (fun _ _ _ -> ()) with
        | Error _ as error -> error
        | Ok () -> replay (line.to_ + 1)
    in
    replay from
