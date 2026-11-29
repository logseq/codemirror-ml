(* Adapted from CodeMirror Search 6.7.3, src/goto-line.ts at d1153bef3f36,
   and CodeMirror View 6.44.2, src/dialog.ts at 139478818ccf.
   Copyright (C) 2018-2022 Marijn Haverbeke and others. MIT licensed. *)

open Codemirror_ml_state
module Editor_view = Codemirror_ml_view.Editor_view
module Keymap = Codemirror_ml_view.Keymap
module Panel_ui = Codemirror_ml_view.Panel_ui

type sign = Absolute | Forward | Backward

type address = {
  sign : sign;
  line : float option;
  column : float;
  percent : bool;
}

let parse value =
  let length = Utf16.length value in
  let at position ch =
    position < length && Utf16.get value position = Stdlib.Char.code ch
  in
  let rec digits position =
    if position = length then position
    else
      match Utf16.get value position with
      | code when code >= 0x30 && code <= 0x39 -> digits (position + 1)
      | _ -> position
  in
  let number first last =
    float_of_string (Utf16.to_utf8 (Utf16.sub value first (last - first)))
  in
  let sign, line_start =
    if at 0 '+' then (Forward, 1)
    else if at 0 '-' then (Backward, 1)
    else (Absolute, 0)
  in
  let line_end = digits line_start in
  let has_column = at line_end ':' in
  let column_start = if has_column then line_end + 1 else line_end in
  let column_end = if has_column then digits column_start else line_end in
  let percent = at column_end '%' in
  let stop = if percent then column_end + 1 else column_end in
  if stop <> length || (has_column && column_end = column_start) then None
  else
    let line =
      if line_end = line_start then None else Some (number line_start line_end)
    in
    let column = if has_column then number column_start column_end else 0. in
    Some { sign; line; column; percent }

let round value =
  let lower = floor value in
  if value -. lower >= 0.5 then lower +. 1. else lower

let position doc start_line { sign; line; column; percent } =
  let line_count = float_of_int (Text.lines doc) in
  let start_line = float_of_int start_line in
  let line =
    match (line, percent, sign) with
    | None, _, _ -> start_line
    | Some line, true, Absolute -> round (line_count *. (line /. 100.))
    | Some line, true, Forward ->
        round (line_count *. ((line /. 100.) +. (start_line /. line_count)))
    | Some line, true, Backward ->
        round (line_count *. ((-. (line /. 100.)) +. (start_line /. line_count)))
    | Some line, false, Absolute -> line
    | Some line, false, Forward -> line +. start_line
    | Some line, false, Backward -> -.line +. start_line
  in
  let bounds = Text.line_bounds doc (int_of_float (max 1. (min line_count line))) in
  let width = float_of_int (bounds.to_ - bounds.from) in
  bounds.from + int_of_float (min column width)

let panel_id = "cm-goto-line"
let line_field = "line"
let submit_button = "go"
let close_button = "close"
let field_focus : Panel_ui.focus = { field = line_field; select = true }

type dialog = {
  id : unit ref;
  doc : Text.t;
  start_line : int;
  label : string;
  submit_label : string;
  close_label : string;
  mutable value : Utf16.t;
  mutable done_ : bool;
}

type change = Open of dialog | Close of unit ref

let change = State_effect.define ()

let dispatch ?selection view effects =
  ignore (Editor_view.dispatch_specs view [ Transaction.spec ?selection ~effects () ])

let finish ~is_current view dialog ~read =
  if Editor_view.panel_has_focus view panel_id then Editor_view.focus view;
  if not dialog.done_ then (
    dialog.done_ <- true;
    let close = State_effect.of_ change (Close dialog.id) in
    Editor_view.defer view (fun () ->
        (* showDialog queues its automatic close before the caller's Promise
           reaction. The caller still includes the close in its transaction. *)
        Editor_view.defer view (fun () ->
            if is_current view then dispatch view [ close ]);
        Editor_view.defer view (fun () ->
            match Option.bind (read ()) parse with
            | None -> dispatch view [ close ]
            | Some address ->
                let pos = position dialog.doc dialog.start_line address in
                let scroll = Editor_view.scroll_into_view ~y:Center (Selection_range.cursor pos) in
                dispatch ~selection:(Editor_selection.single pos) view [ close; scroll ])))

let panel ~is_current dialog view : Panel_ui.t =
  let on_event event =
    if not (is_current view) then false
    else
      let done_ read =
        finish ~is_current view dialog ~read;
        true
      in
      let cancel () = None and submit () = Some dialog.value in
      match event with
      | Panel_ui.Text_changed (name, value) when name = line_field ->
          dialog.value <- value;
          true
      | Click name when name = close_button -> done_ cancel
      | Submit -> done_ submit
      | Form_submit read -> done_ (fun () -> read line_field)
      | Key (field, event) when field <> Some close_button -> (
          match Keymap.key_name event.key with
          | "Escape" -> done_ cancel
          | "Enter" -> done_ submit
          | _ -> false)
      | _ -> false
  in
  {
    id = panel_id;
    class_name = "cm-goto-line cm-dialog";
    top = false;
    position = 0;
    scope = None;
    controls =
      [
        Label { field = line_field; label = dialog.label ^ ": " };
        Text { name = line_field; value = dialog.value; label = dialog.label; main = true };
        Submit_button { name = submit_button; label = dialog.submit_label };
        Icon_button { name = close_button; glyph = "×"; label = dialog.close_label };
      ];
    on_event;
  }

let dialog_field =
  let update dialog transaction =
    List.fold_left
      (fun current state_effect ->
        match State_effect.get change state_effect with
        | Some (Open dialog) -> Some dialog
        | Some (Close id) -> (
            match current with
            | Some dialog when dialog.id == id -> None
            | _ -> current)
        | None -> current)
      dialog (Transaction.effects transaction)
  in
  let provide field =
    let panels state =
      match Editor_state.field state field with
      | None -> []
      | Some dialog ->
          let is_current view =
            match Editor_state.field_opt (Editor_view.state view) field with
            | Some (Some current) -> current == dialog
            | _ -> false
          in
          [ (fun view -> Some (panel ~is_current dialog view)) ]
    in
    Extension.group
      [
        Facet.compute_n Editor_view.panels [ State_field.dependency field ] panels;
        Facet.of_ Editor_view.panel_mount_focus (panel_id, field_focus);
      ]
  in
  State_field.define ~create:(fun _ -> None) ~update ~provide ()

let make_dialog ~label ~submit_label state =
  let doc = Editor_state.doc state in
  let head = Selection_range.head (Editor_selection.main (Editor_state.selection state)) in
  let start_line = (Text.line_bounds_at doc head).number in
  {
    id = ref ();
    doc;
    start_line;
    label;
    submit_label;
    close_label = Editor_state.phrase state "close";
    value = Utf16.of_utf8 (string_of_int start_line);
    done_ = false;
  }

let goto_line view =
  let state = Editor_view.state view in
  match Editor_state.field_opt state dialog_field with
  | Some (Some _) ->
      Editor_view.focus_panel view panel_id field_focus;
      true
  | previous ->
      let label = Editor_state.phrase state "Go to line" in
      let go = Editor_state.phrase state "go" in
      let submit_label = if go = "" then "OK" else go in
      let create = make_dialog ~label ~submit_label in
      let open_effect =
        if Option.is_some previous then State_effect.of_ change (Open (create state))
        else
          State_effect.of_ State_effect.append_config
            (State_field.init dialog_field (fun state -> Some (create state)))
      in
      dispatch view [ open_effect ];
      true
