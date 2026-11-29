(* Adapted from @lezer/javascript 1.5.7, src/highlight.js, at
   779f6a9fbb302df49457a0e8c58bc7ff14b7ee14.
   Copyright (C) 2018 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   MIT licensed. *)

open Codemirror_ml_lezer_highlight.Highlight

let js_highlight =
  let open Tags in
  let selectors =
    [
      ("get set async static", modifier);
      ( "for while do if else switch try catch finally return throw break \
         continue default case defer",
        control_keyword );
      ( "in of await yield void typeof delete instanceof as satisfies",
        operator_keyword );
      ("let var const using function class extends", definition_keyword);
      ("import export from", module_keyword);
      ("with debugger new", keyword);
      ("TemplateString", special string);
      ("super", atom);
      ("BooleanLiteral", bool);
      ("this", self);
      ("null", null);
      ("Star", modifier);
      ("VariableName", variable_name);
      ( "CallExpression/VariableName TaggedTemplateExpression/VariableName",
        function_ variable_name );
      ("VariableDefinition", definition variable_name);
      ("Label", label_name);
      ("PropertyName", property_name);
      ("PrivatePropertyName", special property_name);
      ("CallExpression/MemberExpression/PropertyName", function_ property_name);
      ( "FunctionDeclaration/VariableDefinition",
        function_ (definition variable_name) );
      ("ClassDeclaration/VariableDefinition", definition class_name);
      ("NewExpression/VariableName", class_name);
      ("PropertyDefinition", definition property_name);
      ("PrivatePropertyDefinition", definition (special property_name));
      ("UpdateOp", update_operator);
      ("LineComment Hashbang", line_comment);
      ("BlockComment", block_comment);
      ("Number", number);
      ("String", string);
      ("Escape", escape);
      ("ArithOp", arithmetic_operator);
      ("LogicOp", logic_operator);
      ("BitOp", bitwise_operator);
      ("CompareOp", compare_operator);
      ("RegExp", regexp);
      ("Equals", definition_operator);
      ("Arrow", function_ punctuation);
      (": Spread", punctuation);
      ("( )", paren);
      ("[ ]", square_bracket);
      ("{ }", brace);
      ("InterpolationStart InterpolationEnd", special brace);
      (".", deref_operator);
      (", ;", separator);
      ("@", meta);
      ("TypeName", type_name);
      ("TypeDefinition", definition type_name);
      ("type enum interface implements namespace module declare", definition_keyword);
      ("abstract global Privacy readonly override", modifier);
      ("is keyof unique infer asserts", operator_keyword);
      ("JSXAttributeValue", attribute_value);
      ("JSXText", content);
      ("JSXStartTag JSXStartCloseTag JSXSelfCloseEndTag JSXEndTag", angle_bracket);
      ("JSXIdentifier JSXNameSpacedName", tag_name);
      ("JSXAttribute/JSXIdentifier JSXAttribute/JSXNameSpacedName", attribute_name);
      ("JSXBuiltin/JSXIdentifier", standard tag_name);
    ]
  in
  match
    style_tags (List.map (fun (selector, tag) -> (selector, [ tag ])) selectors)
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Lezer_javascript: invalid highlight selectors"
