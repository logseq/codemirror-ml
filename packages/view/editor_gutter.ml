(* Based on CodeMirror View's gutter.ts. Copyright (C) Marijn Haverbeke
   and contributors, MIT license. *)

module State = Codemirror_ml_state

type marker = { text : string; title : string }

type config = {
  class_name : string;
  marker : Editor_view.t -> Heightmap.block_info -> marker option;
  marker_change : Editor_view.update -> bool;
  spacer : (Editor_view.t -> marker) option;
  on_click : (Editor_view.t -> Heightmap.block_info -> bool) option;
}

type source = ..
type source += Line_numbers | Text of config

let sources = State.Facet.define_list ()
let active_line = State.Facet.define ~combine:(List.exists Fun.id) ()
let gutter config = State.Facet.of_ sources (Text config)
let numbers = State.Facet.of_ sources Line_numbers
let line_numbers () = numbers
let active = State.Facet.of_ active_line true
let highlight_active_line () = active

let line_number_config =
  let doc view = State.Editor_state.doc (Editor_view.state view) in
  {
    class_name = "cm-lineNumbers";
    marker =
      (fun view (block : Heightmap.block_info) ->
        let number = (State.Text.line_bounds_at (doc view) block.from).number in
        Some { text = string_of_int number; title = "" });
    marker_change = View_update.doc_changed;
    spacer =
      Some
        (fun view ->
          let last = State.Text.lines (doc view) in
          { text = string_of_int (Gutter.max_line_number last); title = "" });
    on_click = None;
  }
