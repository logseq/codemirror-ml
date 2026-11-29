(* Ported from the logical portions of CodeMirror view 6.44.2, src/cursor.ts
   (MIT, Marijn Haverbeke and contributors). *)

module State = Codemirror_ml_state
module Text = State.Text
module Range = State.Selection_range
module Selection = State.Editor_selection

type line_order = Text.line -> Bidi.direction * Bidi.span array

let line_break = State.Utf16.of_code_units [| 0x0a |]

let move_by_char ?by ~doc ~line_order ~start ~forward () =
  let line = Text.line_at doc (Range.head start) in
  let direction, spans = line_order line in
  let step = if forward then 1 else -1 in
  let last_line = if forward then Text.lines doc else 1 in
  let rec consume (line : Text.line) spans current check =
    match Bidi.move_visually line spans direction ~start:current ~forward with
    | Some (next, char) -> accept line spans current check next char
    | None when line.number = last_line -> current
    | None ->
        let next_line = Text.line doc (line.number + step) in
        let _, next_spans = line_order next_line in
        let next =
          if forward then Range.cursor ~assoc:(-1) next_line.from
          else Range.cursor ~assoc:1 next_line.to_
        in
        accept next_line next_spans current check next line_break
  and accept line spans current check next char =
    match check with
    | Some accepts ->
        if accepts char then consume line spans next check else current
    | None -> (
        match by with
        | Some by -> consume line spans next (Some (by char))
        | None -> next)
  in
  consume line spans start None

let move_by_group ~categorize ~doc ~line_order ~start ~forward =
  let by initial =
    let category = ref (categorize initial) in
    fun next ->
      let next = categorize next in
      if !category = State.Char_category.Space then category := next;
      !category = next
  in
  move_by_char ~by ~doc ~line_order ~start ~forward ()

let line_boundary ~from ~to_ ~forward =
  if forward then Range.cursor ~assoc:1 to_ else Range.cursor ~assoc:(-1) from

type atomic_ranges = Atomic_ranges : 'a State.Range_set.t -> atomic_ranges
type bias = Toward_start | Nearest | Toward_end

let skip_atomic_ranges atoms ~pos ~bias =
  let rec skip pos =
    let current = ref pos and moved = ref Nearest in
    List.iter
      (fun (Atomic_ranges set) ->
        State.Range_set.between set ~from:(!current - 1) ~to_:(!current + 1)
          (fun from to_ _ ->
            (if from < !current && !current < to_ then
               let toward_start =
                 match if !moved = Nearest then bias else !moved with
                 | Toward_start -> true
                 | Toward_end -> false
                 | Nearest -> !current - from < to_ - !current
               in
               if toward_start then (
                 current := from;
                 moved := Toward_start)
               else (
                 current := to_;
                 moved := Toward_end));
            true))
      atoms;
    if !moved = Nearest then !current else skip !current
  in
  match atoms with [] -> pos | _ -> skip pos

let skip_atoms_for_selection atoms selection =
  let rec update ranges =
    match ranges with
    | [] -> ranges
    | range :: rest ->
        let from = Range.from range and to_ = Range.to_ range in
        let new_range =
          if from = to_ then
            let pos = skip_atomic_ranges atoms ~pos:from ~bias:Nearest in
            if pos = from then range else Range.cursor ~assoc:(-1) pos
          else
            let new_from =
              skip_atomic_ranges atoms ~pos:from ~bias:Toward_start
            in
            let new_to = skip_atomic_ranges atoms ~pos:to_ ~bias:Toward_end in
            if new_from = from && new_to = to_ then range
            else if Range.is_undirectional range then
              Range.undirectional ~from to_
            else if from = Range.anchor range then
              Range.range ~anchor:new_from new_to
            else Range.range ~anchor:new_to new_from
        in
        let new_rest = update rest in
        if range == new_range && rest == new_rest then ranges
        else new_range :: new_rest
  in
  if atoms = [] then selection
  else
    let ranges = Selection.ranges selection in
    let new_ranges = update ranges in
    if ranges == new_ranges then selection
    else
      Selection.create ~main_index:(Selection.main_index selection) new_ranges

let skip_atoms atoms ~old_pos range =
  let from = Range.from range in
  let bias = if Range.head old_pos > from then Toward_start else Toward_end in
  let pos = skip_atomic_ranges atoms ~pos:from ~bias in
  if pos = from then range
  else Range.cursor ~assoc:(if pos < from then 1 else -1) pos
