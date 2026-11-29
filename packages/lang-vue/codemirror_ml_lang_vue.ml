(* Adapted from @codemirror/lang-vue 0.1.3, src/vue.ts, at upstream commit
   50efb40d5a538b9397953b4eb51d94d984ab9efa.

   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others
   MIT License, see LICENSE in the repository root. *)

open Codemirror_ml_language
open Lezer_common

module Template = Template
module Html = Codemirror_ml_lang_html
module Lr = Lezer_lr.Parse
module State = Codemirror_ml_state

let nest parser : Mix.nested_parse =
  { parser = Lr.as_parser parser; overlay = None; bracketed = false }

let expression =
  Codemirror_ml_lang_javascript.javascript_language
  |> Language.Lr_language.configure ~top:"SingleExpression"
  |> Language.Lr_language.parser
  |> fun parser -> Some (nest parser)

let template region parser =
  let wrap =
    Mix.parse_mixed (fun node _ ->
        if Template.expression_region region node then expression
        else None)
  in
  nest (Lr.configure ~wrap parser)

let content = Some (template Content Template.content_parser)
let attribute = Some (template Attribute Template.attribute_parser)

let mix_vue =
  Mix.parse_mixed (fun node input ->
      match Template.template_region node input with
      | Some Content -> content
      | Some Attribute -> attribute
      | None -> None)

let make_vue =
  Language.Lr_language.configure ~name:"vue" ~dialect:"selfClosing"
    ~wrap:mix_vue

let base_html = Html.configure_html ()
let base_language = Html.configured_lr_language base_html
let vue_language = make_vue base_language

let vue_close_brackets =
  let open Language.Data in
  set close_brackets
    { brackets = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "{"; "\"" ]); before = None; string_prefixes = None }
    empty

let vue ?(base = base_html) () =
  let html = Html.configured_lr_language base in
  let language = if html == base_language then vue_language else make_vue html in
  let html_data = Language.data (Language.Lr_language.language html) in
  let support =
    State.Extension.group
      [
        Language.Support.support (Html.configured_support base);
        State.Facet.of_ html_data vue_close_brackets;
      ]
  in
  Language.Support.create ~support (Language.Lr_language.language language)
