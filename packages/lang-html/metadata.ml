(* Port of CodeMirror lang-html src/html.ts at de1fbd825c6f5b2a3d4c7a6bceba328b8e4ad036.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_language
open Lezer_common
module Text = Codemirror_ml_state.Utf16
module Node = Syntax_node
module Context = Indent.Tree_indent_context
module Indent_context = Indent.Indent_context

let prefix_length test text from =
  let rec scan i =
    if i < Text.length text && test (Text.get text i) then scan (i + 1)
    else i - from
  in
  scan from

let close_tag_prefix text i =
  i + 1 < Text.length text
  && Text.get text i = 0x3c
  && Text.get text (i + 1) = 0x2f

let element_indent context =
  let after = Context.text_after context in
  let spaces = prefix_length Complete.is_space after 0 in
  let closing = close_tag_prefix after spaces in
  let prefix = spaces + if closing then 2 else 0 in
  let node = Context.node context in
  if Node.to_ node <= Context.pos context + prefix then Context.continue context
  else
    let indent = Context.context context in
    Some
      (Indent_context.line_indent indent (Node.from node)
      + if closing then 0 else Indent_context.unit indent)

let tag_indent context =
  let indent = Context.context context in
  Some
    (Indent_context.column indent (Node.from (Context.node context))
    + Indent_context.unit indent)

let rec last_element node current =
  match Node.last_child node with
  | Some elt when Node.name elt = "Element" && Node.to_ elt = Node.to_ node ->
      last_element elt (Some elt)
  | _ -> current

let document_indent context =
  let doc = Context.node context in
  let spaces = prefix_length Complete.is_space (Context.text_after context) 0 in
  if Context.pos context + spaces < Node.to_ doc then Context.continue context
  else
    match last_element doc None with
    | Some elt
      when not
             (Option.exists
                (fun close ->
                  match Node.name close with
                  | "CloseTag" | "SelfClosingTag" -> true
                  | _ -> false)
                (Node.last_child elt)) ->
        let indent = Context.context context in
        Some
          (Indent_context.line_indent indent (Node.from elt)
          + Indent_context.unit indent)
    | _ -> None

let fold_element node _state =
  match Node.first_child node with
  | Some first when Node.name first = "OpenTag" ->
      let to_ =
        match Node.last_child node with
        | Some last when Node.name last = "CloseTag" -> Node.from last
        | _ -> Node.to_ node
      in
      Some { Fold.from = Node.to_ first; to_ }
  | _ -> None

let is_word c =
  (c >= 0x30 && c <= 0x39)
  || (c >= 0x41 && c <= 0x5a)
  || c = 0x5f
  || (c >= 0x61 && c <= 0x7a)

let indent_on_input text =
  let spaces = prefix_length Complete.is_space text 0 in
  close_tag_prefix text spaces
  &&
  let start = spaces + 2 in
  let name = prefix_length is_word text start in
  name > 0 && start + name + 1 = Text.length text

let tag_name node = Node.get_child node (Node_type.Name "TagName")

let plain =
  let data =
    Language.Data.empty
    |> Language.Data.set Language.Data.comment_tokens
         {
           line = None;
           block =
             Some
               { opening = Text.of_utf8 "<!--"; closing = Text.of_utf8 "-->" };
         }
    |> Language.Data.set Indent.indent_on_input_rule indent_on_input
    |> Language.Data.set Language.Data.word_chars (Text.of_utf8 "-_")
  in
  let props =
    [
      Node_prop.add Indent.indent_node_prop
        (Node_type.match_
           [
             ("Element", element_indent);
             ("OpenTag CloseTag SelfClosingTag", tag_indent);
             ("Document", document_indent);
           ]);
      Node_prop.add Fold.fold_node_prop
        (Node_type.match_ [ ("Element", fold_element) ]);
      Node_prop.add Language.bracket_matching_handle
        (Node_type.match_ [ ("OpenTag CloseTag", tag_name) ]);
    ]
  in
  Language.Lr_language.define ~name:"html" ~language_data:data
    (Lezer_lr.Parse.configure ~props Lezer_html.parser)
