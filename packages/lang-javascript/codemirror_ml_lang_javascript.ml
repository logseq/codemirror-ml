(* Editor services based on @codemirror/lang-javascript 6.2.5 (a202a000).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

module Snippets = Snippets
module Complete = Complete
module Eslint = Eslint

let parser = Lezer_javascript.parser
let languages = Javascript.define parser
let javascript_language = languages.javascript
let typescript_language = languages.typescript
let jsx_language = languages.jsx
let tsx_language = languages.tsx
let base_language = Codemirror_ml_language.Language.Lr_language.language javascript_language

let snippets = Snippets.javascript
let typescript_snippets = Snippets.typescript
let local_completion_source context = Complete.local_completion_source context
let completion_path = Complete.completion_path
let auto_close_tags ~composing ~state ~from ~to_ text ~default_insert =
  Javascript.close_tags ~language:base_language ~composing ~state ~from ~to_ text ~default_insert

let javascript ?(jsx = false) ?typescript () =
  let module Language = Codemirror_ml_language.Language in
  let module State = Codemirror_ml_state in
  let module View = Codemirror_ml_view.Editor_view in
  let support = Javascript.support ~jsx ?typescript languages in
  if not jsx then support
  else
    let handler view (edit : Codemirror_ml_view.Domchange.edit) ~default =
      match
        auto_close_tags ~composing:(View.composing view) ~state:(View.state view)
          ~from:edit.replaced.from_ ~to_:edit.replaced.to_
          (State.Text.to_string edit.inserted) ~default_insert:default
      with
      | None -> false
      | Some (base, closing) ->
          Result.is_ok (View.dispatch_transactions view [ base; closing ])
    in
    Language.Support.create (Language.Support.language support)
      ~support:(State.Extension.group
        [ Language.Support.support support; State.Facet.of_ View.input_handler handler ])

let es_lint ?config engine ~state ~dispatch =
  Eslint.source ~language:base_language ?config engine ~state ~dispatch
