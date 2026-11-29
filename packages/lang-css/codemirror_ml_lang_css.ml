(* Ported from @codemirror/lang-css src/css.ts at 253b0baa868d87d0a57fd9e1ac5415b20881ccaf.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_language
open Lezer_common
module Editor = Codemirror_ml_autocomplete.Editor
module Facet = Codemirror_ml_state.Facet
module Text = Input.Text

let is_ecmascript_space = function
  | 0x0009 | 0x000a | 0x000b | 0x000c | 0x000d | 0x0020 | 0x00a0 | 0x1680
  | 0x2028 | 0x2029 | 0x202f | 0x205f | 0x3000 | 0xfeff ->
      true
  | code -> code >= 0x2000 && code <= 0x200a

let indent_on_input text =
  let length = Text.length text in
  let rec matches pos =
    (pos = length - 1 && Text.get text pos = Char.code '}')
    || pos < length - 1
       && is_ecmascript_space (Text.get text pos)
       && matches (pos + 1)
  in
  matches 0

let css_language =
  let data =
    Language.Data.empty
    |> Language.Data.set Language.Data.comment_tokens
         {
           line = None;
           block =
             Some { opening = Text.of_utf8 "/*"; closing = Text.of_utf8 "*/" };
         }
    |> Language.Data.set Indent.indent_on_input_rule indent_on_input
    |> Language.Data.set Language.Data.word_chars (Text.of_utf8 "-")
  in
  let props =
    [
      Node_prop.add Indent.indent_node_prop
        (Node_type.match_ [ ("Declaration", Indent.continued_indent ()) ]);
      Node_prop.add Fold.fold_node_prop
        (Node_type.match_
           [ ("Block KeyframeList", fun node _ -> Fold.fold_inside node) ]);
    ]
  in
  Language.Lr_language.define ~name:"css" ~language_data:data
    (Lezer_lr.Parse.configure ~props Lezer_css.parser)

let css_completion_source = Complete.css_completion_source
let define_css_completion_source = Complete.define_css_completion_source
let property_names = Complete.property_names

let editor_completion = Editor.bind css_completion_source

let css () =
  let language = Language.Lr_language.language css_language in
  let data =
    Language.Data.empty
    |> Language.Data.set Codemirror_ml_autocomplete.Completion.language_data editor_completion
  in
  Language.Support.create
    ~support:(Facet.of_ (Language.data language) data)
    language
