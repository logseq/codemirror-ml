(* Adapted from @lezer/lezer 1.1.3 (src/highlight.js), MIT licensed.
   Copyright (C) 2018 by Marijn Haverbeke and others. *)

open Codemirror_ml_lezer_highlight.Highlight

let lezer_highlighting =
  let open Tags in
  match
    style_tags
      [
        ("LineComment", [ line_comment ]);
        ("BlockComment", [ block_comment ]);
        ("AnyChar", [ character ]);
        ("Literal", [ string ]);
        ( "tokens from grammar as empty prop extend specialize AtName",
          [ keyword ] );
        ("@top @left @right @cut @external", [ modifier ]);
        ( "@precedence @tokens @context @dialects @skip @detectDelim @conflict",
          [ definition_keyword ] );
        ("@extend @specialize", [ operator_keyword ]);
        ("CharSet InvertedCharSet", [ regexp ]);
        ("CharClass", [ atom ]);
        ("RuleName", [ variable_name ]);
        ( "RuleDeclaration/RuleName InlineRule/RuleName TokensBody/RuleName",
          [ definition variable_name ] );
        ("PrecedenceName", [ label_name ]);
        ("Name", [ name ]);
        ("( )", [ paren ]);
        ("[ ]", [ square_bracket ]);
        ("{ }", [ brace ]);
        ("\"!\" ~ \"*\" + ? |", [ operator ]);
      ]
  with
  | Ok source -> source
  | Error (Invalid_path value | Invalid_json_string value) ->
      invalid_arg ("Lezer_grammar: invalid highlighting selector " ^ value)

let parser : unit Lezer_lr.Parse.t =
  match Lezer_lr.Parse.deserialize (Parser_data.spec ~lezer_highlighting ()) with
  | Ok parser -> parser
  | Error message -> invalid_arg ("Lezer_grammar: " ^ message)
