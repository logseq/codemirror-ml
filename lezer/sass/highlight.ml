(* Adapted from @lezer/sass 1.1.0, src/highlight.js.
   Copyright (C) 2018 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   MIT licensed. *)

open Codemirror_ml_lezer_highlight.Highlight

let css_highlighting =
  let open Tags in
  let selectors =
    [
      ( "AtKeyword import charset namespace keyframes media supports include \
         +         mixin use forward extend at-root",
        definition_keyword );
      ("Keyword selector", keyword);
      ("ControlKeyword", control_keyword);
      ("NamespaceName", namespace);
      ("KeyframeName", label_name);
      ("KeyframeRangeName", operator_keyword);
      ("TagName", tag_name);
      ("ClassName Suffix", class_name);
      ("PseudoClassName", constant class_name);
      ("IdName", label_name);
      ("FeatureName PropertyName", property_name);
      ("AttributeName", attribute_name);
      ("NumberLiteral", number);
      ("KeywordQuery", keyword);
      ("UnaryQueryOp", operator_keyword);
      ("CallTag ValueName", atom);
      ("VariableName", variable_name);
      ("SassVariableName", special variable_name);
      ("Callee", operator_keyword);
      ("Unit", unit);
      ( "UniversalSelector NestingSelector IndentedMixin IndentedInclude",
        definition_operator );
      ("MatchOp", compare_operator);
      ("ChildOp SiblingOp, LogicOp", logic_operator);
      ("BinOp", arithmetic_operator);
      ("Important Global Default", modifier);
      ("Comment", block_comment);
      ("LineComment", line_comment);
      ("ColorLiteral", color);
      ("ParenthesizedContent StringLiteral", string);
      ("InterpolationStart InterpolationContinue InterpolationEnd", meta);
      ({|: "..."|}, punctuation);
      ("PseudoOp #", deref_operator);
      ("; ,", separator);
      ("( )", paren);
      ("[ ]", square_bracket);
      ("{ }", brace);
    ]
  in
  match
    style_tags (List.map (fun (selector, tag) -> (selector, [ tag ])) selectors)
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Lezer_sass: invalid highlight selectors"
