(* JSON highlighting from @lezer/json a48f95d0d403b8b13f14d466216bf017dacd7a34.
   Copyright (C) 2020 by Marijn Haverbeke <marijn@haverbeke.berlin>,
   Arun Srinivasan <rulfzid@gmail.com>, and others. MIT. See the repository LICENSE. *)

module Highlight = Codemirror_ml_lezer_highlight.Highlight

let json_highlighting =
  let open Highlight.Tags in
  match
    Highlight.style_tags
      [
        ("String", [ string ]);
        ("Number", [ number ]);
        ("True False", [ bool ]);
        ("PropertyName", [ property_name ]);
        ("Null", [ null ]);
        (", :", [ separator ]);
        ("[ ]", [ square_bracket ]);
        ("{ }", [ brace ]);
      ]
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Lezer_json: invalid static highlighting selectors"

let parser =
  match Lezer_lr.Parse.deserialize (Parser_data.spec ~json_highlighting ()) with
  | Ok parser -> parser
  | Error message -> invalid_arg ("Lezer_json: " ^ message)
