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
  declarations : Style_mod.Style_spec.t;
}

type kind = Light | Dark
type t = { kind : kind; rules : rule list }

let effective_kind themes =
  if List.exists (fun theme -> theme.kind = Dark) themes then Dark else Light

type compile_error =
  | Style_error of Style_mod.error
  | Unsupported_scope of string

let base_class = Style_mod.new_name ()
let light_class = Style_mod.new_name ()
let dark_class = Style_mod.new_name ()

let compile ~main ~scopes spec =
  let exception Unknown_scope of string in
  let is_word = function
    | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true
    | _ -> false
  in
  let finish selector =
    if not (String.contains selector '&') then main ^ " " ^ selector
    else
      let length = String.length selector in
      let output = Buffer.create length in
      let rec word_end index =
        if index < length && is_word selector.[index] then word_end (index + 1)
        else index
      in
      let rec copy index =
        match String.index_from_opt selector index '&' with
        | None -> Buffer.add_substring output selector index (length - index)
        | Some start ->
            Buffer.add_substring output selector index (start - index);
            let next = word_end (start + 1) in
            let replacement =
              if next = start + 1 then main
              else
                let scope =
                  String.sub selector (start + 1) (next - start - 1)
                in
                match List.assoc_opt scope scopes with
                | Some replacement -> replacement
                | None -> raise (Unknown_scope ("&" ^ scope))
            in
            Buffer.add_string output replacement;
            copy next
      in
      copy 0;
      Buffer.contents output
  in
  try Style_mod.create ~finish spec |> Result.map_error (fun e -> Style_error e)
  with Unknown_scope scope -> Error (Unsupported_scope scope)

let compile_theme ~class_name = compile ~main:("." ^ class_name) ~scopes:[]

let compile_base_theme =
  compile ~main:("." ^ base_class)
    ~scopes:[ ("light", "." ^ light_class); ("dark", "." ^ dark_class) ]
