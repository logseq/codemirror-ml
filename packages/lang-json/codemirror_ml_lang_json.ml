(* CodeMirror JSON language configuration at ef0c630e5f3735f3c8c1c3d39ea10cde0046cc85.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_language
open Lezer_common
module Stream = Codemirror_ml_streamparser.String_stream

let after_whitespace text =
  let length = Stream.Text.length text in
  let rec skip pos =
    if pos < length && Stream.is_whitespace_code_unit (Stream.Text.get text pos)
    then skip (pos + 1)
    else pos
  in
  skip 0

let starts_with_closing closing text =
  let pos = after_whitespace text in
  pos < Stream.Text.length text && Stream.Text.get text pos = Char.code closing

let indent_on_input text =
  let pos = after_whitespace text in
  pos + 1 = Stream.Text.length text
  &&
  let code = Stream.Text.get text pos in
  code = Char.code '}' || code = Char.code ']'

let json_language =
  let data =
    Language.Data.empty
    |> Language.Data.set Language.Data.close_brackets
         { brackets = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "["; "{"; "\"" ]); before = None; string_prefixes = None }
    |> Language.Data.set Indent.indent_on_input_rule indent_on_input
  in
  let props =
    [
      Node_prop.add Indent.indent_node_prop
        (Node_type.match_
           [
             ( "Object",
               Indent.continued_indent ~except:(starts_with_closing '}') () );
             ( "Array",
               Indent.continued_indent ~except:(starts_with_closing ']') () );
           ]);
      Node_prop.add Fold.fold_node_prop
        (Node_type.match_
           [ ("Object Array", fun node _ -> Fold.fold_inside node) ]);
    ]
  in
  Language.Lr_language.define ~name:"json" ~language_data:data
    (Lezer_lr.Parse.configure ~props Lezer_json.parser)

let json () =
  Language.Support.create (Language.Lr_language.language json_language)

let json_parse_linter () = Json_parse_linter.lint
