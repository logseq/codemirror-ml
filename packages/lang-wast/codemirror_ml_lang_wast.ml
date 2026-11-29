(* Adapted from CodeMirror @codemirror/lang-wast 6.0.2 at
   3739cffcc59c4c0a443ef78329a2b281fe71ab7c (MIT, see LICENSE). *)

open Codemirror_ml_language
open Lezer_common

module Lezer_highlight = Codemirror_ml_lezer_highlight.Highlight

let indentation =
  Node_prop.add Indent.indent_node_prop
    (Node_type.match_
       [
         ( "App",
           Indent.delimited_indent ~align:false
             ~closing:(Codemirror_ml_state.Utf16.of_utf8 ")")
             () );
       ])

let folding =
  Node_prop.add Fold.fold_node_prop
    (Node_type.match_
       [
         ("App", (fun node _ -> Fold.fold_inside node));
         ( "BlockComment",
           (fun node _ ->
             Some
               {
                 Range.from = Syntax_node.from node + 2;
                 to_ = Syntax_node.to_ node - 2;
               }) );
       ])

let highlighting =
  let open Lezer_highlight in
  match
    style_tags
      [
        ("Keyword", [ Tags.keyword ]);
        ("Type", [ Tags.type_name ]);
        ("Number", [ Tags.number ]);
        ("String", [ Tags.string ]);
        ("Identifier", [ Tags.variable_name ]);
        ("LineComment", [ Tags.line_comment ]);
        ("BlockComment", [ Tags.block_comment ]);
        ("( )", [ Tags.paren ]);
      ]
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Invalid WAST highlight selector"

let language_data =
  let open Language.Data in
  let utf16 = Codemirror_ml_state.Utf16.of_utf8 in
  empty
  |> set comment_tokens
       { line = Some (utf16 ";;"); block = Some { opening = utf16 "(;"; closing = utf16 ";)" } }
  |> set close_brackets
       { brackets = Some (List.map Codemirror_ml_state.Utf16.of_utf8 [ "("; "\"" ]); before = None; string_prefixes = None }

let wast_language =
  match Lezer_lr.Parse.deserialize (Parser_data.spec ()) with
  | Error message -> failwith ("Invalid WAST parser tables: " ^ message)
  | Ok parser ->
      parser
      |> Lezer_lr.Parse.configure ~props:[ indentation; folding; highlighting ]
      |> Language.Lr_language.define ~name:"wast" ~language_data

let wast () =
  Language.Support.create (Language.Lr_language.language wast_language)
