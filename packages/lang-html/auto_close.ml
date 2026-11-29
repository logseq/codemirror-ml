(* Port of CodeMirror lang-html src/html.ts at de1fbd825c6f5b2a3d4c7a6bceba328b8e4ad036.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_state
open Codemirror_ml_view
open Lezer_common
module Language = Codemirror_ml_language.Language
module Node = Syntax_node

let utf16 = Utf16.of_utf8
let close_angle = utf16 ">"
let slash = utf16 "/"
let start_close = utf16 "</"

let self_closers =
  "area base br col command embed frame hr img input keygen link meta param \
   source track wbr menuitem" |> String.split_on_char ' ' |> List.map utf16
  |> Schema.Names.of_list

let is_named_non_void name =
  Utf16.length name > 0 && not (Schema.Names.mem name self_closers)

let has_close_tag node =
  Option.exists (fun last -> Node.name last = "CloseTag") (Node.last_child node)

let rec is_closed doc element name =
  has_close_tag element
  &&
  match Node.parent element with
  | Some parent when Utf16.equal (Complete.element_name doc (Some parent)) name
    ->
      is_closed doc parent name
  | _ -> true

let close_tag doc head range tag =
  match Node.parent tag with
  | None -> None
  | Some element ->
      let name = Complete.element_name ~max:head doc (Some element) in
      if is_named_non_void name && not (is_closed doc element name) then
        Some (range, Utf16.concat [ start_close; name; close_angle ])
      else None

let finish_close_tag doc head node parent =
  if Node.from node <> head - 2 || has_close_tag parent then None
  else
    let name = Complete.element_name ~max:head doc (Some parent) in
    if is_named_non_void name then
      let insert = Utf16.append name close_angle in
      let range =
        Selection_range.cursor ~assoc:(-1) (head + Utf16.length insert)
      in
      Some (range, insert)
    else None

let complete_range state token range =
  let doc = Editor_state.doc state in
  let typed =
    Text.slice_string doc
      ~from:(Selection_range.from range - 1)
      ~to_:(Selection_range.to_ range)
      ()
  in
  if not (Utf16.equal typed token) then None
  else
    let head = Selection_range.head range in
    let node =
      Tree.resolve_inner ~side:Tree.Left (Language.syntax_tree state) head
    in
    let edit =
      match (Node.name node, Node.parent node) with
      | "EndTag", Some tag when Utf16.equal token close_angle ->
          close_tag doc head range tag
      | "IncompleteCloseTag", Some parent when Utf16.equal token slash ->
          finish_close_tag doc head node parent
      | _ -> None
    in
    Option.map
      (fun (range, insert) ->
        let after = Text.slice_string doc ~from:head ~to_:(head + 1) () in
        let to_ = if Utf16.equal after close_angle then head + 1 else head in
        {
          Editor_state.range;
          changes =
            Some
              (Change_set.Edit
                 { from = head; to_ = Some to_; insert = Some (String insert) });
          effects = [];
        })
      edit

let handler language view (edit : Domchange.edit) ~default =
  let state = Editor_view.state view in
  let from = edit.replaced.from_ in
  if
    Editor_view.composing view
    || Editor_state.read_only state
    || from <> edit.replaced.to_
    || Text.length edit.inserted <> 1
  then false
  else
    let token = Text.to_string edit.inserted in
    if
      (not (Utf16.equal token close_angle || Utf16.equal token slash))
      || not (Language.is_active_at language state from)
    then false
    else
      let base = default () in
      let state = Transaction.state base in
      let changed = ref false in
      let ranges =
        Editor_state.change_by_range state (fun range ->
            match complete_range state token range with
            | Some edit ->
                changed := true;
                edit
            | None -> { Editor_state.range; changes = None; effects = [] })
      in
      if not !changed then false
      else
        let completion =
          Editor_state.update state
            [
              ranges;
              Transaction.spec ~user_event:"input.complete"
                ~scroll_into_view:true ();
            ]
        in
        Result.is_ok
          (Editor_view.dispatch_transactions view [ base; completion ])
