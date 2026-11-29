(* Ported from CodeMirror's state/src/selection.ts (MIT, Marijn Haverbeke and contributors). *)

type t = { ranges : Selection_range.t list; main_index : int }

let ranges selection = selection.ranges
let main_index selection = selection.main_index
let main selection = List.nth selection.ranges selection.main_index

let overlaps next boundary =
  let from = Selection_range.from next in
  from < boundary || (from = boundary && Selection_range.is_empty next)

let normalize ranges main =
  let ranges =
    List.stable_sort
      (fun left right -> Int.compare (Selection_range.from left) (Selection_range.from right))
      ranges
  in
  let step (stack, found_main) next =
    (* Upstream uses indexOf on the original range identity after sorting. *)
    let main_range = not found_main && next == main in
    let stack =
      match stack with
      | (previous, previous_main) :: rest when overlaps next (Selection_range.to_ previous) ->
          let from = Selection_range.from previous in
          let to_ = max (Selection_range.to_ previous) (Selection_range.to_ next) in
          let merged =
            if Selection_range.anchor next > Selection_range.head next then
              Selection_range.range ~anchor:to_ from
            else Selection_range.range ~anchor:from to_
          in
          (merged, previous_main || main_range) :: rest
      | _ -> (next, main_range) :: stack
    in
    (stack, found_main || main_range)
  in
  let stack, _ = List.fold_left step ([], false) ranges in
  let ranges = List.rev stack in
  let main_index = Option.get (List.find_index snd ranges) in
  { ranges = List.map fst ranges; main_index }

let create ?(main_index = 0) ranges =
  if ranges = [] then invalid_arg "A selection needs at least one range";
  if main_index < 0 || main_index >= List.length ranges then
    invalid_arg "Main selection index is out of bounds";
  let rec sorted boundary = function
    | [] -> true
    | next :: rest -> not (overlaps next boundary) && sorted (Selection_range.to_ next) rest
  in
  if sorted 0 ranges then { ranges; main_index }
  else normalize ranges (List.nth ranges main_index)

let single ?head anchor =
  { ranges = [ Selection_range.range ~anchor (Option.value head ~default:anchor) ]; main_index = 0 }

let map selection ?(assoc = -1) changes =
  if Change_desc.is_empty changes then selection
  else create ~main_index:selection.main_index (List.map (fun r -> Selection_range.map r ~assoc changes) selection.ranges)

let equal left right ?(include_assoc = false) () =
  left.main_index = right.main_index
  && List.length left.ranges = List.length right.ranges
  && List.for_all2 (fun a b -> Selection_range.equal a b ~include_assoc ()) left.ranges right.ranges

let as_single selection =
  match selection.ranges with
  | [ _ ] -> selection
  | _ -> { ranges = [ main selection ]; main_index = 0 }

let add_range selection ?(main = true) range =
  let main_index = if main then 0 else selection.main_index + 1 in
  create ~main_index (range :: selection.ranges)

let replace_range selection ?which range =
  let which = Option.value which ~default:selection.main_index in
  if which < 0 || which >= List.length selection.ranges then
    invalid_arg "Selection range index is out of bounds";
  create ~main_index:selection.main_index
    (List.mapi (fun index current -> if index = which then range else current) selection.ranges)

let to_json selection =
  Json.Object
    [
      ("ranges", Array (List.map Selection_range.to_json selection.ranges));
      ("main", Int selection.main_index);
    ]

let of_json json =
  let invalid () = invalid_arg "Invalid JSON representation for EditorSelection" in
  match json with
  | Json.Object fields -> (
      match (List.assoc_opt "ranges" fields, List.assoc_opt "main" fields) with
      | Some (Json.Array ranges), Some (Json.Int main_index)
        when main_index >= 0 && main_index < List.length ranges ->
          { ranges = List.map Selection_range.of_json ranges; main_index }
      | _ -> invalid ())
  | _ -> invalid ()

let check selection ~doc_length =
  if List.exists (fun range -> Selection_range.to_ range > doc_length) selection.ranges then
    invalid_arg "Selection points outside of document"
