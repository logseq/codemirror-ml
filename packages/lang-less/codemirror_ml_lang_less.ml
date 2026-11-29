(* Adapted from @codemirror/lang-less 6.0.2, src/less.ts.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

module Less_highlight = Highlight

open Codemirror_ml_language
open Codemirror_ml_state
open Lezer_common

module Autocomplete = Codemirror_ml_autocomplete

(* ECMAScript [\s], including BOM and excluding NEL, unlike the tokenizers. *)
let is_indent_whitespace = function
  | 0x0020 | 0x00a0 | 0x1680 | 0x2028 | 0x2029 | 0x202f | 0x205f | 0x3000
  | 0xfeff ->
      true
  | code ->
      (code >= 0x0009 && code <= 0x000d)
      || (code >= 0x2000 && code <= 0x200a)

let indent_on_input text =
  let length = Utf16.length text in
  let rec matches pos =
    if pos >= length then false
    else
      let code = Utf16.get text pos in
      if is_indent_whitespace code then matches (pos + 1)
      else pos + 1 = length && code = Stdlib.Char.code '}'
  in
  matches 0

let language_data =
  let open Language.Data in
  let utf16 = Utf16.of_utf8 in
  empty
  |> set comment_tokens
       { line = Some (utf16 "//"); block = Some { opening = utf16 "/*"; closing = utf16 "*/" } }
  |> set Indent.indent_on_input_rule indent_on_input
  |> set word_chars (utf16 "@-")

let less_language =
  let props =
    [
      Node_prop.add Indent.indent_node_prop
        (Node_type.match_ [ ("Declaration", Indent.continued_indent ()) ]);
      Node_prop.add Fold.fold_node_prop
        (Node_type.match_ [ ("Block", fun node _ -> Fold.fold_inside node) ]);
    ]
  in
  let spec =
    Parser_data.spec ~descendant:Tokens.descendant ~unit_token:Tokens.unit_token
      ~arg_list:Tokens.arg_list ~less_highlighting:Less_highlight.less_highlighting
      ()
  in
  match Lezer_lr.Parse.deserialize spec with
  | Error message -> failwith ("Invalid Less parser tables: " ^ message)
  | Ok parser ->
      parser |> Lezer_lr.Parse.configure ~props
      |> Language.Lr_language.define ~name:"less" ~language_data

let less_completion_source =
  Autocomplete.Editor.bind
    (Codemirror_ml_lang_css.define_css_completion_source (fun node ->
      match Syntax_node.name node with
      | "VariableName" | "AtKeyword" -> true
      | _ -> false))

let less () =
  let language = Language.Lr_language.language less_language in
  let data =
    Language.Data.set Autocomplete.Completion.language_data less_completion_source
      Language.Data.empty
  in
  let support = Facet.of_ (Language.data language) data in
  Language.Support.create ~support language
