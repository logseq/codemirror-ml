(* Based on @codemirror/view src/theme.ts at
   139478818ccfd18b2625d3b6a7e5449087065225.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT license. *)

type target =
  | Editor
  | Content
  | Cursor
  | Drop_cursor
  | Focused_scroller_selection_background
  | Selection_background
  | Content_native_selection
  | Panels
  | Top_panels
  | Bottom_panels
  | Search_match
  | Selected_search_match
  | Active_line
  | Selection_match
  | Focused_matching_bracket
  | Focused_nonmatching_bracket
  | Gutters
  | Active_line_gutter
  | Fold_placeholder
  | Tooltip
  | Tooltip_arrow_before
  | Tooltip_arrow_after
  | Autocomplete_selected_option

type rule = {
  targets : target list;
  declarations : Codemirror_ml_style_mod.Style_spec.t;
}

type kind = Light | Dark
type t = { kind : kind; rules : rule list }

let effective_kind themes =
  if List.exists (fun theme -> theme.kind = Dark) themes then Dark else Light
