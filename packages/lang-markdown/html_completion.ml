(* Ported from @codemirror/lang-markdown src/index.ts at
   7c1d1986d689b603d4e65e2b578a008321e764b4.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Codemirror_ml_state
module Completion = Codemirror_ml_autocomplete.Completion
module Language = Codemirror_ml_language.Language
module Tree = Lezer_common.Tree
module Node = Tree.Syntax_node

let tag_name_unit = function
  | 0x2d | 0x2e | 0x3a | 0x5f -> true
  | code ->
      (code >= 0x30 && code <= 0x39)
      || (code >= 0x41 && code <= 0x5a)
      || (code >= 0x61 && code <= 0x7a)
      || code >= 0x00b7

let prefix_pos state pos =
  let start = max (pos - 25) 0 in
  let text = Editor_state.slice_doc state ~from:start ~to_:pos () in
  let rec scan index =
    if index < 0 then None
    else
      let unit = Utf16.get text index in
      if unit = 0x3c then Some (start + index)
      else if tag_name_unit unit then scan (index - 1)
      else None
  in
  scan (Utf16.length text - 1)

let valid_for text ~from:_ ~to_:_ _state =
  let length = Array.length text in
  let rec loop index =
    index = length || (tag_name_unit text.(index) && loop (index + 1))
  in
  length > 0 && text.(0) = 0x3c && loop 1

let rec excluded_context node =
  if Lezer_common.Node_type.is_top (Node.node_type node) then false
  else
    match Node.name node with
    | "CodeBlock" | "FencedCode" | "ProcessingInstructionBlock" | "CommentBlock"
    | "Link" | "Image" ->
        true
    | _ -> Option.exists excluded_context (Node.parent node)

let source options (context : (_, _) Completion.context) =
  let state = context.state and pos = context.pos in
  let result =
    match prefix_pos state pos with
    | Some from
      when not
             (excluded_context
                (Tree.resolve_inner ~side:Left (Language.syntax_tree state) pos))
      ->
        Some (Completion.result ~from ~to_:pos ~valid_for (options ()))
    | _ -> None
  in
  Completion.Immediate result
