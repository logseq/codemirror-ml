(* R grammar and highlight selectors from lezer-r 0.1.3, commit
   015ac0788e214f600c3bd3a7d428c3c65f2651a8. Copyright (C) 2022 by
   Travis Harrison. MIT licensed. See LICENSE in this directory. *)

open Codemirror_ml_language
module Highlight = Codemirror_ml_lezer_highlight.Highlight

let highlighting =
  let open Highlight.Tags in
  match
    Highlight.style_tags
      [
        ("repeat while for if else return break next in", [ control_keyword ]);
        ("Logical!", [ bool ]);
        ("function", [ definition_keyword ]);
        ("FunctionCall/Identifier FunctionCall/String", [ function_ variable_name ]);
        ("NamedArg!", [ function_ attribute_name ]);
        ("Comment", [ line_comment ]);
        ("Numeric Integer Complex Inf", [ number ]);
        ("SpecialConstant!", [ literal ]);
        ("String", [ string ]);
        ("ArithOp MatrixOp", [ arithmetic_operator ]);
        ("BitOp", [ bitwise_operator ]);
        ("CompareOp", [ compare_operator ]);
        ("ExtractionOp NamespaceOp", [ operator ]);
        ("AssignmentOperator", [ definition_operator ]);
        ("...", [ punctuation ]);
        ("( )", [ paren ]);
        ("[ ]", [ square_bracket ]);
        ("{ }", [ brace ]);
        ("$", [ deref_operator ]);
        (", ;", [ separator ]);
      ]
  with
  | Ok source -> source
  | Error _ -> invalid_arg "R: invalid highlight selector"

let r_language =
  let language_data =
    Language.Data.set Language.Data.comment_tokens
      { line = Some (Lezer_common.Input.Text.of_utf8 "#"); block = None }
      Language.Data.empty
  in
  match Lezer_lr.Parse.deserialize (Parser_data.spec ~highlighting ()) with
  | Ok parser -> Language.Lr_language.define ~name:"r" ~language_data parser
  | Error message -> invalid_arg ("R: " ^ message)

let r () = Language.Support.create (Language.Lr_language.language r_language)
