(* Adapted from @codemirror/merge src/merge.ts at d206cc871bf9f.
   Copyright (C) 2018-2022 by Marijn Haverbeke and others (MIT). *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
open State

type side = A | B

type config = {
  side : side;
  sibling : (unit -> View.Editor_view.t) option;
  highlight_changes : bool;
  mark_gutter : bool;
  override_chunk :
    (Editor_state.t ->
    Chunk.t ->
    (View.Decoration.range list * unit View.Gutter.marker Range.t list) option)
    option;
}

let same_optional same a b =
  match (a, b) with
  | None, None -> true
  | Some a, Some b -> same a b
  | _ -> false

let config =
  Facet.define
    ~combine:(function first :: _ -> Some first | [] -> None)
    ~compare:(same_optional ( == )) ()

let set_chunks = State_effect.define ()
let compute_chunks = Facet.define_list ()

let chunks =
  State_field.define
    ~create:(fun _ -> None)
    ~update:(fun previous tr ->
      let current =
        List.fold_left
          (fun current value ->
            match State_effect.get set_chunks value with
            | Some _ as set -> set
            | None -> current)
          previous (Transaction.effects tr)
      in
      match current with
      | None -> None
      | Some values ->
          let providers =
            Editor_state.facet (Transaction.state tr) compute_chunks
          in
          let computed =
            List.fold_left (fun values run -> run values tr) values providers
          in
          if computed == values then current else Some computed)
    ~compare:(same_optional ( == )) ()

let default_diff_config = Diff.config ~scan_limit:500 ()

let bounds side (chunk : Chunk.t) =
  match side with
  | A -> (chunk.from_a, chunk.to_a)
  | B -> (chunk.from_b, chunk.to_b)

let get_chunks state =
  Option.map
    (fun values ->
      ( values,
        Option.map (fun config -> config.side) (Editor_state.facet state config)
      ))
    (Option.join (Editor_state.field_opt state chunks))

let merge_view_siblings view =
  match Editor_state.facet (View.Editor_view.state view) config with
  | Some { side; sibling = Some sibling; _ } -> (
      match sibling () with
      | other -> Some (if side = A then (view, other) else (other, view))
      | exception Not_found -> None)
  | _ -> None

let move_by_chunk ~forward state ~dispatch =
  match get_chunks state with
  | Some ((first :: _ as values), Some side) -> (
      let head =
        Selection_range.head
          (Editor_selection.main (Editor_state.selection state))
      in
      let rec seek before previous = function
        | chunk :: rest when fst (bounds side chunk) <= head ->
            seek previous (Some chunk) rest
        | after -> (before, previous, after)
      in
      let before, previous, after = seek None None values in
      let last () = List.fold_left (fun _ chunk -> chunk) first values in
      let first_after = function first :: _ -> first | [] -> first in
      let prev_or_last = function
        | Some previous -> previous
        | None -> last ()
      in
      let choice =
        match previous with
        | Some chunk when snd (bounds side chunk) >= head -> (
            match values with
            | [ _ ] -> None
            | _ ->
                Some
                  (if forward then first_after after else prev_or_last before))
        | _ ->
            Some (if forward then first_after after else prev_or_last previous)
      in
      match choice with
      | None -> false
      | Some chunk ->
          let from, to_ = bounds side chunk in
          let scroll =
            View.Editor_view.scroll_into_view
              (Selection_range.range ~anchor:to_ from)
          in
          dispatch
            (Editor_state.update state
               [
                 Transaction.spec
                   ~selection:(Editor_selection.single from)
                   ~effects:[ scroll ] ~user_event:"select.byChunk" ();
               ]);
          true)
  | _ -> false

let go_to_next_chunk = move_by_chunk ~forward:true
let go_to_previous_chunk = move_by_chunk ~forward:false
