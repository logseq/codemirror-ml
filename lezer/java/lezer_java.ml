(* Adapted from @lezer/java 1.2.1, src/highlight.js, at
   76c6ff8ca0a565be9fbe813b07ea1407d3f4c1f0.
   Copyright (C) 2020 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   MIT licensed. *)

open Codemirror_ml_lezer_highlight.Highlight

let java_highlighting =
  let open Tags in
  let selectors =
    [
      ("null", null);
      ("instanceof", operator_keyword);
      ("this", self);
      ("new super assert open to with void", keyword);
      ("class interface extends implements enum var", definition_keyword);
      ("module package import", module_keyword);
      ( "switch while for if else case default do break continue return try \
         catch finally throw yield",
        control_keyword );
      ( "requires exports opens uses provides public private protected static \
         transitive abstract final strictfp synchronized native transient \
         volatile throws",
        modifier );
      ("IntegerLiteral", integer);
      ("FloatingPointLiteral", float);
      ("StringLiteral TextBlock", string);
      ("CharacterLiteral", character);
      ("LineComment", line_comment);
      ("BlockComment", block_comment);
      ("BooleanLiteral", bool);
      ("PrimitiveType", standard type_name);
      ("TypeName", type_name);
      ("Identifier", variable_name);
      ("MethodName/Identifier", function_ variable_name);
      ("Definition", definition variable_name);
      ("ArithOp", arithmetic_operator);
      ("LogicOp", logic_operator);
      ("BitOp", bitwise_operator);
      ("CompareOp", compare_operator);
      ("AssignOp", definition_operator);
      ("UpdateOp", update_operator);
      ("Asterisk", punctuation);
      ("Label", label_name);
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
  | Error _ -> invalid_arg "Lezer_java: invalid highlight selectors"

let parser =
  match Lezer_lr.Parse.deserialize (Parser_data.spec ~java_highlighting ()) with
  | Ok parser -> parser
  | Error message -> invalid_arg ("Lezer_java: " ^ message)
