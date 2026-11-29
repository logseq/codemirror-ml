(* Ported from CodeMirror's state/src/selection.ts (MIT, Marijn Haverbeke and contributors). *)

type direction = Forward | Backward | Undirectional

type goal = Integer of int | Pixels of float

type t = {
  from : int;
  to_ : int;
  direction : direction;
  assoc : int;
  bidi_level : int option;
  goal : goal option;
}

let from range = range.from
let to_ range = range.to_
let anchor range = if range.direction = Backward then range.to_ else range.from
let head range = if range.direction = Backward then range.from else range.to_
let is_empty range = range.from = range.to_
let assoc range = range.assoc
let is_undirectional range = range.direction = Undirectional
let bidi_level range = range.bidi_level
let goal_column_px range =
  Option.map (function Integer column -> float_of_int column | Pixels x -> x)
    range.goal

let int_of_pixels x =
  let minimum = float_of_int min_int in
  if minimum <= x && x < -.minimum then Some (int_of_float x) else None

let goal_column range =
  Option.bind range.goal (function
    | Integer column -> Some column
    | Pixels x -> int_of_pixels x)

let resolve_goal goal_column = function
  | Some x -> Some (Pixels x)
  | None -> Option.map (fun column -> Integer column) goal_column

let copy_goal_column ~from range =
  if from.goal == range.goal then range else { range with goal = from.goal }

let normalize_assoc side = if side < 0 then -1 else if side > 0 then 1 else 0
let bidi_level_for_create = Option.map (min 6)

let cursor ?(assoc = 0) ?bidi_level ?goal_column ?goal_column_px pos =
  {
    from = pos;
    to_ = pos;
    direction = Forward;
    assoc = normalize_assoc assoc;
    bidi_level = bidi_level_for_create bidi_level;
    goal = resolve_goal goal_column goal_column_px;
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
    goal = resolve_goal goal_column goal_column_px;
  }

let undirectional ~from to_ =
  {
    from;
    to_;
    direction = Undirectional;
    assoc = 0;
    bidi_level = Some 0;
    goal = None;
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
  let equal_goal left right =
    match (left, right) with
    | Integer left, Integer right -> left = right
    | Pixels left, Pixels right -> left = right
    | Integer column, Pixels x | Pixels x, Integer column ->
        float_of_int column = x && int_of_pixels x = Some column
  in
  anchor left = anchor right
  && head left = head right
  && Option.equal equal_goal left.goal right.goal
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
