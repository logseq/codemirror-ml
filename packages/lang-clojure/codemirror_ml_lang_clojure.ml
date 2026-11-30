(* Highlighting informed by @nextjournal/lang-clojure 1.0.0
   (2c8b207cfe3d99fb76046c65f8028af336182f0a).
   Copyright 2022 Nextjournal GmbH. ISC. See LICENSE.nextjournal. *)

open Codemirror_ml_language
open Lezer_common
module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Utf16 = Codemirror_ml_state.Utf16

let highlighting =
  let open Highlight.Tags in
  match
    Highlight.style_tags
      [
        ("NS", [ module_keyword ]);
        ("DefLike", [ definition_keyword ]);
        ("Operator/Symbol", [ keyword ]);
        ("VarName/Symbol", [ definition variable_name ]);
        ("Discard!", [ comment ]);
        ("LineComment", [ line_comment ]);
        ("DocString!", [ doc_string ]);
        ("RegExp!", [ regexp ]);
        ("String!", [ string ]);
        ("Character", [ character ]);
        ("Boolean", [ bool ]);
        ("Keyword", [ atom ]);
        ("Nil", [ null ]);
        ("SymbolicValue Number", [ number ]);
        ("ReaderTag! KeywordPrefix!", [ meta ]);
        ("( )", [ paren ]);
        ("[ ]", [ square_bracket ]);
        ("{ }", [ brace ]);
      ]
  with
  | Ok props -> props
  | Error _ -> invalid_arg "Clojure: invalid static highlighting selectors"

let clojure_language =
  let parser =
    match Lezer_lr.Parse.deserialize (Parser_data.spec ()) with
    | Ok parser -> parser
    | Error message -> invalid_arg ("Clojure: " ^ message)
  in
  let props =
    [
      highlighting;
      Node_prop.add Fold.fold_node_prop
        (Node_type.match_
           [ ("List Vector Map", fun node _ -> Fold.fold_inside node) ]);
    ]
  in
  let language_data =
    Language.Data.empty
    |> Language.Data.set Language.Data.comment_tokens
         { line = Some (Utf16.of_utf8 ";;"); block = None }
    |> Language.Data.set Language.Data.close_brackets
         {
           brackets = Some (List.map Utf16.of_utf8 [ "("; "["; "{"; "\"" ]);
           before = None;
           string_prefixes = None;
         }
  in
  Language.Lr_language.define ~name:"clojure" ~language_data
    (Lezer_lr.Parse.configure ~props parser)

let clojure () =
  Language.Support.create (Language.Lr_language.language clojure_language)
