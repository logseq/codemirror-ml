(* Adapted from CodeMirror @codemirror/commands 6.11.2 at
   2d2511920a7201ba65e3a9d86e5bd941aef8dc25 (MIT, see LICENSE). *)

type span = { from : int; to_ : int }
type line = { number : int; line_span : span }
type direction = Backward | Forward
type association = Before | Neutral | After
type range = { anchor : int; head : int; assoc : association }
type category = Space | Word | Other
type line_block = { block_span : span; ranges : range list }
type 'text change = { span : span; insert : 'text }
type 'text range_edit = { changes : 'text change list; selection : range option }
type 'text move = { move_changes : 'text change list; selection_candidates : range list }
type indentation_error = Invalid_tab_size | Invalid_indent_unit
type simulated_break = { pos : int; double : bool }
type indentation_service =
  line:line -> previous:(line_start:int -> int option) -> int option

type group_services = {
  cluster_break : line:line -> pos:int -> direction -> int;
  categorize : at:int -> span -> category;
  skip_atomic : pos:int -> direction -> int;
}

module type Text = sig
  type t

  val length : t -> int
  val line_count : t -> int
  val line : t -> int -> line
  val line_at : t -> int -> line
  val code_unit : t -> int -> int
  val slice : t -> span -> t
  val of_code_units : int array -> t
  val concat : t list -> t
  val empty : t
  val line_break : t
end

let bounds range =
  { from = min range.anchor range.head; to_ = max range.anchor range.head }

let cursor assoc pos = { anchor = pos; head = pos; assoc }

let directional_range anchor head =
  let assoc = if anchor = head then Neutral else if anchor > head then After else Before in
  { anchor; head; assoc }

(* ECMAScript WhiteSpace and LineTerminator, matching the source's [\\s]. *)
let is_space = function
  | 0x0009 | 0x000A | 0x000B | 0x000C | 0x000D | 0x0020 | 0x00A0 | 0x1680
  | 0x2028 | 0x2029 | 0x202F | 0x205F | 0x3000 | 0xFEFF -> true
  | code -> code >= 0x2000 && code <= 0x200A

let is_matching_ascii_pair opening closing =
  match opening, closing with (40, 41) | (91, 93) | (123, 125) -> true | _ -> false

let change from to_ insert = { span = { from; to_ }; insert }

module Make (Text : Text) = struct
  type indentation = { tab_size : int; unit : Text.t; character : int }

  let indentation ~tab_size ~unit =
    let length = Text.length unit in
    if tab_size <= 0 then Error Invalid_tab_size
    else if length = 0 then Error Invalid_indent_unit
    else
      let character = Text.code_unit unit 0 in
      let rec repeats pos =
        pos = length || (Text.code_unit unit pos = character && repeats (pos + 1))
      in
      if is_space character && repeats 1 then Ok { tab_size; unit; character }
      else Error Invalid_indent_unit

  let space_end doc from to_ =
    let rec scan pos =
      if pos < to_ && is_space (Text.code_unit doc pos) then scan (pos + 1) else pos
    in
    scan from

  let indentation_columns config doc from to_ =
    let rec scan pos column =
      if pos = to_ then column
      else
        let width =
          if Text.code_unit doc pos = 9 then config.tab_size - (column mod config.tab_size) else 1
        in
        scan (pos + 1) (column + width)
    in
    scan from 0

  let indent_text config columns =
    let columns = max 0 columns in
    let tabs, rest, character =
      if config.character = 9 then
        (columns / config.tab_size, columns mod config.tab_size, 32)
      else (0, columns, config.character)
    in
    Text.of_code_units (Array.init (tabs + rest) (fun pos -> if pos < tabs then 9 else character))

  let selected_lines doc range =
    let { from; to_ } = bounds range in
    let first = Text.line_at doc from and last = Text.line_at doc to_ in
    if from < to_ && to_ = last.line_span.from then (first, Text.line doc (last.number - 1))
    else (first, last)

  let selected_line_blocks doc ranges : line_block list =
    let rec collect upto blocks = function
      | [] -> List.rev_map (fun block -> { block with ranges = List.rev block.ranges }) blocks
      | range :: tail ->
          let first, last = selected_lines doc range in
          let blocks =
            match blocks with
            | block :: rest when first.number <= upto ->
                { block_span = { block.block_span with to_ = last.line_span.to_ };
                  ranges = range :: block.ranges }
                :: rest
            | _ ->
                { block_span = { from = first.line_span.from; to_ = last.line_span.to_ };
                  ranges = [ range ] }
                :: blocks
          in
          collect (last.number + 1) blocks tail
    in
    collect 0 [] ranges

  let delete_trailing_whitespace doc =
    let line_count = Text.line_count doc in
    let rec trim start pos =
      if pos > start && is_space (Text.code_unit doc (pos - 1)) then trim start (pos - 1)
      else pos
    in
    let rec lines number changes =
      if number > line_count then List.rev changes
      else
        let { line_span = { from; to_ }; _ } = Text.line doc number in
        let trimmed = trim from to_ in
        let changes = if trimmed < to_ then change trimmed to_ Text.empty :: changes else changes in
        lines (number + 1) changes
    in
    lines 1 []

  (* changeBySelectedLine maps both endpoints forward through each range's own
     changes, before changeByRange maps them through the other ranges' changes. *)
  let map_forward changes pos =
    let rec loop offset = function
      | [] -> pos + offset
      | edit :: rest ->
          let { from; to_ } = edit.span in
          let inserted = Text.length edit.insert in
          if pos < from then pos + offset
          else if pos < to_ then (if pos = from then from else from + inserted) + offset
          else loop (offset + inserted - (to_ - from)) rest
    in
    loop 0 changes

  let change_selected_lines doc ranges by_line : Text.t range_edit list =
    let at_line = ref 0 in
    List.map
      (fun range ->
        let first, last = selected_lines doc range in
        let rec collect number acc =
          if number > last.number then List.rev acc
          else
            let acc =
              match by_line (Text.line doc number) range with
              | None -> acc
              | Some edit -> edit :: acc
            in
            collect (number + 1) acc
        in
        let changes = collect (max first.number (!at_line + 1)) [] in
        at_line := max !at_line last.number;
        let anchor = map_forward changes range.anchor in
        let head = map_forward changes range.head in
        { changes; selection = Some (directional_range anchor head) })
      ranges

  let indent_more config doc ranges =
    change_selected_lines doc ranges (fun (line : line) _ ->
        let from = line.line_span.from in
        Some (change from from config.unit))

  let common_prefix first first_from first_to second =
    let end_ = min (first_to - first_from) (Text.length second) in
    let rec scan pos =
      if pos < end_ && Text.code_unit first (first_from + pos) = Text.code_unit second pos then
        scan (pos + 1)
      else pos
    in
    scan 0

  let indent_less config doc ranges =
    let width =
      Text.length config.unit * (if config.character = 9 then config.tab_size else 1)
    in
    change_selected_lines doc ranges (fun (line : line) _ ->
        let { from; to_ } = line.line_span in
        let finish = space_end doc from to_ in
        if finish = from then None
        else
          let columns = indentation_columns config doc from finish in
          let replacement = indent_text config (max 0 (columns - width)) in
          let keep = common_prefix doc from finish replacement in
          let insert = Text.slice replacement { from = keep; to_ = Text.length replacement } in
          Some (change (from + keep) finish insert))

  let indent_selection config (service : indentation_service) doc ranges =
    let updated = Hashtbl.create 8 in
    let previous ~line_start = Hashtbl.find_opt updated line_start in
    change_selected_lines doc ranges (fun line range ->
        match service ~line ~previous with
        | None -> None
        | Some columns ->
            let { from; to_ } = line.line_span in
            let finish = space_end doc from to_ in
            let columns = if finish = to_ then 0 else columns in
            let replacement = indent_text config columns in
            if Text.length replacement = finish - from
               && common_prefix doc from finish replacement = finish - from
               && (bounds range).from >= finish
            then None
            else (
              Hashtbl.replace updated from columns;
              Some (change from finish replacement)))

  let insert_newline_keep_indent doc range : Text.t range_edit =
    let { from; to_ } = bounds range in
    let line = Text.line_at doc from in
    let indent =
      Text.slice doc { line.line_span with to_ = space_end doc line.line_span.from line.line_span.to_ }
    in
    let insert = Text.concat [ Text.line_break; indent ] in
    { changes = [ change from to_ insert ];
      selection = Some (cursor Neutral (from + 1 + Text.length indent)) }

  let adjacent_brackets doc pos =
    pos > 0 && pos < Text.length doc
    && is_matching_ascii_pair (Text.code_unit doc (pos - 1)) (Text.code_unit doc pos)

  let newline_and_indent config ~at_line_end ~matching_brackets ~indent_at_break doc range
      : Text.t range_edit =
    let initial = bounds range in
    let line = Text.line_at doc initial.from in
    let bracket_gap =
      if at_line_end || initial.from <> initial.to_ then None
      else if adjacent_brackets doc initial.from then Some initial
      else matching_brackets ~pos:initial.from
    in
    let { from; to_ } =
      if at_line_end then
        let finish =
          if initial.to_ <= line.line_span.to_ then line.line_span.to_
          else (Text.line_at doc initial.to_).line_span.to_
        in
        { from = finish; to_ = finish }
      else initial
    in
    let double = Option.is_some bracket_gap in
    let columns =
      match indent_at_break { pos = from; double } with
      | Some columns -> columns
      | None ->
          let current = Text.line_at doc from in
          indentation_columns config doc current.line_span.from
            (space_end doc current.line_span.from current.line_span.to_)
    in
    let indent = indent_text config columns in
    let from, to_, extra =
      match bracket_gap with
      | Some gap ->
          let closing_columns =
            indentation_columns config doc line.line_span.from
              (space_end doc line.line_span.from from)
          in
          (gap.from, gap.to_, [ Text.line_break; indent_text config closing_columns ])
      | None ->
          let to_ = space_end doc to_ line.line_span.to_ in
          (* Upstream passes the absolute [from] as the slice end into line text. *)
          let prefix_end =
            line.line_span.from + min (line.line_span.to_ - line.line_span.from) from
          in
          let from =
            if from > line.line_span.from && from - line.line_span.from < 100
               && space_end doc line.line_span.from prefix_end = prefix_end
            then line.line_span.from
            else from
          in
          (from, to_, [])
    in
    let insert = Text.concat (Text.line_break :: indent :: extra) in
    { changes = [ change from to_ insert ];
      selection = Some (cursor Neutral (from + 1 + Text.length indent)) }

  let group_target services direction doc head =
    let line = Text.line_at doc head in
    let boundary, step, last_line =
      match direction with
      | Forward -> (line.line_span.to_, 1, Text.line_count doc)
      | Backward -> (line.line_span.from, -1, 1)
    in
    let rec scan category pos =
      if pos = boundary then
        if pos = head && line.number <> last_line then pos + step else pos
      else
        let next = services.cluster_break ~line ~pos direction in
        if (next - pos) * step <= 0 || (boundary - next) * step < 0 then
          invalid_arg "Command_pure_edit: invalid cluster boundary";
        let cluster = { from = min next pos; to_ = max next pos } in
        let next_category = services.categorize ~at:head cluster in
        match category with
        | Some current ->
            if current <> next_category then pos else scan category next
        | None ->
            let leading_space =
              pos = head && cluster.to_ - cluster.from = 1
              && Text.code_unit doc cluster.from = 32
            in
            scan (if leading_space then None else Some next_category) next
    in
    scan None head

  let delete_group services direction doc range : Text.t range_edit * direction option =
    let { from; to_ } = bounds range in
    let from, to_, event =
      if from < to_ then
        (services.skip_atomic ~pos:from Backward, services.skip_atomic ~pos:to_ Forward, None)
      else
        let target = group_target services direction doc from in
        if target = from then (from, to_, None)
        else
          let target = services.skip_atomic ~pos:target direction in
          (min from target, max from target, Some direction)
    in
    let edit =
      if from = to_ then { changes = []; selection = None }
      else
        { changes = [ change from to_ Text.empty ];
          selection = Some (cursor (if from < range.head then Before else After) from) }
    in
    (edit, event)

  let move_lines direction doc ranges =
    let length = Text.length doc in
    let move (changes, candidates) (block : line_block) =
      let { from; to_ } = block.block_span in
      match direction with
      | Forward when to_ < length ->
          let neighbor = Text.line_at doc (to_ + 1) in
          let text = Text.slice doc neighbor.line_span in
          let size = Text.length text + 1 in
          let shift pos = min length (pos + size) in
          let changes =
            change from from (Text.concat [ text; Text.line_break ])
            :: change to_ neighbor.line_span.to_ Text.empty :: changes
          in
          let candidates =
            List.fold_left
              (fun acc { anchor; head; _ } -> directional_range (shift anchor) (shift head) :: acc)
              candidates block.ranges
          in
          (changes, candidates)
      | Backward when from > 0 ->
          let neighbor = Text.line_at doc (from - 1) in
          let text = Text.slice doc neighbor.line_span in
          let size = Text.length text + 1 in
          let changes =
            change to_ to_ (Text.concat [ Text.line_break; text ])
            :: change neighbor.line_span.from from Text.empty :: changes
          in
          let candidates =
            List.fold_left
              (fun acc { anchor; head; _ } -> directional_range (anchor - size) (head - size) :: acc)
              candidates block.ranges
          in
          (changes, candidates)
      | Forward | Backward -> (changes, candidates)
    in
    match List.fold_left move ([], []) (selected_line_blocks doc ranges) with
    | [], _ -> None
    | changes, candidates ->
        Some { move_changes = List.rev changes; selection_candidates = List.rev candidates }
end
