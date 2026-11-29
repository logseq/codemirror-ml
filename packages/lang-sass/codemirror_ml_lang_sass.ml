(* Adapted from @codemirror/lang-sass 6.0.2, src/sass.ts.
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   MIT licensed. *)

open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common
module Data = Language.Data
module Completion_editor = Codemirror_ml_autocomplete.Editor

let folds =
  let comment node state =
    let to_ = Syntax_node.to_ node in
    let ends_with_close =
      Utf16.equal
        (Editor_state.slice_doc state ~from:(to_ - 2) ~to_ ())
        (Utf16.of_utf8 "*/")
    in
    Some
      {
        Fold.from = Syntax_node.from node + 2;
        to_ = (if ends_with_close then to_ - 2 else to_);
      }
  in
  Node_prop.add Fold.fold_node_prop
    (Node_type.match_
       [ ("Block", fun node _ -> Fold.fold_inside node); ("Comment", comment) ])

(* ECMAScript [\s], used by the upstream indent-on-input expression. *)
let is_whitespace = function
  | 0x0009 | 0x000a | 0x000b | 0x000c | 0x000d | 0x0020 | 0x00a0 | 0x1680
  | 0x2028 | 0x2029 | 0x202f | 0x205f | 0x3000 | 0xfeff ->
      true
  | code -> code >= 0x2000 && code <= 0x200a

let indent_on_input text =
  let last = Utf16.length text - 1 in
  let rec whitespace_prefix offset =
    offset = last
    || (is_whitespace (Utf16.get text offset) && whitespace_prefix (offset + 1))
  in
  last >= 0 && Utf16.get text last = Stdlib.Char.code '}' && whitespace_prefix 0

let sass_language =
  let data =
    Data.empty
    |> Data.set Data.comment_tokens
         {
           line = Some (Utf16.of_utf8 "//");
           block =
             Some { opening = Utf16.of_utf8 "/*"; closing = Utf16.of_utf8 "*/" };
         }
    |> Data.set Indent.indent_on_input_rule indent_on_input
    |> Data.set Data.word_chars (Utf16.of_utf8 "$-")
  in
  let indentation =
    Node_prop.add Indent.indent_node_prop
      (Node_type.match_ [ ("Declaration", Indent.continued_indent ()) ])
  in
  Lezer_sass.parser
  |> Lezer_lr.Parse.configure ~props:[ folds; indentation ]
  |> Language.Lr_language.define ~name:"sass" ~language_data:data

let indented_sass_language =
  let indentation context =
    Some
      (Indent.Tree_indent_context.base_indent context
      + Indent.Indent_context.unit (Indent.Tree_indent_context.context context)
      )
  in
  let fold_block node _ =
    Some { Fold.from = Syntax_node.from node; to_ = Syntax_node.to_ node }
  in
  Language.Lr_language.configure ~dialect:"indented"
    ~props:
      [
        Node_prop.add Indent.indent_node_prop
          (Node_type.match_ [ ("Block RuleSet", indentation) ]);
        Node_prop.add Fold.fold_node_prop
          (Node_type.match_ [ ("Block", fold_block) ]);
      ]
    sass_language

let sass_completion_source =
  Codemirror_ml_lang_css.define_css_completion_source (fun node ->
      match Syntax_node.name node with
      | "VariableName" | "SassVariableName" -> true
      | _ -> false)

let editor_completion = Completion_editor.bind sass_completion_source

let completion_support =
  Facet.of_
    (Language.data (Language.Lr_language.language sass_language))
    (Data.set Codemirror_ml_autocomplete.Completion.language_data editor_completion Data.empty)

let sass ?(indented = false) () =
  let language = if indented then indented_sass_language else sass_language in
  Language.Support.create ~support:completion_support
    (Language.Lr_language.language language)
