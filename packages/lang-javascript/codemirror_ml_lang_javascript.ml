(* Editor services based on @codemirror/lang-javascript 6.2.5 (a202a000).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

module Snippets = Snippets
module Complete = Complete

let parser = Lezer_javascript.parser
let languages = Javascript.define parser
let javascript_language = languages.javascript
let typescript_language = languages.typescript
let jsx_language = languages.jsx
let tsx_language = languages.tsx

let javascript ?jsx ?typescript () = Javascript.support ?jsx ?typescript languages
let snippets = Snippets.javascript
let typescript_snippets = Snippets.typescript
let local_completion_source context = Complete.local_completion_source context
let completion_path = Complete.completion_path
let auto_close_tags ~composing ~state ~from ~to_ text ~default_insert =
  let language = Codemirror_ml_language.Language.Lr_language.language javascript_language in
  Javascript.close_tags ~language ~composing ~state ~from ~to_ text ~default_insert
