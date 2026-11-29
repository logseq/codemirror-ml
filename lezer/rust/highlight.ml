(* Adapted from @lezer/rust 1.0.3, src/highlight.js, at
   7ed8aa59756e9e4e159988830bac03878a77dca9. See LICENSE. *)

open Codemirror_ml_lezer_highlight.Highlight

let rust_highlighting =
  let open Tags in
  let selectors =
    [
      ("const macro_rules struct union enum type fn impl trait let static", definition_keyword);
      ("mod use crate", module_keyword);
      ("pub unsafe async mut extern default move", modifier);
      ("for if else loop while match continue break return await", control_keyword);
      ("as in ref", operator_keyword);
      ("where _ crate super dyn", keyword);
      ("self", self);
      ("String", string);
      ("Char", character);
      ("RawString", special string);
      ("Boolean", bool);
      ("Identifier", variable_name);
      ("CallExpression/Identifier", function_ variable_name);
      ("BoundIdentifier", definition variable_name);
      ("FunctionItem/BoundIdentifier", function_ (definition variable_name));
      ("LoopLabel", label_name);
      ("FieldIdentifier", property_name);
      ("CallExpression/FieldExpression/FieldIdentifier", function_ property_name);
      ("Lifetime", special variable_name);
      ("ScopeIdentifier", namespace);
      ("TypeIdentifier", type_name);
      ("MacroInvocation/Identifier MacroInvocation/ScopedIdentifier/Identifier", macro_name);
      ("MacroInvocation/TypeIdentifier MacroInvocation/ScopedIdentifier/TypeIdentifier", macro_name);
      ("\"!\"", macro_name);
      ("UpdateOp", update_operator);
      ("LineComment Shebang", line_comment);
      ("BlockComment", block_comment);
      ("Integer", integer);
      ("Float", float);
      ("ArithOp", arithmetic_operator);
      ("LogicOp", logic_operator);
      ("BitOp", bitwise_operator);
      ("CompareOp", compare_operator);
      ("=", definition_operator);
      (".. ... => ->", punctuation);
      ("( )", paren);
      ("[ ]", square_bracket);
      ("{ }", brace);
      (". DerefOp", deref_operator);
      ("&", operator);
      (", ; ::", separator);
      ("Attribute/...", meta);
    ]
  in
  match style_tags (List.map (fun (selector, tag) -> (selector, [ tag ])) selectors) with
  | Ok source -> source
  | Error _ -> invalid_arg "Lezer_rust: invalid highlight selectors"
