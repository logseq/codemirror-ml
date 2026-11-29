(* Ported from @lezer/css src/highlight.js at 78087d942b033f4e5979ca12dfbea76ea2b881a5.
   Copyright (C) 2018 by Marijn Haverbeke and others. MIT. *)

module Highlight = Codemirror_ml_lezer_highlight.Highlight

let css_highlighting =
  let open Highlight.Tags in
  match
    Highlight.style_tags
      [
        ( "AtKeyword import charset namespace keyframes media supports \
           font-feature-values",
          [ definition_keyword ] );
        ("from to selector scope MatchFlag", [ keyword ]);
        ("NamespaceName", [ namespace ]);
        ("KeyframeName", [ label_name ]);
        ("KeyframeRangeName", [ operator_keyword ]);
        ("TagName", [ tag_name ]);
        ("ClassName", [ class_name ]);
        ("PseudoClassName", [ constant class_name ]);
        ("IdName", [ label_name ]);
        ("FeatureName PropertyName", [ property_name ]);
        ("AttributeName", [ attribute_name ]);
        ("NumberLiteral", [ number ]);
        ("KeywordQuery", [ keyword ]);
        ("UnaryQueryOp", [ operator_keyword ]);
        ("CallTag ValueName FontName", [ atom ]);
        ("VariableName", [ variable_name ]);
        ("Callee", [ operator_keyword ]);
        ("Unit", [ unit ]);
        ("UniversalSelector NestingSelector", [ definition_operator ]);
        ("MatchOp CompareOp", [ compare_operator ]);
        ("ChildOp SiblingOp, LogicOp", [ logic_operator ]);
        ("BinOp", [ arithmetic_operator ]);
        ("Important", [ modifier ]);
        ("Comment", [ block_comment ]);
        ("ColorLiteral", [ color ]);
        ("ParenthesizedContent StringLiteral", [ string ]);
        (":", [ punctuation ]);
        ("PseudoOp", [ deref_operator ]);
        ("; , |", [ separator ]);
        ("( )", [ paren ]);
        ("[ ]", [ square_bracket ]);
        ("{ }", [ brace ]);
      ]
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Lezer_css: invalid static highlighting selectors"
