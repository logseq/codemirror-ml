(* Highlight tags adapted from bhsd-harry/codemirror-lang-lua, src/index.ts,
   at ff411bbfca09a6524817677235a0dc8db6fb3ce8 (MIT, see LICENSE). *)

open Codemirror_ml_language
module Highlight = Codemirror_ml_lezer_highlight.Highlight

let highlighting =
  let open Highlight in
  let open Tags in
  match
    style_tags
      [
        ("function local", [ definition_keyword ]);
        ("if then else elseif end do while repeat until for in", [ control_keyword ]);
        ("break goto return", [ control_keyword ]);
        ("and or not", [ logic_operator ]);
        ("nil", [ null ]);
        ("true false", [ bool ]);
        ("Number", [ number ]);
        ("String LongString", [ string ]);
        ("Comment", [ comment ]);
        ("Name", [ variable_name ]);
        ("VariableDefinition", [ definition variable_name ]);
        ("PropertyName", [ property_name ]);
        ("MethodName", [ function_ property_name ]);
        ("LabelName", [ label_name ]);
        ("AttributeName", [ modifier ]);
        ("FunctionName/Name", [ function_ (definition variable_name) ]);
        ("FunctionName/PropertyName", [ function_ (definition property_name) ]);
        ("FunctionName/MethodName", [ function_ (definition property_name) ]);
        ("CallExpression/Name", [ function_ variable_name ]);
        ("CallExpression/MemberExpression/PropertyName", [ function_ property_name ]);
        ("Vararg", [ keyword ]);
        ("ArithOp", [ arithmetic_operator ]);
        ("BitOp", [ bitwise_operator ]);
        ("CompareOp", [ compare_operator ]);
        ("ConcatOp LengthOp", [ operator ]);
        ("=", [ definition_operator ]);
        ("( )", [ paren ]);
        ("[ ]", [ square_bracket ]);
        ("{ }", [ brace ]);
        ("::", [ punctuation ]);
        (", ;", [ separator ]);
        (". :", [ deref_operator ]);
      ]
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Invalid Lua highlight selector"

let language_data =
  let open Language.Data in
  let utf16 = Codemirror_ml_state.Utf16.of_utf8 in
  empty
  |> set comment_tokens
       {
         line = Some (utf16 "--");
         block = Some { opening = utf16 "--[["; closing = utf16 "]]" };
       }
  |> set close_brackets
       {
         brackets = Some (List.map utf16 [ "("; "["; "{"; "'"; "\"" ]);
         before = None;
         string_prefixes = None;
       }

let lua_language =
  match Lezer_lr.Parse.deserialize (Parser_data.spec ~long_tokens:Tokens.long_tokens ()) with
  | Ok parser ->
      parser
      |> Lezer_lr.Parse.configure ~props:[ highlighting ]
      |> Language.Lr_language.define ~name:"lua" ~language_data
  | Error message -> failwith ("Invalid Lua parser tables: " ^ message)

let lua () = Language.Support.create (Language.Lr_language.language lua_language)
