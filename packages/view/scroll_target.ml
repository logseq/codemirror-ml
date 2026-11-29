(* Based on CodeMirror View's extension.ts and editorview.ts, MIT licensed. *)
open Codemirror_ml_state

type strategy = Nearest | Start | End | Center

type t = {
  range : Selection_range.t;
  y : strategy;
  x : strategy;
  y_margin : float;
  x_margin : float;
  is_snapshot : bool;
}

let make ?(y = Nearest) ?(x = Nearest) ?(y_margin = 5.) ?(x_margin = 5.) range =
  { range; y; x; y_margin; x_margin; is_snapshot = false }

let map target changes =
  if Change_desc.is_empty changes then target
  else { target with range = Selection_range.map target.range changes }

let clip target state =
  let length = Text.length (Editor_state.doc state) in
  if Selection_range.to_ target.range <= length then target
  else { target with range = Selection_range.cursor length }

let of_selection ?y_margin ?x_margin range =
  let range =
    if Selection_range.is_empty range then range
    else
      let head = Selection_range.head range in
      let assoc = if head > Selection_range.anchor range then -1 else 1 in
      Selection_range.cursor ~assoc head
  in
  make ?y_margin ?x_margin range

let effect_key =
  State_effect.define ~map:(fun target changes -> Some (map target changes)) ()

let scroll_into_view ?y ?x ?y_margin ?x_margin range =
  State_effect.of_ effect_key (make ?y ?x ?y_margin ?x_margin range)

let snapshot ~anchor ~line_top ~scroll_top ~scroll_left =
  State_effect.of_ effect_key
    {
      range = Selection_range.cursor anchor;
      y = Start;
      x = Start;
      y_margin = line_top -. scroll_top;
      x_margin = scroll_left;
      is_snapshot = true;
    }
