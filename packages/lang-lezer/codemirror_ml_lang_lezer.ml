(* Adapted from @codemirror/lang-lezer 6.0.2 (src/lezer.ts), MIT licensed.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. *)

open Codemirror_ml_language
open Lezer_common

module String_stream = Codemirror_ml_streamparser.String_stream
module Text = String_stream.Text

(* ECMAScript /^\s*\}$/ over the line prefix after input. *)
let indent_on_input text =
  let closing = Text.length text - 1 in
  let rec whitespace index =
    index = closing
    || (String_stream.is_whitespace_code_unit (Text.get text index)
       && whitespace (index + 1))
  in
  closing >= 0 && Text.get text closing = Char.code '}' && whitespace 0

let lezer_language =
  let fold_nodes =
    Node_type.match_
      [
        ( "Body TokensBody SkipBody PrecedenceBody",
          fun node _ -> Fold.fold_inside node );
      ]
  in
  let parser =
    Lezer_lr.Parse.configure
      ~props:[ Node_prop.add Fold.fold_node_prop fold_nodes ]
      Lezer_grammar.parser
  in
  let open Language.Data in
  let utf16 = Codemirror_ml_state.Utf16.of_utf8 in
  let language_data =
    empty
    |> set comment_tokens
         {
           line = Some (utf16 "//");
           block = Some { opening = utf16 "/*"; closing = utf16 "*/" };
         }
    |> set Indent.indent_on_input_rule indent_on_input
  in
  Language.Lr_language.define ~name:"lezer" ~language_data parser

let lezer () =
  Language.Support.create (Language.Lr_language.language lezer_language)
