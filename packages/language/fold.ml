(* Adapted from CodeMirror Language 6.13.1 (src/fold.ts), MIT licensed.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. *)

open Codemirror_ml_state
open Lezer_common

type range = Range.t = { from : int; to_ : int }
type service = Editor_state.t -> int -> int -> range option
type node_folder = Syntax_node.t -> Editor_state.t -> range option

let fold_service : (service, service list) Facet.t = Facet.define_list ()

let fold_node_prop : (Node_prop.type_scope, node_folder) Node_prop.t =
  Node_prop.create ()

let fold_inside node =
  match (Syntax_node.first_child node, Syntax_node.last_child node) with
  | Some first, Some last when Syntax_node.to_ first < Syntax_node.from last ->
      let to_ =
        if Node_type.is_error (Syntax_node.node_type last) then
          Syntax_node.to_ node
        else Syntax_node.from last
      in
      Some { from = Syntax_node.to_ first; to_ }
  | _ -> None

let is_unfinished node =
  match Syntax_node.last_child node with
  | Some last ->
      Syntax_node.to_ last = Syntax_node.to_ node
      && Node_type.is_error (Syntax_node.node_type last)
  | None -> false

let syntax_folding state tree ~line_start ~line_end =
  let length = Tree.length tree in
  if length < line_end then None
  else
    let complete = length = Text.length (Editor_state.doc state) in
    let rec scan found = function
      | None -> found
      | Some { Tree.node; next } ->
          let from = Syntax_node.from node and to_ = Syntax_node.to_ node in
          if to_ <= line_end || from > line_end then scan found (next ())
          else if Option.is_some found && from < line_start then found
          else
            let found =
              match
                Node_type.prop (Syntax_node.node_type node) fold_node_prop
              with
              | Some fold
                when to_ < length - 50 || complete || not (is_unfinished node)
                -> (
                  match fold node state with
                  | Some { from; to_ } as candidate
                    when from >= line_start && from <= line_end
                         && to_ > line_end ->
                      candidate
                  | _ -> found)
              | _ -> found
            in
            scan found (next ())
    in
    scan None (Some (Tree.resolve_stack ~side:Tree.Right tree line_end))

let foldable ?tree state ~line_start ~line_end =
  match
    List.find_map
      (fun service -> service state line_start line_end)
      (Editor_state.facet state fold_service)
  with
  | Some _ as result -> result
  | None ->
      let tree =
        match tree with Some tree -> tree | None -> Language.syntax_tree state
      in
      syntax_folding state tree ~line_start ~line_end

let map_range range changes =
  let from = Change_desc.map_pos changes ~assoc:1 range.from in
  let to_ = Change_desc.map_pos changes ~assoc:(-1) range.to_ in
  if from < to_ then Some { from; to_ } else None

let fold_effect = State_effect.define ~map:map_range ()
let unfold_effect = State_effect.define ~map:map_range ()

(* The endpoint ordering of an inline, non-inclusive replacement. *)
let range_value =
  Range_value.create ~start_side:500_000_001 ~end_side:(-599_999_999)
    ~point:true ()

let stored_range { from; to_ } =
  if from >= to_ then invalid_arg "Invalid range for replacement decoration";
  Codemirror_ml_state.Range.create ~from ~to_ range_value

let exists_between folded ~from ~to_ predicate =
  let found = ref false in
  Range_set.between folded ~from ~to_ (fun a b _ ->
      found := predicate a b;
      not !found);
  !found

let clear_touched_folds folded ~from ~to_ =
  let touches a b = a < to_ && b > from in
  if exists_between folded ~from ~to_ touches then
    Range_set.update ~filter_from:from ~filter_to:to_
      ~filter:(fun a b _ -> not (touches a b))
      folded
  else folded

let update_folded folded tr =
  let changes = Change_set.desc (Transaction.changes tr) in
  let folded =
    if Transaction.is_user_event tr "delete" && not (Range_set.is_empty folded)
    then (
      let remaining = ref folded in
      Change_desc.iter_changed_ranges changes (fun from to_ _ _ ->
          remaining := clear_touched_folds !remaining ~from ~to_);
      !remaining)
    else folded
  in
  let folded = Range_set.map folded changes in
  let folded, pending =
    List.fold_left
      (fun ((folded, pending) as acc) state_effect ->
        match State_effect.get fold_effect state_effect with
        | Some ({ from; to_ } as range) ->
            if
              exists_between folded ~from ~to_:from (fun a b ->
                  a = from && b = to_)
            then acc
            else (folded, range :: pending)
        | None -> (
            match State_effect.get unfold_effect state_effect with
            | Some { from; to_ } ->
                let folded =
                  Range_set.update ~filter_from:from ~filter_to:to_
                    ~filter:(fun a b _ -> a <> from || b <> to_)
                    folded
                in
                (folded, pending)
            | None -> acc))
      (folded, []) (Transaction.effects tr)
  in
  let folded =
    Range_set.update ~add:(List.rev_map stored_range pending) folded
  in
  match Transaction.selection tr with
  | None -> folded
  | Some selection ->
      let head = Selection_range.head (Selection.main selection) in
      clear_touched_folds folded ~from:head ~to_:head

let to_json folded state =
  let positions = ref [] in
  Range_set.between folded ~from:0
    ~to_:(Text.length (Editor_state.doc state))
    (fun from to_ _ ->
      positions := Json.Int to_ :: Json.Int from :: !positions;
      true);
  Json.Array (List.rev !positions)

let invalid_json () = invalid_arg "Invalid JSON for fold state"

let json_position = function
  | Json.Int pos -> pos
  | Json.Float value when Float.is_finite value ->
      let pos = int_of_float value in
      if float_of_int pos = value then pos else invalid_json ()
  | _ -> invalid_json ()

let from_json json _state =
  let rec decode ranges = function
    | [] -> Range_set.of_ranges ~sort:true (List.rev ranges)
    | from :: to_ :: rest ->
        let from = json_position from and to_ = json_position to_ in
        decode (stored_range { from; to_ } :: ranges) rest
    | _ -> invalid_json ()
  in
  match json with
  | Json.Array positions -> decode [] positions
  | _ -> invalid_json ()

let fold_state =
  State_field.define
    ~create:(fun _ -> Range_set.empty)
    ~update:update_folded ~to_json ~from_json ()

let folded_ranges state =
  Option.value ~default:Range_set.empty
    (Editor_state.field_opt state fold_state)
