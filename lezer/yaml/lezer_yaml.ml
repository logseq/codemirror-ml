(* Adapted from @lezer/yaml 1.0.4, src/highlight.js, at
   07f32307efb7d4968b9e560d32bb110a1c7fccfd.
   Copyright (C) 2024 by Marijn Haverbeke <marijnh@gmail.com> and others.
   MIT licensed. *)

open Codemirror_ml_lezer_highlight.Highlight

type context = Tokens.context

let yaml_highlighting =
  let open Tags in
  match
    style_tags
      [
        ("DirectiveName", [ keyword ]);
        ("DirectiveContent", [ attribute_value ]);
        ("DirectiveEnd DocEnd", [ meta ]);
        ("QuotedLiteral", [ string ]);
        ("BlockLiteralHeader", [ special string ]);
        ("BlockLiteralContent Literal", [ content ]);
        ("Key/Literal Key/QuotedLiteral", [ definition property_name ]);
        ("Anchor Alias", [ label_name ]);
        ("Tag", [ type_name ]);
        ("Comment", [ line_comment ]);
        ("\":\" \",\" \"-\"", [ separator ]);
        ("\"?\"", [ punctuation ]);
        ("[ ]", [ square_bracket ]);
        ("{ }", [ brace ]);
      ]
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Lezer_yaml: invalid highlight selectors"

let parser =
  match
    Lezer_lr.Parse.deserialize
      (Parser_data.spec ~newlines:Tokens.newlines ~block_mark:Tokens.block_mark
         ~literals:Tokens.literals ~block_literal:Tokens.block_literal
         ~indentation:Tokens.indentation ~yaml_highlighting ())
  with
  | Ok parser -> parser
  | Error message -> invalid_arg ("Lezer_yaml: " ^ message)
