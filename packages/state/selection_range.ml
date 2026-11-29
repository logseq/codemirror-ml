(* Ported from CodeMirror's state/src/selection.ts (MIT, Marijn Haverbeke and contributors). *)

type direction = Forward | Backward | Undirectional

type t = {
  from : int;
  to_ : int;
  direction : direction;
  assoc : int;
  bidi_level : int option;
  goal_column_px : float option;
}

let from range = range.from
let to_ range = range.to_
let anchor range = if range.direction = Backward then range.to_ else range.from
let head range = if range.direction = Backward then range.from else range.to_
let is_empty range = range.from = range.to_
let assoc range = range.assoc
let is_undirectional range = range.direction = Undirectional
let bidi_level range = range.bidi_level
let goal_column_px range = range.goal_column_px
let goal_column range = Option.map int_of_float range.goal_column_px

let resolve_goal goal_column = function
  | Some _ as goal -> goal
  | None -> Option.map float_of_int goal_column

let normalize_assoc side = if side < 0 then -1 else if side > 0 then 1 else 0
let bidi_level_for_create = Option.map (min 6)

let cursor ?(assoc = 0) ?bidi_level ?goal_column ?goal_column_px pos =
  {
    from = pos;
    to_ = pos;
    direction = Forward;
    assoc = normalize_assoc assoc;
    bidi_level = bidi_level_for_create bidi_level;
    goal_column_px = resolve_goal goal_column goal_column_px;
  }

let range ?goal_column ?goal_column_px ?bidi_level ?(assoc = 0) ~anchor head =
  let direction = if head < anchor then Backward else Forward in
  let assoc =
    if assoc <> 0 || anchor = head then normalize_assoc assoc
    else if direction = Backward then 1
    else -1
  in
  {
    from = min anchor head;
    to_ = max anchor head;
    direction;
    assoc;
    bidi_level = bidi_level_for_create bidi_level;
    goal_column_px = resolve_goal goal_column goal_column_px;
  }

let undirectional ~from to_ =
  {
    from;
    to_;
    direction = Undirectional;
    assoc = 0;
    bidi_level = Some 0;
    goal_column_px = None;
  }

let map range ?(assoc = -1) changes =
  let from, to_ =
    if is_empty range then
      let pos = Change_desc.map_pos changes ~assoc range.from in
      (pos, pos)
    else
      (Change_desc.map_pos changes ~assoc:1 range.from, Change_desc.map_pos changes ~assoc:(-1) range.to_)
  in
  if from = range.from && to_ = range.to_ then range else { range with from; to_ }

let extend selection ?(assoc = 0) ?to_ from =
  let to_ = Option.value to_ ~default:from in
  let anchor = anchor selection in
  if from <= anchor && to_ >= anchor then range ~assoc ~anchor:from to_
  else
    let head = if abs (from - anchor) > abs (to_ - anchor) then from else to_ in
    range ~assoc ~anchor head

let equal left right ?(include_assoc = false) () =
  anchor left = anchor right
  && head left = head right
  && left.goal_column_px = right.goal_column_px
  && ((not include_assoc) || (not (is_empty left)) || left.assoc = right.assoc)

let to_json selection =
  Json.Object [ ("anchor", Int (anchor selection)); ("head", Int (head selection)) ]

let of_json json =
  let invalid () = invalid_arg "Invalid JSON representation for SelectionRange" in
  match json with
  | Json.Object fields -> (
      match (List.assoc_opt "anchor" fields, List.assoc_opt "head" fields) with
      | Some (Json.Int anchor), Some (Json.Int head) -> range ~anchor head
      | _ -> invalid ())
  | _ -> invalid ()
