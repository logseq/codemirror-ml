(* Ported from @lezer/html 1.3.13 src/highlight.js at
   36d7e20ef97982ed97e27ab63151326b8ed2ba53. See LICENSE.upstream. *)

open Codemirror_ml_lezer_highlight.Highlight

let html_highlighting =
  let open Tags in
  match
    style_tags
      [
        ("Text RawText IncompleteTag IncompleteCloseTag", [ content ]);
        ("StartTag StartCloseTag SelfClosingEndTag EndTag", [ angle_bracket ]);
        ("TagName", [ tag_name ]);
        ("MismatchedCloseTag/TagName", [ tag_name; invalid ]);
        ("AttributeName", [ attribute_name ]);
        ("AttributeValue UnquotedAttributeValue", [ attribute_value ]);
        ("Is", [ definition_operator ]);
        ("EntityReference CharacterReference", [ character ]);
        ("Comment", [ block_comment ]);
        ("ProcessingInst", [ processing_instruction ]);
        ("DoctypeDecl", [ document_meta ]);
      ]
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Lezer_html: invalid highlight selectors"
