(* Ported from @lezer/xml 1.0.6 src/highlight.js.
   Copyright (C) 2018 by Marijn Haverbeke and others. MIT. *)

module Highlight = Codemirror_ml_lezer_highlight.Highlight

let xml_highlighting =
  let open Highlight.Tags in
  match
    Highlight.style_tags
      [
        ("Text", [ content ]);
        ("StartTag StartCloseTag EndTag SelfCloseEndTag", [ angle_bracket ]);
        ("TagName", [ tag_name ]);
        ("MismatchedCloseTag/TagName", [ tag_name; invalid ]);
        ("AttributeName", [ attribute_name ]);
        ("AttributeValue", [ attribute_value ]);
        ("Is", [ definition_operator ]);
        ("EntityReference CharacterReference", [ character ]);
        ("Comment", [ block_comment ]);
        ("ProcessingInst", [ processing_instruction ]);
        ("DoctypeDecl", [ document_meta ]);
        ("Cdata", [ special string ]);
      ]
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Lezer_xml: invalid static highlight selectors"
