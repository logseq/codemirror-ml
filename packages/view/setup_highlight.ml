(* Adapted from CodeMirror view 6.44.2 src/active-line.ts, src/special-chars.ts,
   src/matchdecorator.ts and src/theme.ts at 139478818ccfd18b2625d3b6a7e5449087065225.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT license. *)

module State = Codemirror_ml_state
module Text = State.Text
module Utf16 = State.Utf16

let base_theme light dark class_name property =
  let rule mode value =
    (mode ^ " ." ^ class_name, Some [ (property, Style_mod.Value value) ])
  in
  match Editor_view.base_theme [ rule "&light" light; rule "&dark" dark ] with
  | Ok theme -> theme
  | Error _ -> invalid_arg ("Setup_highlight: invalid " ^ class_name ^ " theme")

module Active_line = struct
  let line = Decoration.line ~class_name:"cm-activeLine" ()

  let decorations view =
    let selection = State.Editor_state.selection (Editor_view.state view) in
    let rec collect last_start rev = function
      | [] -> Decoration.set (List.rev rev)
      | range :: rest ->
          let block =
            Editor_view.line_block_at view (State.Selection_range.head range)
          in
          if block.from <= last_start then collect last_start rev rest
          else
            let from = block.from in
            collect from (Decoration.range line ~from ~to_:from :: rev) rest
    in
    collect (-1) [] (State.Editor_selection.ranges selection)

  let plugin =
    let update current update =
      if View_update.doc_changed update || View_update.selection_set update then
        current := decorations (View_update.view update)
    in
    let spec = { View_plugin.default_spec with update } in
    Editor_view.Plugin.define ~spec ~decorations:( ! ) (fun view () ->
        ref (decorations view))

  let extension =
    State.Extension.group
      [
        Editor_view.Plugin.extension plugin;
        base_theme "#cceeff44" "#99eeff33" "cm-activeLine" "backgroundColor";
      ]
end

module Special_chars = struct
  let matches = function
    | 0x00ad | 0x061c | 0x200b | 0x200e | 0x200f | 0x2028 | 0x2029 | 0x202d
    | 0x202e | 0x2066 | 0x2067 | 0x2069 | 0xfeff | 0xfff9 | 0xfffa | 0xfffb
    | 0xfffc ->
        true
    | code ->
        code <= 0x0008
        || (code >= 0x000a && code <= 0x001f)
        || (code >= 0x007f && code <= 0x009f)

  let name = function
    | 0 -> "null"
    | 7 -> "bell"
    | 8 -> "backspace"
    | 10 -> "newline"
    | 11 -> "vertical tab"
    | 13 -> "carriage return"
    | 27 -> "escape"
    | 0x200b -> "zero width space"
    | 0x200e -> "left-to-right mark"
    | 0x200f -> "right-to-left mark"
    | 0x2028 -> "line separator"
    | 0x2029 -> "paragraph separator"
    | 0x202d -> "left-to-right override"
    | 0x202e -> "right-to-left override"
    | 0x2066 -> "left-to-right isolate"
    | 0x2067 -> "right-to-left isolate"
    | 0x2069 -> "pop directional isolate"
    | 0xfeff -> "zero width no-break space"
    | 0xfffc -> "object replacement"
    | code -> Printf.sprintf "0x%x" code

  let placeholder code =
    Utf16.from_code_point
      (if code >= 32 then 0x2022
       else if code = 10 then 0x2424
       else 0x2400 + code)

  type t = {
    cache : (int, Decoration.t) Hashtbl.t;
    mutable decorations : Decoration.set;
  }

  let decoration cache state code =
    match Hashtbl.find_opt cache code with
    | Some decoration -> decoration
    | None ->
        let description =
          State.Editor_state.phrase state "Control character" ^ " " ^ name code
        in
        let widget =
          Decoration.Widget.text_widget (placeholder code)
            ~attributes:
              [
                ("class", "cm-specialChar");
                ("title", description);
                ("aria-label", description);
              ]
        in
        let decoration = Decoration.replace ~widget () in
        Hashtbl.add cache code decoration;
        decoration

  let buffer = 1000

  let match_ranges doc view =
    let open View_host in
    let visible = Editor_view.visible_ranges view in
    match visible with
    | [ range ] when range = Editor_view.viewport view -> visible
    | _ ->
        let expand rev range =
          let first = Text.line_bounds_at doc range.from in
          let last = Text.line_bounds_at doc range.to_ in
          let from = max first.from (range.from - buffer) in
          let to_ = range.to_ + min buffer (last.to_ - range.to_) in
          match rev with
          | previous :: rest when previous.to_ >= from ->
              { previous with to_ } :: rest
          | _ -> { from; to_ } :: rev
        in
        List.rev (List.fold_left expand [] visible)

  let scan cache state doc rev ~from ~to_ =
    let cursor = Text.iter_range doc ~from ~to_ () in
    let rec read pos rev =
      let cursor = Text.Cursor.next cursor in
      if Text.Cursor.done_ cursor then rev
      else
        let chunk = Text.Cursor.value cursor in
        let length = Utf16.length chunk in
        let rec scan_chunk offset rev =
          if offset = length then rev
          else
            let code = Utf16.get chunk offset in
            let rev =
              if matches code then
                let from = pos + offset in
                Decoration.range
                  (decoration cache state code)
                  ~from ~to_:(from + 1)
                :: rev
              else rev
            in
            scan_chunk (offset + 1) rev
        in
        let rev =
          if Text.Cursor.line_break cursor then rev else scan_chunk 0 rev
        in
        read (pos + length) rev
    in
    read from rev

  let rebuild cache state doc ranges =
    List.fold_left
      (fun rev (range : View_host.range) ->
        scan cache state doc rev ~from:range.from ~to_:range.to_)
      [] ranges
    |> List.rev |> Decoration.set

  let create view () =
    let state = Editor_view.state view in
    let doc = State.Editor_state.doc state in
    let cache = Hashtbl.create 16 in
    { cache; decorations = rebuild cache state doc (match_ranges doc view) }

  let update current update =
    if View_update.viewport_moved update || View_update.doc_changed update then
      let view = View_update.view update in
      let state = View_update.state update in
      let doc = State.Editor_state.doc state in
      let ranges = match_ranges doc view in
      let next =
        if View_update.viewport_moved update then
          rebuild current.cache state doc ranges
        else
          let changes = View_update.changes update in
          let changed_from = ref max_int and changed_to = ref 0 in
          State.Change_set.iter_changed_ranges changes (fun _ _ from to_ ->
              if
                from < to_
                && List.exists
                     (fun (range : View_host.range) ->
                       from < range.to_ && to_ > range.from)
                     ranges
              then (
                changed_from := min !changed_from from;
                changed_to := max !changed_to to_));
          if !changed_from < !changed_to && !changed_to - !changed_from > buffer
          then rebuild current.cache state doc ranges
          else
            (* The default matches each consist of one UTF-16 code unit, so an
               edit cannot create a new match across either boundary. *)
            let mapped =
              Decoration.map current.decorations (State.Change_set.desc changes)
            in
            List.fold_left
              (fun decorations (range : View_host.range) ->
                let from = max !changed_from range.from in
                let to_ = min !changed_to range.to_ in
                if from >= to_ then decorations
                else
                  let additions =
                    List.rev (scan current.cache state doc [] ~from ~to_)
                  in
                  Decoration.replace_within decorations ~from ~to_ additions)
              mapped ranges
      in
      current.decorations <- next

  let extension =
    let spec = { View_plugin.default_spec with update } in
    let plugin =
      Editor_view.Plugin.define ~spec
        ~decorations:(fun current -> current.decorations)
        create
    in
    State.Extension.group
      [
        Editor_view.Plugin.extension plugin;
        base_theme "red" "#f78" "cm-specialChar" "color";
      ]
end

let highlight_active_line () = Active_line.extension
let highlight_special_chars () = Special_chars.extension
