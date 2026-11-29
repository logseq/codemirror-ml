(* Adapted from @lezer/php 1.0.6, src/highlight.js, at
   5222344cf05e15c86d5bd480e2d523e611a30be5.
   Copyright (C) 2018 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   MIT licensed. *)

open Codemirror_ml_lezer_highlight.Highlight

let php_highlighting =
  let open Tags in
  let selectors =
    [
      ("Visibility abstract final static", modifier);
      ( "for foreach while do if else elseif switch try catch finally return \
         throw break continue default case",
        control_keyword );
      ( "endif endfor endforeach endswitch endwhile declare enddeclare goto \
         match",
        control_keyword );
      ("and or xor yield unset clone instanceof insteadof", operator_keyword);
      ( "function fn class trait implements extends const enum global \
         interface use var",
        definition_keyword );
      ("include include_once require require_once namespace", module_keyword);
      ("new from echo print array list as", keyword);
      ("null", null);
      ("Boolean", bool);
      ("VariableName", variable_name);
      ("NamespaceName/...", namespace);
      ("NamedType/...", type_name);
      ("Name", name);
      ("CallExpression/Name", function_ variable_name);
      ("LabelStatement/Name", label_name);
      ("MemberExpression/Name", property_name);
      ("MemberExpression/VariableName", special property_name);
      ("ScopedExpression/ClassMemberName/Name", property_name);
      ("ScopedExpression/ClassMemberName/VariableName", special property_name);
      ("CallExpression/MemberExpression/Name", function_ property_name);
      ( "CallExpression/ScopedExpression/ClassMemberName/Name",
        function_ property_name );
      ("MethodDeclaration/Name", function_ (definition variable_name));
      ("FunctionDefinition/Name", function_ (definition variable_name));
      ("ClassDeclaration/Name", definition class_name);
      ("UpdateOp", update_operator);
      ("ArithOp", arithmetic_operator);
      ("LogicOp IntersectionType/&", logic_operator);
      ("BitOp", bitwise_operator);
      ("CompareOp", compare_operator);
      ("ControlOp", control_operator);
      ("AssignOp", definition_operator);
      ("$ ConcatOp", operator);
      ("LineComment", line_comment);
      ("BlockComment", block_comment);
      ("Integer", integer);
      ("Float", float);
      ("String", string);
      ("ShellExpression", special string);
      ("=> ->", punctuation);
      ("( )", paren);
      ("#[ [ ]", square_bracket);
      ("${ { }", brace);
      ("-> ?->", deref_operator);
      (", ; :: : \\", separator);
      ("PhpOpen PhpClose", processing_instruction);
    ]
  in
  match
    style_tags (List.map (fun (path, tag) -> (path, [ tag ])) selectors)
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Lezer_php: invalid highlight selectors"
