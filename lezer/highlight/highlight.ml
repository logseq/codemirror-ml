(* Ported from @lezer/highlight src/highlight.ts at
   411321ba47cffc8845e79e1a3c773e0bcaf8b5b5.
   Copyright (C) 2018 by Marijn Haverbeke and others. MIT license. *)

open Lezer_common
module Cursor = Tree_cursor
module Utf16 = Codemirror_unicode.Utf16
module Tag = Tag
module Tags = Tags

type style = Style_tags.style = {
  tags : Tag.t list;
  opaque : bool;
  inherit_ : bool;
}

type style_error = Style_tags.error =
  | Invalid_path of string
  | Invalid_json_string of string

let style_tags = Style_tags.style_tags
let get_style_tags = Style_tags.get_style_tags
let get_cursor_style_tags = Style_tags.get_cursor_style_tags

type highlighter = {
  style : Tag.t list -> string option;
  scope : (Node_type.t -> bool) option;
}

let tag_highlighter ?all ?usable bindings =
  let find = Tag.compile_first_match ?usable bindings in
  fun tags ->
    let matches = List.filter_map find tags in
    match all with Some value -> value :: matches | None -> matches

(* A single matched class is returned directly. Once there are two or more,
   build the whole class string in one pass over the collected pieces. *)
let rec collect_styles get arg classes = function
  | [] -> Some (String.concat " " (List.rev classes))
  | entry :: rest ->
      let classes =
        match get entry arg with
        | Some cls when cls <> "" -> cls :: classes
        | _ -> classes
      in
      collect_styles get arg classes rest

let rec combine_styles get arg current = function
  | [] -> current
  | entry :: rest -> (
      match get entry arg with
      | Some cls as value when cls <> "" -> (
          match current with
          | Some prev when prev <> "" ->
              collect_styles get arg [ cls; prev ] rest
          | _ -> combine_styles get arg value rest)
      | _ -> combine_styles get arg current rest)

let tag_style tag find = find tag

let class_associations ?scope ?all bindings =
  let find = Tag.compile_first_match ~usable:(fun cls -> cls <> "") bindings in
  { scope; style = combine_styles tag_style find all }

let standard_classes =
  let open Tags in
  class_associations
    [
      ([ link ], "tok-link");
      ([ heading ], "tok-heading");
      ([ emphasis ], "tok-emphasis");
      ([ strong ], "tok-strong");
      ([ keyword ], "tok-keyword");
      ([ atom ], "tok-atom");
      ([ bool ], "tok-bool");
      ([ url ], "tok-url");
      ([ label_name ], "tok-labelName");
      ([ inserted ], "tok-inserted");
      ([ deleted ], "tok-deleted");
      ([ literal ], "tok-literal");
      ([ string ], "tok-string");
      ([ number ], "tok-number");
      ([ regexp; escape; special string ], "tok-string2");
      ([ variable_name ], "tok-variableName");
      ([ local variable_name ], "tok-variableName tok-local");
      ([ definition variable_name ], "tok-variableName tok-definition");
      ([ special variable_name ], "tok-variableName2");
      ([ definition property_name ], "tok-propertyName tok-definition");
      ([ type_name ], "tok-typeName");
      ([ namespace ], "tok-namespace");
      ([ class_name ], "tok-className");
      ([ macro_name ], "tok-macroName");
      ([ property_name ], "tok-propertyName");
      ([ operator ], "tok-operator");
      ([ comment ], "tok-comment");
      ([ meta ], "tok-meta");
      ([ invalid ], "tok-invalid");
      ([ punctuation ], "tok-punctuation");
    ]

module Highlighter = struct
  type t = highlighter

  let make ?scope ~style () = { style; scope }
  let style highlighter = highlighter.style
  let scope highlighter = highlighter.scope
  let of_tags = class_associations
  let class_ = standard_classes
end

let tag_class_highlighter ?all bindings =
  Highlighter.style (Highlighter.of_tags ?all bindings)

let class_highlighter = Highlighter.style Highlighter.class_

type builder = {
  mutable at : int;
  mutable classes : string;
  scope_highlighters : Node_type.t -> highlighter list;
  put_style : int -> int -> string -> unit;
}

let flush builder to_ =
  if to_ > builder.at && builder.classes <> "" then
    builder.put_style builder.at to_ builder.classes

let start_span builder at classes =
  if classes <> builder.classes then (
    flush builder at;
    builder.at <- max at builder.at;
    builder.classes <- classes)

let highlighter_applies node highlighter =
  match highlighter.scope with Some scope -> scope node | None -> true

let in_scope highlighters =
  if
    List.exists
      (fun highlighter -> Option.is_some highlighter.scope)
      highlighters
  then fun node -> List.filter (highlighter_applies node) highlighters
  else fun _ -> highlighters

let get_highlighter_style highlighter tags = highlighter.style tags

let combine_class inherited own =
  if inherited = "" then own else inherited ^ " " ^ own

let rec highlight_range builder cursor from to_ inherited highlighters =
  let start = Cursor.from cursor and stop = Cursor.to_ cursor in
  if start < to_ && stop > from then (
    let type_ = Cursor.node_type cursor in
    let highlighters =
      if Node_type.is_top type_ then builder.scope_highlighters type_
      else highlighters
    in
    let rule = get_cursor_style_tags cursor in
    let tags = match rule with Some rule -> rule.tags | None -> [] in
    let classes =
      match combine_styles get_highlighter_style tags None highlighters with
      | Some own -> combine_class inherited own
      | None -> inherited
    in
    start_span builder (max from start) classes;
    match rule with
    | Some { opaque = true; _ } -> ()
    | _ -> (
        let inherited =
          match rule with
          | Some { inherit_ = true; _ } -> classes
          | _ -> inherited
        in
        let mounted =
          match Cursor.tree cursor with
          | Some tree -> Tree.prop tree Tree.mounted
          | None -> None
        in
        match mounted with
        | Some { tree; overlay = Some ranges; _ } ->
            highlight_overlay builder cursor from to_ inherited highlighters
              classes start stop tree ranges
        | _ when Cursor.first_child cursor ->
            let inherited = if Option.is_some mounted then "" else inherited in
            highlight_children builder cursor from to_ inherited highlighters
              classes;
            ignore (Cursor.parent cursor)
        | _ -> ()))

and highlight_children builder cursor from to_ inherited highlighters classes =
  if Cursor.to_ cursor <= from then (
    if Cursor.next_sibling cursor then
      highlight_children builder cursor from to_ inherited highlighters classes)
  else if Cursor.from cursor < to_ then (
    highlight_range builder cursor from to_ inherited highlighters;
    start_span builder (min to_ (Cursor.to_ cursor)) classes;
    if Cursor.next_sibling cursor then
      highlight_children builder cursor from to_ inherited highlighters classes)

and highlight_overlay builder cursor from to_ inherited highlighters classes
    start stop tree ranges =
  let first =
    match ranges with
    | first :: _ -> first
    | [] -> invalid_arg "Lezer Highlight: empty mounted overlay"
  in
  let inner =
    Syntax_node.enter ~side:Tree.Right (Cursor.node cursor)
      (start + first.Range.from)
  in
  let inner_highlighters = builder.scope_highlighters (Tree.node_type tree) in
  let has_child = Cursor.first_child cursor in
  let rec host_gap range_from range_to next_pos =
    if Cursor.from cursor < range_to then (
      highlight_range builder cursor range_from range_to inherited highlighters;
      let child_stop = Cursor.to_ cursor in
      start_span builder (min range_to child_stop) classes;
      if child_stop < next_pos && Cursor.next_sibling cursor then
        host_gap range_from range_to next_pos)
  in
  let rec visit pos ranges =
    let next_pos =
      match ranges with [] -> stop | next :: _ -> start + next.Range.from
    in
    let range_from = max from pos and range_to = min to_ next_pos in
    if range_from < range_to && has_child then
      host_gap range_from range_to next_pos;
    match ranges with
    | next :: rest when next_pos <= to_ ->
        let pos = start + next.Range.to_ in
        if pos > from then (
          let inner =
            match inner with
            | Some node -> Syntax_node.cursor node
            | None -> invalid_arg "Lezer Highlight: unable to enter overlay"
          in
          highlight_range builder inner (max from next_pos) (min to_ pos) ""
            inner_highlighters;
          start_span builder (min to_ pos) classes);
        visit pos rest
    | _ -> ()
  in
  visit start ranges;
  if has_child then ignore (Cursor.parent cursor)

let highlight_tree ?(from = 0) ?to_ ~put_style tree highlighters =
  let to_ = match to_ with Some to_ -> to_ | None -> Tree.length tree in
  let builder =
    {
      at = from;
      classes = "";
      scope_highlighters = in_scope highlighters;
      put_style;
    }
  in
  highlight_range builder (Tree.cursor tree) from to_ "" highlighters;
  flush builder to_

let slice_index length index =
  if index < 0 then max 0 (length + index) else min index length

let highlight_code ?(from = 0) ?to_ ~put_text ~put_break code tree highlighters
    =
  let length = Utf16.length code in
  let to_ = match to_ with Some to_ -> to_ | None -> length in
  let pos = ref from in
  let write_to stop classes =
    if stop > !pos then (
      let start = slice_index length !pos
      and stop_index = slice_index length stop in
      let segment = ref start in
      for index = start to stop_index - 1 do
        if Utf16.get code index = 0x000A then (
          if index > !segment then
            put_text (Utf16.sub code !segment (index - !segment)) classes;
          put_break ();
          segment := index + 1)
      done;
      if stop_index > !segment then
        put_text (Utf16.sub code !segment (stop_index - !segment)) classes;
      pos := stop)
  in
  let put_style start stop classes =
    write_to start "";
    write_to stop classes
  in
  highlight_tree ~from ~to_ ~put_style tree highlighters;
  write_to to_ ""
