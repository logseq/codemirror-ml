(* Adapted from @codemirror/lang-python 6.2.1, src/python.ts, at
   b29a2dd8f52bd1f3194d9a0d1d65631cda1c3c47.
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   SPDX-License-Identifier: MIT *)

open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common
module Data = Language.Data
module Node = Syntax_node
module Tree_indent = Indent.Tree_indent_context
module Indent_context = Indent.Indent_context

(* The whitespace set used by the upstream ECMAScript regular expressions. *)
let is_space = function
  | 0x0009 | 0x000a | 0x000b | 0x000c | 0x000d | 0x0020 | 0x00a0 | 0x1680
  | 0x2028 | 0x2029 | 0x202f | 0x205f | 0x3000 | 0xfeff ->
      true
  | code -> 0x2000 <= code && code <= 0x200a

let skip_whitespace text =
  let length = Utf16.length text in
  let rec skip offset =
    if offset < length && is_space (Utf16.get text offset) then skip (offset + 1)
    else offset
  in
  skip 0

let starts_with text offset prefix =
  let length = String.length prefix in
  let rec matches i =
    i = length
    || (Utf16.get text (offset + i) = Stdlib.Char.code prefix.[i] && matches (i + 1))
  in
  length <= Utf16.length text - offset && matches 0

let blank_or_comment text =
  let offset = skip_whitespace text in
  offset = Utf16.length text || Utf16.get text offset = 0x23

let case_pattern_start text offset =
  let space = offset + 4 in
  if
    starts_with text offset "case"
    && space < Utf16.length text
    && is_space (Utf16.get text space)
  then Some (space + 1)
  else None

let deindenting_case text offset =
  match case_pattern_start text offset with
  | None -> false
  | Some start ->
      let length = Utf16.length text in
      let rec find_colon i =
        i < length
        &&
        match Utf16.get text i with
        | 0x3a -> i > start
        | 0x3d -> false
        | _ -> find_colon (i + 1)
      in
      find_colon start

let deindenting_keyword text =
  let offset = skip_whitespace text in
  starts_with text offset "else:"
  || starts_with text offset "elif "
  || starts_with text offset "except "
  || starts_with text offset "finally:"
  || deindenting_case text offset

let unit context = Indent_context.unit (Tree_indent.context context)

let inner_body context =
  let pos = Tree_indent.pos context in
  let line_indent =
    Indent_context.line_indent ~bias:Before (Tree_indent.context context) pos
  in
  let rec search node pos found =
    match Node.child_before node pos with
    | None -> found
    | Some before -> (
        match Node.name before with
        | "Comment" -> search node (Node.from before) found
        | "Body" | "MatchBody" ->
            let found =
              if Tree_indent.base_indent_for context before + unit context <= line_indent
              then Some before
              else found
            in
            search before pos found
        | "MatchClause" -> search before pos found
        | _ when Node_type.matches (Node.node_type before) (Node_type.Name "Statement") ->
            search before pos found
        | _ -> found)
  in
  search (Tree_indent.node context) pos None

let indent_body context node =
  let base = Tree_indent.base_indent_for context node in
  let indent_context = Tree_indent.context context in
  let pos = Tree_indent.pos context in
  let line = Indent_context.line_at ~bias:Before indent_context pos in
  let to_ = line.from + Utf16.length line.text in
  let body_end = Node.to_ (Tree_indent.node context) in
  let line_indent () = Indent_context.line_indent ~bias:Before indent_context pos in
  if
    (blank_or_comment line.text && body_end < to_ + 100
    && (let rest =
          Editor_state.slice_doc (Indent_context.state indent_context)
            ~from:to_ ~to_:body_end ()
        in
        skip_whitespace rest = Utf16.length rest)
    && line_indent () <= base)
    || (deindenting_keyword (Tree_indent.text_after context) && line_indent () > base)
  then None
  else Some (base + unit context)

let continue_if_absent context = function
  | Some _ as result -> result
  | None -> Tree_indent.continue context

let body_indent body context =
  let node =
    match body context with Some inner -> inner | None -> Tree_indent.node context
  in
  continue_if_absent context (indent_body context node)

let indent_keywords keywords units context =
  let text = Tree_indent.text_after context in
  let offset = skip_whitespace text in
  if List.exists (starts_with text offset) keywords then
    Some (Tree_indent.base_indent context + (units * unit context))
  else Tree_indent.continue context

let indentation =
  let delimited closing = Indent.delimited_indent ~closing:(Utf16.of_utf8 closing) () in
  Node_prop.add Indent.indent_node_prop
    (Node_type.match_
       [
         ( "Body",
           body_indent (fun context ->
               if blank_or_comment (Tree_indent.text_after context) then
                 inner_body context
               else None) );
         ("MatchBody", body_indent inner_body);
         ("IfStatement", indent_keywords [ "else:"; "elif " ] 0);
         ("ForStatement WhileStatement", indent_keywords [ "else:" ] 0);
         ("TryStatement", indent_keywords [ "except "; "except:"; "finally:"; "else:" ] 0);
         ("MatchStatement", indent_keywords [ "case " ] 1);
         ( "TupleExpression ComprehensionExpression ParamList ArgList ParenthesizedExpression",
           delimited ")" );
         ( "DictionaryExpression DictionaryComprehensionExpression SetExpression SetComprehensionExpression",
           delimited "}" );
         ("ArrayExpression ArrayComprehensionExpression", delimited "]");
         ("MemberExpression", fun context -> Some (Tree_indent.base_indent context + unit context));
         ("String FormatString", fun _ -> None);
         ( "Script",
           fun context ->
             continue_if_absent context
               (Option.bind (inner_body context) (indent_body context)) );
       ])

let folding =
  Node_prop.add Fold.fold_node_prop
    (Node_type.match_
       [
         ( "ArrayExpression DictionaryExpression SetExpression TupleExpression",
           fun node _ -> Fold.fold_inside node );
         ( "Body",
           fun node state ->
             let to_ = Node.to_ node in
             Some
               {
                 Fold.from = Node.from node + 1;
                 to_ = (if to_ = Text.length (Editor_state.doc state) then to_ else to_ - 1);
               } );
         ( "String FormatString",
           fun node state ->
             let line = Text.line_bounds_at (Editor_state.doc state) (Node.from node) in
             Some { Fold.from = line.to_; to_ = Node.to_ node } );
       ])

let indent_on_input text =
  let offset = skip_whitespace text in
  let length = Utf16.length text in
  let rec finish_case i =
    i = length || (if Utf16.get text i = 0x3a then i = length - 1 else finish_case (i + 1))
  in
  match case_pattern_start text offset with
  | Some start -> finish_case start
  | None ->
      List.exists
        (fun suffix -> offset + String.length suffix = length && starts_with text offset suffix)
        [ "}"; "]"; ")"; "else:"; "elif "; "except "; "finally:" ]

let language_data =
  Data.empty
  |> Data.set Data.comment_tokens { line = Some (Utf16.of_utf8 "#"); block = None }
  |> Data.set Data.close_brackets
       {
         brackets = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "("; "["; "{"; "'"; "\""; "'''"; "\"\"\"" ]);
         before = None;
         string_prefixes =
           Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "f"; "fr"; "rf"; "r"; "u"; "b"; "br"; "rb"; "F"; "FR"; "RF"; "R"; "U"; "B"; "BR"; "RB" ]);
       }
  |> Data.set Indent.indent_on_input_rule indent_on_input
