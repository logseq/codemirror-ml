(* Adapted from @lezer/cpp 1.1.6, src/highlight.js, at
   c6585ded0c374a238e5deb822df848ee145548f6. See LICENSE. *)

open Codemirror_ml_lezer_highlight.Highlight

let cpp_highlighting =
  let open Tags in
  let selectors =
    [
      ( "typedef struct union enum class typename decltype auto template \
         operator friend noexcept namespace using requires concept import \
         export module __attribute__ __declspec __based",
        definition_keyword );
      ( "extern MsCallModifier MsPointerModifier static register thread_local \
         inline const volatile restrict _Atomic mutable constexpr constinit \
         consteval virtual explicit VirtualSpecifier Access",
        modifier );
      ( "if else switch for while do case default return break continue goto \
         throw try catch co_return co_yield co_await",
        control_keyword );
      ("new sizeof delete static_assert", operator_keyword);
      ("NULL nullptr", null);
      ("this", self);
      ("True False", bool);
      ("TypeSize PrimitiveType", standard type_name);
      ("TypeIdentifier", type_name);
      ("FieldIdentifier", property_name);
      ("CallExpression/FieldExpression/FieldIdentifier", function_ property_name);
      ("ModuleName/Identifier", namespace);
      ("PartitionName StatementIdentifier", label_name);
      ("Identifier DestructorName", variable_name);
      ("CallExpression/Identifier", function_ variable_name);
      ("CallExpression/ScopedIdentifier/Identifier", function_ variable_name);
      ( "FunctionDeclarator/Identifier FunctionDeclarator/DestructorName",
        function_ (definition variable_name) );
      ("NamespaceIdentifier", namespace);
      ("OperatorName", operator);
      ("ArithOp", arithmetic_operator);
      ("LogicOp", logic_operator);
      ("BitOp", bitwise_operator);
      ("CompareOp", compare_operator);
      ("AssignOp", definition_operator);
      ("UpdateOp", update_operator);
      ("LineComment", line_comment);
      ("BlockComment", block_comment);
      ("Number", number);
      ("String", string);
      ("RawString SystemLibString", special string);
      ("CharLiteral", character);
      ("EscapeSequence", escape);
      ("UserDefinedLiteral/Identifier", literal);
      ("PreprocArg", meta);
      ( "PreprocDirectiveName #include #ifdef #ifndef #if #define #else #endif \
         #elif",
        processing_instruction );
      ("MacroName", special name);
      ("( )", paren);
      ("[ ]", square_bracket);
      ("{ }", brace);
      ("< >", angle_bracket);
      (". ->", deref_operator);
      (", ;", separator);
    ]
  in
  match
    style_tags (List.map (fun (selector, tag) -> (selector, [ tag ])) selectors)
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Lezer_cpp: invalid highlight selectors"
