(* Ported from @codemirror/lang-markdown src/index.ts at
   7c1d1986d689b603d4e65e2b578a008321e764b4.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Codemirror_ml_state
module Language = Codemirror_ml_language.Language
module Clipboard = Codemirror_ml_view.Clipboard
module Editor_view = Codemirror_ml_view.Editor_view
module View_event = Codemirror_ml_view.View_event
module Tree = Lezer_common.Tree
module Node = Tree.Syntax_node
module Cursor = Tree.Tree_cursor

let starts_with text prefix =
  let length = String.length prefix in
  let rec matches index =
    index = length
    || Utf16.get text index = Stdlib.Char.code prefix.[index]
       && matches (index + 1)
  in
  Utf16.length text >= length && matches 0

let url_target = function
  | Clipboard.Clipboard_unavailable | Clipboard_data { plain = None; _ } -> None
  | Clipboard_data { plain = Some text; _ } ->
      if starts_with text "www." then
        Some (Utf16.append (Utf16.of_utf8 "https://") text)
      else if
        List.exists (starts_with text)
          [ "https://"; "http://"; "mailto:"; "xmpp:" ]
      then Some text
      else None

let contains text needle =
  let length = String.length needle in
  let rec matches start offset =
    offset = length
    || (text.[start + offset] = needle.[offset] && matches start (offset + 1))
  in
  let rec search start =
    start + length <= String.length text
    && (matches start 0 || search (start + 1))
  in
  search 0

let non_link_content name =
  let name = String.lowercase_ascii name in
  List.exists (contains name) [ "link"; "processing"; "image"; "url" ]

let crosses_side cursor ~from ~to_ =
  let node_from = Cursor.from cursor and node_to = Cursor.to_ cursor in
  if node_to <= from || node_from >= to_ || (node_from < from && node_to > to_)
  then false
  else
    let node = Cursor.node cursor in
    (* Treat enclosing markup such as emphasis marks as outside the text. *)
    let node_from, node_to =
      match (Node.first_child node, Node.last_child node) with
      | Some first, Some last
        when Node.from first = node_from
             && Node.to_ last = node_to
             && Node.name first = Node.name last
             && contains (Node.name first) "Mark" ->
          (Node.to_ first, Node.from last)
      | _ -> (node_from, node_to)
    in
    (from < node_from || to_ > node_to) && (node_from < from || node_to > to_)

let linkable tree ~from ~to_ =
  let blocked = ref false in
  Tree.iterate tree ~from ~to_ ~enter:(fun cursor ->
      if non_link_content (Cursor.name cursor) || crosses_side cursor ~from ~to_
      then blocked := true;
      not !blocked);
  not !blocked

let insert from text =
  Change_set.Edit { from; to_ = None; insert = Some (Change_set.String text) }

let paste_url_as_link ~language ~state payload =
  let main = Editor_selection.main (Editor_state.selection state) in
  let from = Selection_range.from main and to_ = Selection_range.to_ main in
  if from = to_ then None
  else
    match url_target payload with
    | Some link
      when Language.is_active_at ~side:After language state from
           && linkable (Language.syntax_tree state) ~from ~to_ ->
        let closing =
          Utf16.concat [ Utf16.of_utf8 "]("; link; Utf16.of_utf8 ")" ]
        in
        let changes =
          Change_set.Specs
            [ insert from (Utf16.of_utf8 "["); insert to_ closing ]
        in
        Some
          (Editor_state.update state
             [
               Transaction.spec ~changes ~user_event:"input.paste"
                 ~scroll_into_view:true ();
             ])
    | _ -> None

let extension ~language =
  let handle view event =
    match View_event.get View_event.paste event with
    | Some (Clipboard.Clipboard_data { plain = Some _; _ } as payload) -> (
        match
          paste_url_as_link ~language ~state:(Editor_view.state view) payload
        with
        | Some tr -> Result.is_ok (Editor_view.dispatch view tr)
        | None -> false)
    | _ -> false
  in
  Editor_view.event_handlers [ ("paste", handle) ]
