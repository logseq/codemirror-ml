(* Adapted from @lezer/go 1.0.1, src/highlight.js, at
   a419e05c2a992ffbb53411904ee02dde3e728b37. See LICENSE. *)

open Codemirror_ml_lezer_highlight.Highlight

let go_highlighting =
  let open Tags in
  let selectors =
    [
      ("func interface struct chan map const type var", definition_keyword);
      ("import package", module_keyword);
      ( "switch for go select return break continue goto fallthrough case if else defer",
        control_keyword );
      ("range", keyword);
      ("Bool", bool);
      ("String", string);
      ("Rune", character);
      ("Number", number);
      ("Nil", null);
      ("VariableName", variable_name);
      ("DefName", definition variable_name);
      ("TypeName", type_name);
      ("LabelName", label_name);
      ("FieldName", property_name);
      ("FunctionDecl/DefName", function_ (definition variable_name));
      ("TypeSpec/DefName", definition type_name);
      ("CallExpr/VariableName", function_ variable_name);
      ("LineComment", line_comment);
      ("BlockComment", block_comment);
      ("LogicOp", logic_operator);
      ("ArithOp", arithmetic_operator);
      ("BitOp", bitwise_operator);
      ("DerefOp .", deref_operator);
      ("UpdateOp IncDecOp", update_operator);
      ("CompareOp", compare_operator);
      ("= :=", definition_operator);
      ("<-", operator);
      ("~ \"*\"", modifier);
      ("; ,", separator);
      ("... :", punctuation);
      ("( )", paren);
      ("[ ]", square_bracket);
      ("{ }", brace);
    ]
  in
  match style_tags (List.map (fun (selector, tag) -> (selector, [ tag ])) selectors) with
  | Ok source -> source
  | Error _ -> invalid_arg "Lezer_go: invalid highlight selectors"
