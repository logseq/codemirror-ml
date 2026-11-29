(* Adapted from @codemirror/lang-angular src/angular.ts at
   55bf1cdebf806484d223c694f8b84584a54d5794.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others (MIT, see LICENSE). *)

module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Parse = Lezer_lr.Parse

let highlighting =
  let open Highlight in
  match
    style_tags
      [
        ("Text", [ Tags.content ]);
        ("Is", [ Tags.definition_operator ]);
        ("AttributeName", [ Tags.attribute_name ]);
        ( "AttributeValue ExpressionAttributeValue StatementAttributeValue",
          [ Tags.attribute_value ] );
        ("Entity", [ Tags.character ]);
        ("InvalidEntity", [ Tags.invalid ]);
        ("BoundAttributeName/Identifier", [ Tags.attribute_name ]);
        ("EventName/Identifier", [ Tags.special Tags.attribute_name ]);
        ("ReferenceName/Identifier", [ Tags.variable_name ]);
        ("DirectiveName/Identifier", [ Tags.keyword ]);
        ("{{ }}", [ Tags.brace ]);
        ("( )", [ Tags.paren ]);
        ("[ ]", [ Tags.bracket ]);
        (* The pinned selector styles "#" only. *)
        ("# '*'", [ Tags.punctuation ]);
      ]
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Invalid Angular highlight selector"

let content_parser =
  match
    Parse.deserialize
      (Parser_data.spec ~text:Tokens.text ~attr_single:Tokens.attr_single
         ~attr_double:Tokens.attr_double ~script_attr_single:Tokens.script_attr_single
         ~script_attr_double:Tokens.script_attr_double ())
  with
  | Ok parser -> Parse.configure ~props:[ highlighting ] parser
  | Error message -> failwith ("Invalid Angular parser tables: " ^ message)

let attribute_parser = Parse.configure ~top:"Attribute" content_parser
