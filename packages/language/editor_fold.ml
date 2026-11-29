(* Adapted from CodeMirror Language 6.13.1 (src/fold.ts), MIT licensed.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. *)

open Codemirror_ml_state
module View = Codemirror_ml_view
module Editor = View.Editor_view
module Decoration = View.Decoration
module Heightmap = View.Heightmap
module Keymap = View.Keymap

module Placeholder =
  Decoration.Widget.Make
    (struct
      type t = string * string

      let equal = ( = )
    end)
    ()

let fold_style =
  let rule selector declarations =
    ( selector,
      Some
        (List.map
           (fun (name, value) -> (name, Style_mod.Value value))
           declarations) )
  in
  Editor.base_theme
    [
      rule ".cm-foldPlaceholder"
        [
          ("background-color", "#eee");
          ("border", "1px solid #ddd");
          ("color", "#888");
          ("border-radius", ".2em");
          ("margin", "0 1px");
          ("padding", "0 1px");
          ("cursor", "pointer");
        ];
      rule ".cm-foldGutter span" [ ("padding", "0 1px"); ("cursor", "pointer") ];
    ]
  |> Result.get_ok

let decorations state =
  let folded = Fold.folded_ranges state in
  let set =
    if Range_set.is_empty folded then Decoration.none
    else
      let label = Editor_state.phrase state "folded code" in
      let title = Editor_state.phrase state "unfold" in
      let widget =
        Placeholder.create
          ~attributes:
            [
              ("class", "cm-foldPlaceholder");
              ("aria-label", label);
              ("title", title);
            ]
          ~text:(Utf16.of_utf8 "…") (label, title)
      in
      let replacement = Decoration.replace ~widget () in
      let ranges = ref [] in
      Range_set.between folded ~from:0 ~to_:(Range_set.length folded)
        (fun from to_ _ ->
          ranges := Decoration.range replacement ~from ~to_ :: !ranges;
          true);
      Decoration.set (List.rev !ranges)
  in
  Editor.Static set

let find_fold state from to_ =
  let found = ref None in
  Range_set.between (Fold.folded_ranges state) ~from ~to_ (fun from to_ _ ->
      if
        Option.fold ~none:true
          ~some:(fun range -> from < range.Fold.from)
          !found
      then found := Some { Fold.from; to_ };
      true);
  !found

let selected_lines view =
  Editor.state view |> Editor_state.selection |> Editor_selection.ranges
  |> List.fold_left
       (fun lines selection ->
         let head = Selection_range.head selection in
         if
           List.exists
             (fun (line : Heightmap.block_info) ->
               line.from <= head && head <= Heightmap.block_end line)
             lines
         then lines
         else Editor.line_block_at view head :: lines)
       []
  |> List.rev

let announce state ~fold (range : Fold.range) =
  let doc = Editor_state.doc state in
  let line pos = (Text.line_bounds_at doc pos).number in
  let phrase = Editor_state.phrase state in
  let message =
    Printf.sprintf "%s %d %s %d."
      (phrase (if fold then "Folded lines" else "Unfolded lines"))
      (line range.from) (phrase "to") (line range.to_)
  in
  State_effect.of_ Editor.announce (Utf16.of_utf8 message)

let dispatch view effects =
  ignore (Editor.dispatch_specs view [ Transaction.spec ~effects () ])

let placeholder_click view event =
  match View.View_event.get View.View_event.widget_click event with
  | Some { widget; from } when Option.is_some (Placeholder.content widget) ->
      let line = Editor.line_block_at view from in
      Option.iter
        (fun range ->
          dispatch view [ State_effect.of_ Fold.unfold_effect range ])
        (find_fold (Editor.state view) line.from (Heightmap.block_end line));
      true
  | _ -> false

let folding_enabled = Facet.define ~combine:(List.exists Fun.id) ()

let code_folding =
  Extension.group
    [
      State_field.extension Fold.fold_state;
      Facet.of_ folding_enabled true;
      Facet.compute Editor.decorations
        [
          State_field.dependency Fold.fold_state;
          Facet.dependency Editor_state.phrases;
        ]
        decorations;
      Editor.event_handlers [ ("click", placeholder_click) ];
      fold_style;
    ]

let enable_and_dispatch view effects =
  let effects =
    if Editor_state.facet (Editor.state view) folding_enabled then effects
    else effects @ [ State_effect.of_ State_effect.append_config code_folding ]
  in
  dispatch view effects

let foldable state (line : Heightmap.block_info) =
  Fold.foldable state ~line_start:line.from ~line_end:(Heightmap.block_end line)

let fold_code view =
  let state = Editor.state view in
  match List.find_map (foldable state) (selected_lines view) with
  | None -> false
  | Some range ->
      enable_and_dispatch view
        [
          State_effect.of_ Fold.fold_effect range;
          announce state ~fold:true range;
        ];
      true

let unfold_code view =
  let state = Editor.state view in
  if Range_set.is_empty (Fold.folded_ranges state) then false
  else
    let effects =
      List.concat_map
        (fun (line : Heightmap.block_info) ->
          match find_fold state line.from (Heightmap.block_end line) with
          | None -> []
          | Some range ->
              [
                State_effect.of_ Fold.unfold_effect range;
                announce state ~fold:false range;
              ])
        (selected_lines view)
    in
    if effects = [] then false
    else (
      dispatch view effects;
      true)

let fold_all view =
  let state = Editor.state view in
  let length = Text.length (Editor_state.doc state) in
  let rec collect effects pos =
    if pos >= length then List.rev effects
    else
      let line = Editor.line_block_at view pos in
      match foldable state line with
      | Some range ->
          let next = Editor.line_block_at view range.to_ in
          collect
            (State_effect.of_ Fold.fold_effect range :: effects)
            (Heightmap.block_end next + 1)
      | None -> collect effects (Heightmap.block_end line + 1)
  in
  let effects = collect [] 0 in
  if effects = [] then false
  else (
    enable_and_dispatch view effects;
    true)

let unfold_all view =
  let folded = Fold.folded_ranges (Editor.state view) in
  if Range_set.is_empty folded then false
  else
    let effects = ref [] in
    Range_set.between folded ~from:0 ~to_:(Range_set.length folded)
      (fun from to_ _ ->
        effects := State_effect.of_ Fold.unfold_effect { from; to_ } :: !effects;
        true);
    dispatch view (List.rev !effects);
    true

let fold_keymap =
  let shortcut name = Result.get_ok (Keymap.parse_shortcut name) in
  let binding ?mac key run =
    Editor.key_binding ~key:(shortcut key) ?mac:(Option.map shortcut mac) ~run
      ()
  in
  [
    binding ~mac:"Cmd-Alt-[" "Ctrl-Shift-[" fold_code;
    binding ~mac:"Cmd-Alt-]" "Ctrl-Shift-]" unfold_code;
    binding "Ctrl-Alt-[" fold_all;
    binding "Ctrl-Alt-]" unfold_all;
  ]

module Gutter = View.Editor_gutter

let fold_marker ~open_ state : Gutter.marker =
  {
    text = (if open_ then "⌄" else "›");
    title =
      Editor_state.phrase state (if open_ then "Fold line" else "Unfold line");
  }

let gutter_marker view (line : Heightmap.block_info) =
  let state = Editor.state view in
  if Option.is_some (find_fold state line.from (Heightmap.block_end line)) then
    Some (fold_marker ~open_:false state)
  else Option.map (fun _ -> fold_marker ~open_:true state) (foldable state line)

let gutter_click view (line : Heightmap.block_info) =
  let state = Editor.state view in
  let change =
    match find_fold state line.from (Heightmap.block_end line) with
    | Some range -> Some (State_effect.of_ Fold.unfold_effect range)
    | None ->
        Option.map (State_effect.of_ Fold.fold_effect) (foldable state line)
  in
  match change with
  | None -> false
  | Some change ->
      dispatch view [ change ];
      true

let gutter_change update =
  let module Update = View.View_update in
  let start = Update.start_state update and state = Update.state update in
  Update.doc_changed update
  || Update.viewport_changed update
  || Editor_state.facet start Language.language
     != Editor_state.facet state Language.language
  || Fold.folded_ranges start != Fold.folded_ranges state
  || Language.syntax_tree start != Language.syntax_tree state

let fold_gutter () =
  Extension.group
    [
      Gutter.gutter
        {
          class_name = "cm-foldGutter";
          marker = gutter_marker;
          marker_change = gutter_change;
          spacer =
            Some (fun view -> fold_marker ~open_:false (Editor.state view));
          on_click = Some gutter_click;
        };
      code_folding;
    ]
