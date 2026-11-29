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
type error = Failed_to_advance of { position : int }
type 'state chunk = { tokens : token list; after : 'state }
type widths = { tab : int; unit : int }

type 'state parsed = {
  parser : ('state, metadata) Parser.t;
  doc : Doc.t;
  widths : widths;
  chunks : 'state chunk Chunks.t;
}

type 'state t = {
  parser : ('state, metadata) Parser.t;
  extension : State.Extension.t;
  field : ('state parsed, error) result option State.State_field.t;
  data : (metadata, metadata list) State.Facet.t;
}

let chunk_size = 512
let fragment_margin = 25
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

let scan_document parser doc widths ~initial_width ~chunks ~from =
  let stop = Doc.length doc in
  let state =
    match Chunks.max_binding_opt chunks with
    | None -> parser.Parser.start_state initial_width
    | Some (_, chunk) -> parser.copy_state chunk.after
  in
  let chunk_start = ref from and chunks = ref chunks and tokens = ref [] in
  let emit line_from start stop = function
    | None | Some "" -> ()
    | Some style ->
        let from = line_from + start and to_ = line_from + stop in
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
  let first_line = (Doc.line_at doc from).number in
  let lines = Doc.iter_lines doc ~from:first_line () in
  let rec loop position =
    if position = stop then Ok { parser; doc; widths; chunks = !chunks }
    else
      let line = Doc.Cursor.value (Doc.Cursor.next lines) in
      let length = Stream.Text.length line in
      match
        scan_line parser widths state ~from:position ~line ~length
          ~limit:max_line_length (emit position)
      with
      | Error _ as error -> error
      | Ok () ->
          let next = min stop (position + length + 1) in
          if next = stop || next - !chunk_start >= chunk_size then
            finish_chunk next;
          loop next
  in
  loop from

let parse ?(tab_size = 4) ?unit_width language doc =
  let widths = { tab = tab_size; unit = Option.value unit_width ~default:2 } in
  let initial_width = Option.value unit_width ~default:4 in
  scan_document language.parser doc widths ~initial_width ~chunks:Chunks.empty
    ~from:0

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

let reuse_prefix chunks changes =
  let first = ref (State.Change_set.length changes) in
  State.Change_desc.iter_changed_ranges (State.Change_set.desc changes)
    (fun from _ _ _ -> first := min !first from);
  let through = !first - fragment_margin in
  let prefix, at, _ = Chunks.split through chunks in
  match at with None -> prefix | Some chunk -> Chunks.add through chunk prefix

let define parser =
  let id = ref () in
  let parse_state state widths chunks =
    let from = match Chunks.max_binding_opt chunks with None -> 0 | Some (pos, _) -> pos in
    Some (scan_document parser (Editor.doc state) widths ~initial_width:widths.unit ~chunks ~from)
  in
  let create state =
    if is_active id state then parse_state state (state_widths state) Chunks.empty
    else None
  in
  let update previous transaction =
    let state = State.Transaction.state transaction in
    if not (is_active id state) then None
    else
      let widths = state_widths state in
      match previous with
      | Some (Ok parsed) when parsed.widths = widths ->
          if not (State.Transaction.doc_changed transaction) then previous
          else parse_state state widths
            (reuse_prefix parsed.chunks (State.Transaction.changes transaction))
      | _ -> parse_state state widths Chunks.empty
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
let parsed language state = Option.join (Editor.field_opt state language.field)
let data language = language.data

let tokens (parsed : 'state parsed) =
  Chunks.to_seq parsed.chunks
  |> Seq.flat_map (fun (_, chunk) -> List.to_seq chunk.tokens)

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
