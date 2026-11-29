open Codemirror_ml_state
module Language = Codemirror_ml_language.Language
module Lr_language = Language.Lr_language

type text = Schema.text
type attribute_spec = Schema.attribute_spec = Free_form | Values of text list

type tag_spec = Schema.tag_spec = {
  attrs : (text * attribute_spec) list;
  global_attrs : bool;
  children : text list option;
}

let tag_spec = Schema.tag_spec
let html_completion_source = Complete.source Schema.default

let html_completion_source_with ?extra_tags ?extra_global_attributes () =
  match (extra_tags, extra_global_attributes) with
  | None, None -> html_completion_source
  | _ -> Complete.source (Schema.create ?extra_tags ?extra_global_attributes ())

let auto_close_tags_handler = Auto_close.handler
let html_language = Lr_language.configure ~wrap:(Nesting.wrap ()) Metadata.plain

let html_lr_language ?(match_closing_tags = true) ?(self_closing_tags = false)
    ?(nested_languages = []) ?(nested_attributes = []) () =
  let dialect =
    match (match_closing_tags, self_closing_tags) with
    | true, false -> None
    | true, true -> Some "selfClosing"
    | false, false -> Some "noMatch"
    | false, true -> Some "noMatch selfClosing"
  in
  match (nested_languages, nested_attributes, dialect) with
  | [], [], None -> html_language
  | [], [], Some dialect -> Lr_language.configure ~dialect html_language
  | _ ->
      let wrap =
        Nesting.wrap ~languages:nested_languages ~attributes:nested_attributes
          ()
      in
      Lr_language.configure ?dialect ~wrap Metadata.plain

type configured_html = {
  lr_language : Lezer_html.context Lr_language.t;
  support : Language.Support.t;
}

let configured_lr_language html = html.lr_language
let configured_support html = html.support

let configure_html ?match_closing_tags ?self_closing_tags ?nested_languages
    ?nested_attributes ?(auto_close_tags = true) ?extra_tags
    ?extra_global_attributes () =
  let lr_language =
    html_lr_language ?match_closing_tags ?self_closing_tags ?nested_languages
      ?nested_attributes ()
  in
  let language = Lr_language.language lr_language in
  let completion =
    html_completion_source_with ?extra_tags ?extra_global_attributes ()
  in
  let data =
    Language.Data.set Codemirror_ml_autocomplete.Completion.language_data (Codemirror_ml_autocomplete.Editor.bind completion)
      Language.Data.empty
  in
  let auto_close =
    if auto_close_tags then
      Facet.of_ Codemirror_ml_view.Editor_view.input_handler
        (auto_close_tags_handler language)
    else Extension.empty
  in
  let support =
    Extension.group
      [
        Facet.of_ (Language.data language) data;
        auto_close;
        Language.Support.support (Codemirror_ml_lang_javascript.javascript ());
        Language.Support.support (Codemirror_ml_lang_css.css ());
      ]
    |> fun support -> Language.Support.create ~support language
  in
  { lr_language; support }

let html ?match_closing_tags ?self_closing_tags ?nested_languages
    ?nested_attributes ?auto_close_tags ?extra_tags ?extra_global_attributes ()
    =
  configure_html ?match_closing_tags ?self_closing_tags ?nested_languages
    ?nested_attributes ?auto_close_tags ?extra_tags ?extra_global_attributes ()
  |> configured_support
