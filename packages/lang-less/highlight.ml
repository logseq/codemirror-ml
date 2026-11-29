(* Adapted from @codemirror/lang-less 6.0.2, src/highlight.ts.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_lezer_highlight.Highlight

let less_highlighting =
  match
    style_tags
      [
        ("import charset namespace keyframes media supports when", [ Tags.definition_keyword ]);
        ("from to selector", [ Tags.keyword ]);
        ("NamespaceName", [ Tags.namespace ]);
        ("KeyframeName", [ Tags.label_name ]);
        ("TagName", [ Tags.tag_name ]);
        ("ClassName", [ Tags.class_name ]);
        ("PseudoClassName", [ Tags.constant Tags.class_name ]);
        ("IdName", [ Tags.label_name ]);
        ("FeatureName PropertyName PropertyVariable", [ Tags.property_name ]);
        ("AttributeName", [ Tags.attribute_name ]);
        ("NumberLiteral", [ Tags.number ]);
        ("KeywordQuery", [ Tags.keyword ]);
        ("UnaryQueryOp", [ Tags.operator_keyword ]);
        ("CallTag ValueName", [ Tags.atom ]);
        ("VariableName", [ Tags.variable_name ]);
        ("AtKeyword Interpolation", [ Tags.special Tags.variable_name ]);
        ("Callee", [ Tags.operator_keyword ]);
        ("Unit", [ Tags.unit ]);
        ("UniversalSelector NestingSelector", [ Tags.definition_operator ]);
        ("MatchOp", [ Tags.compare_operator ]);
        ("ChildOp SiblingOp, LogicOp", [ Tags.logic_operator ]);
        ("BinOp", [ Tags.arithmetic_operator ]);
        ("Important", [ Tags.modifier ]);
        ("Comment LineComment", [ Tags.block_comment ]);
        ("ColorLiteral", [ Tags.color ]);
        ("ParenthesizedContent StringLiteral", [ Tags.string ]);
        ("Escape", [ Tags.special Tags.string ]);
        (": ...", [ Tags.punctuation ]);
        ("PseudoOp #", [ Tags.deref_operator ]);
        ("; ,", [ Tags.separator ]);
        ("( )", [ Tags.paren ]);
        ("[ ]", [ Tags.square_bracket ]);
        ("{ }", [ Tags.brace ]);
      ]
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Invalid Less highlight selector"
