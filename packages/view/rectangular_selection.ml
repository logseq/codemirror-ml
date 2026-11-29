(* Ported from CodeMirror View 6.44.2 (139478818ccfd18b2625d3b6a7e5449087065225)
   and the column helpers of CodeMirror State 6.7.6.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

type utf16_pos = int
type utf16_offset = int
type line_number = int

type line = {
  number : line_number;
  from : utf16_pos;
  length : int;
  code_unit_at : utf16_offset -> int;
  next_cluster_break : utf16_offset -> utf16_offset;
}

type document = {
  line_at : utf16_pos -> line;
  line : line_number -> line;
  tab_size : int;
}

type pointer = { x : float; y : float }

type geometry = {
  position_at : pointer -> utf16_pos option;
  viewport_start_x : unit -> float option;
  default_character_width : float;
}

type point = { line_number : line_number; offset : utf16_offset; column : float }
type raw_range = { anchor : utf16_pos; head : utf16_pos }

let max_offset = 2000
let after_tab tab_size column = column + (tab_size - (column mod tab_size))

let count_column line tab_size to_offset =
  let rec count offset column =
    if offset >= to_offset || offset >= line.length then column
    else if line.code_unit_at offset = 9 then
      count (offset + 1) (after_tab tab_size column)
    else
      count (line.next_cluster_break offset) (column + 1)
  in
  count 0 0

let find_column line tab_size target =
  let rec find offset column =
    if float_of_int column >= target then Some offset
    else if offset = line.length then None
    else
      let next_column =
        if line.code_unit_at offset = 9 then after_tab tab_size column else column + 1
      in
      find (line.next_cluster_break offset) next_column
  in
  find 0 0

let absolute_column geometry x =
  match geometry.viewport_start_x () with
  | None -> -1.
  | Some left ->
      let distance = abs_float ((left -. x) /. geometry.default_character_width) in
      let lower = floor distance in
      if distance -. lower >= 0.5 then lower +. 1. else lower

let point_at document geometry pointer =
  Option.map
    (fun pos ->
      let line = document.line_at pos in
      let offset = pos - line.from in
      let column =
        if offset > max_offset then -1.
        else if offset = line.length then absolute_column geometry pointer.x
        else float_of_int (count_column line document.tab_size offset)
      in
      { line_number = line.number; offset; column })
    (geometry.position_at pointer)

let rectangle_for document a b =
  let first = min a.line_number b.line_number and last = max a.line_number b.line_number in
  let range_for_line =
    if a.offset > max_offset || b.offset > max_offset || a.column < 0. || b.column < 0. then
      let start_off = min a.offset b.offset and end_off = max a.offset b.offset in
      fun line ->
        (* Preserve the upstream row predicate and its EOL-relative head. *)
        if line.length <= end_off then
          Some { anchor = line.from + start_off; head = line.from + line.length + end_off }
        else None
    else
      let start_col = Float.min a.column b.column and end_col = Float.max a.column b.column in
      fun line ->
        match find_column line document.tab_size start_col with
        | None ->
            let eol = line.from + line.length in
            Some { anchor = eol; head = eol }
        | Some start ->
            let stop = Option.value (find_column line document.tab_size end_col) ~default:line.length in
            Some { anchor = line.from + start; head = line.from + stop }
  in
  let rec collect number ranges =
    if number > last then List.rev ranges
    else
      let ranges =
        match range_for_line (document.line number) with
        | None -> ranges
        | Some range -> range :: ranges
      in
      collect (number + 1) ranges
  in
  collect first []

type modifier = Alt | Control | Shift | Meta
type modifiers = { alt : bool; control : bool; shift : bool; meta : bool }
type mouse_down = { pointer : pointer; button : int; modifiers : modifiers }

type platform = Mac | Other

let default_click_adds_range platform modifiers =
  match platform with Mac -> modifiers.meta | Other -> modifiers.control

type 'selection drag = { start : point; saved : 'selection }

let default_event_filter event = event.modifiers.alt && event.button = 0

let begin_drag ?(event_filter = default_event_filter) ~document ~geometry ~selection event =
  if event_filter event then
    Option.map (fun start -> { start; saved = selection }) (point_at document geometry event.pointer)
  else None

type ('selection, 'change) change_mapping = {
  map_pos_before : 'change -> utf16_pos -> utf16_pos;
  map_selection : 'change -> 'selection -> 'selection;
}

let rebase_drag ~before ~after ~mapping ~change drag =
  let old_line = before.line drag.start.line_number in
  let new_line = after.line_at (mapping.map_pos_before change old_line.from) in
  let start =
    { drag.start with line_number = new_line.number; offset = min drag.start.offset new_line.length }
  in
  { start; saved = mapping.map_selection change drag.saved }

let drag_selection ~document ~geometry ~create_selection ~multiple drag pointer =
  match point_at document geometry pointer with
  | None -> drag.saved
  | Some current ->
      match rectangle_for document drag.start current with
      | [] -> drag.saved
      | ranges -> create_selection ranges ~append:(if multiple then Some drag.saved else None)

type key_event = { key_code : int; held : modifiers }
type crosshair_event = Key_down of key_event | Key_up of key_event | Mouse_move of modifiers
type crosshair = { key : modifier; is_down : bool }

let crosshair ?(key = Alt) () = { key; is_down = false }
let crosshair_is_down crosshair = crosshair.is_down

let modifier_is_held key held =
  match key with
  | Alt -> held.alt
  | Control -> held.control
  | Shift -> held.shift
  | Meta -> held.meta

let key_code = function Alt -> 18 | Control -> 17 | Shift -> 16 | Meta -> 91

let update_crosshair crosshair event =
  let is_held = modifier_is_held crosshair.key in
  let matches_key event = event.key_code = key_code crosshair.key in
  let is_down =
    match event with
    | Key_down event -> matches_key event || is_held event.held
    | Key_up event -> not (matches_key event) && is_held event.held && crosshair.is_down
    | Mouse_move held -> is_held held
  in
  if is_down = crosshair.is_down then None else Some { crosshair with is_down }
