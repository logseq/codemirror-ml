(* Adapted from @lezer/python 1.1.20, src/highlight.js, at
   411ed29248c897877cec6f81e262057ff869db1d. See LICENSE. *)

open Codemirror_ml_lezer_highlight.Highlight

let source =
  let open Tags in
  let selectors =
    [
      ("async \"*\" \"**\" FormatConversion FormatSpec", modifier);
      ( "for while if elif else try except finally return raise break continue \
         with pass assert await yield match case",
        control_keyword );
      ("in not and or is del", operator_keyword);
      ("from def class global nonlocal lambda", definition_keyword);
      ("import", module_keyword);
      ("with as print", keyword);
      ("Boolean", bool);
      ("None", null);
      ("VariableName", variable_name);
      ("CallExpression/VariableName", function_ variable_name);
      ("FunctionDefinition/VariableName", function_ (definition variable_name));
      ("ClassDefinition/VariableName", definition class_name);
      ("PropertyName", property_name);
      ("CallExpression/MemberExpression/PropertyName", function_ property_name);
      ("Comment", line_comment);
      ("Number", number);
      ("String", string);
      ("FormatString", special string);
      ("Escape", escape);
      ("UpdateOp", update_operator);
      ("ArithOp!", arithmetic_operator);
      ("BitOp", bitwise_operator);
      ("CompareOp", compare_operator);
      ("AssignOp", definition_operator);
      ("Ellipsis", punctuation);
      ("At", meta);
      ("( )", paren);
      ("[ ]", square_bracket);
      ("{ }", brace);
      (".", deref_operator);
      (", ;", separator);
    ]
  in
  match
    style_tags (List.map (fun (selector, tag) -> (selector, [ tag ])) selectors)
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Lezer_python: invalid highlight selectors"
