(* Adapted from @codemirror/lang-python 6.2.1, src/python.ts, at
   b29a2dd8f52bd1f3194d9a0d1d65631cda1c3c47.
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   SPDX-License-Identifier: MIT *)

open Codemirror_ml_language
open Codemirror_ml_state

let local_completion_source = Complete.local_completion_source
let global_completion = Complete.global_completion

let python_language =
  Lezer_python.parser
  |> Lezer_lr.Parse.configure ~props:[ Syntax.indentation; Syntax.folding ]
  |> Language.Lr_language.define ~name:"python" ~language_data:Syntax.language_data

let python () =
  let language = Language.Lr_language.language python_language in
  let module Autocomplete = Codemirror_ml_autocomplete in
  let autocomplete source =
    Language.Data.empty
    |> Language.Data.set Autocomplete.Completion.language_data (Autocomplete.Editor.bind source)
    |> Facet.of_ (Language.data language)
  in
  let support =
    Extension.group [ autocomplete local_completion_source; autocomplete global_completion ]
  in
  Language.Support.create ~support language
